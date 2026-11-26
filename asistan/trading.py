"""Sanal işlem motoru.

Fiyat her zaman quote_fn'den (gerçek kaynak) gelir; bu modülün hiçbir fonksiyonu dışarıdan fiyat kabul etmez.
"""
from __future__ import annotations

from dataclasses import replace
from datetime import datetime, timedelta
from decimal import Decimal
from typing import Callable

from . import clock, risk
from .config import Config
from .ledger import D, Ledger
from .models import NoData, OrderResult, Quote
from .prices import candle_after, get_quote

CENT = Decimal("0.01")
FRESH = timedelta(seconds=60)
STALE_SELL = timedelta(minutes=60)
QuoteFn = Callable[[str, Config, datetime], Quote]


def _q(x: Decimal) -> Decimal:
    return x.quantize(CENT)


def equity(ledger: Ledger, cfg: Config, now: datetime, quote_fn: QuoteFn = get_quote) -> Decimal:
    """Nakit + açık pozisyonların güncel ham fiyatla değeri. Fiyat yoksa son gerçekleşme fiyatı."""
    total = ledger.cash()
    for p in ledger.positions().values():
        try:
            price = quote_fn(p.asset, cfg, now).price
        except NoData:
            price = p.avg_cost
        total += p.qty * price
    return _q(total)


def _fill(ledger, cfg, order, raw: Decimal, source: str, source_ts: datetime, delayed: bool, now: datetime):
    d = order.data
    a = cfg.assets[d["asset"]]
    half = a.spread_rate / 2
    if d["side"] == "buy":
        price = raw * (1 + half)
        amount = D(d["amount_tl"])
        qty = amount / price
    else:
        price = raw * (1 - half)
        qty = ledger.positions()[d["asset"]].qty
        amount = _q(qty * price)
    fee = _q(amount * a.fee_rate)
    return ledger.append(
        "fill",
        {
            "order_id": order.id, "asset": d["asset"], "side": d["side"], "qty": qty,
            "raw_price": raw, "fill_price": price,
            "amount_tl": amount, "fee_tl": fee, "source": source, "source_ts": source_ts,
            "delayed": delayed, "late": d.get("late", False), "stop_pct": d.get("stop_pct"),
            "take_pct": d.get("take_pct"), "rule_id": d.get("rule_id"), "reason": d["reason"],
        },
        now,
    )


def place_order(
    ledger: Ledger,
    cfg: Config,
    asset_id: str,
    side: str,
    amount_tl: Decimal | None,
    reason: str,
    now: datetime,
    rule_id: str | None = None,
    stop_pct: Decimal = Decimal("3"),
    take_pct: Decimal | None = None,
    late: bool = False,
    quote_fn: QuoteFn = get_quote,
) -> OrderResult:
    base = {"asset": asset_id, "side": side, "amount_tl": amount_tl, "reason": reason, "rule_id": rule_id}

    def reject(msg: str) -> OrderResult:
        ev = ledger.append("reject", {**base, "message": msg}, now)
        return OrderResult("rejected", ev.id, msg)

    if not reason or not reason.strip():
        return reject("Gerekçe boş olamaz")
    if side == "buy":
        if amount_tl is None or not Decimal(amount_tl).is_finite() or amount_tl <= 0:
            return reject("Alım tutarı geçerli, sıfırdan büyük bir sayı olmalı")
        if take_pct is not None and (not Decimal(take_pct).is_finite() or take_pct <= 0):
            return reject(f"Kâr-al yüzdesi sıfırdan büyük olmalı (verilen: {take_pct})")
        msg = risk.check_stop(cfg, Decimal(stop_pct))
        if msg:
            return reject(msg)
        msg = risk.check_buy(ledger, cfg, asset_id, amount_tl, equity(ledger, cfg, now, quote_fn), now)
        if msg:
            return reject(msg)
    elif side == "sell":
        if asset_id not in ledger.positions():
            return reject(f"{asset_id} için açık pozisyon yok")
        if any(o.data["asset"] == asset_id for o in ledger.pending_orders()):
            return reject(f"{asset_id} için bekleyen emir var")
    else:
        return reject(f"Geçersiz yön: {side}")

    try:
        q = quote_fn(asset_id, cfg, now)
    except NoData as e:
        ev = ledger.append("no_data", {**base, "message": e.reason}, now)
        return OrderResult("no_data", ev.id, f"İşlem yapılmadı: {e.reason}")

    fresh = q.source_ts >= now - FRESH
    order = ledger.append(
        "order",
        {
            **base, "stop_pct": Decimal(stop_pct) if side == "buy" else None,
            "take_pct": Decimal(take_pct) if (side == "buy" and take_pct is not None) else None,
            "late": late, "status": "filled" if fresh else "pending",
            "quote_price": q.price, "quote_ts": q.source_ts, "quote_source": q.source,
        },
        now,
    )
    if not fresh:
        return OrderResult(
            "pending", order.id,
            f"{asset_id} verisi gecikmeli ({q.source_ts.strftime('%H:%M')}); emir {now.strftime('%H:%M')} "
            "fiyatı geldiğinde gerçekleşecek",
        )
    f = _fill(ledger, cfg, order, q.price, q.source, q.source_ts, q.delayed, now)
    return OrderResult("filled", f.id, f"{asset_id} {'alındı' if side == 'buy' else 'satıldı'}: {f.data['fill_price']} TL")


def fill_pending(ledger: Ledger, cfg: Config, now: datetime, candle_fn=candle_after) -> list[OrderResult]:
    """Gecikmeli verideki emirleri, emir anından sonraki ilk dakikalık mumun açılış fiyatından gerçekleştirir."""
    out = []
    for o in ledger.pending_orders():
        asset = cfg.assets[o.data["asset"]]
        oday = o.ts.astimezone(clock.TZ).date()
        close = datetime.combine(oday, clock.close_time(asset, oday, cfg), clock.TZ)
        c = candle_fn(asset.id, cfg, o.ts)
        if o.data["side"] == "buy":
            # Alım yalnızca emrin kendi seansı içindeki bir mumdan gerçekleşebilir.
            if c is not None and c.start <= now and c.start < close:
                f = _fill(ledger, cfg, o, c.open, c.source, c.start, True, now)
                out.append(OrderResult("filled", f.id, f"{asset.id} bekleyen alım gerçekleşti: {f.data['fill_price']} TL"))
            elif now >= close:
                ev = ledger.append("cancel", {"order_id": o.id, "asset": asset.id, "reason": "Gecikmeli veri seans kapanışına kadar gelmedi"}, now)
                out.append(OrderResult("cancelled", ev.id, f"{asset.id} bekleyen alım emri iptal edildi"))
            continue
        # Satış: iptal edilmez (pozisyon açık kalmasın); bir sonraki seansın ilk mumundan da gerçekleşebilir.
        if c is not None and c.start <= now:
            if c.start > close + STALE_SELL:
                o = replace(o, data={**o.data, "late": True})
            f = _fill(ledger, cfg, o, c.open, c.source, c.start, True, now)
            out.append(OrderResult("filled", f.id, f"{asset.id} bekleyen satış gerçekleşti: {f.data['fill_price']} TL"))
        elif now - o.ts > STALE_SELL:
            warned = any(e.data.get("order_id") == o.id for e in ledger.events("warning"))
            if not warned:
                ledger.append("warning", {"order_id": o.id, "asset": asset.id,
                                          "message": f"{asset.id} için bekleyen satış {o.ts.strftime('%H:%M')}'den beri gerçekleşmedi; "
                                                     "kaynağın bir sonraki fiyatı bekleniyor"}, now)
    return out


def close_all(
    ledger: Ledger, cfg: Config, now: datetime, assets: list[str] | None = None, late: bool = False,
    quote_fn: QuoteFn = get_quote,
) -> list[OrderResult]:
    reason = "Geç kapanış (kapanış saati kaçırıldı)" if late else "Gün sonu kapanışı"
    return [
        place_order(ledger, cfg, a, "sell", None, reason, now, late=late, quote_fn=quote_fn)
        for a in list(ledger.positions())
        if assets is None or a in assets
    ]
