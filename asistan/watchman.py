"""Bekçi: her 5 dakikada çalışır, yapay zekâ kullanmaz.

Planın tetiklerini, zarar-kes/kâr-al seviyelerini ve kapanış saatlerini uygular.
"""
from __future__ import annotations

from datetime import datetime, time, timedelta

from . import clock
from .config import Config
from .ledger import Ledger
from .models import NoData
from .plan import active_plan, rule_fired, triggered
from .prices import candle_after, get_quote
from .trading import close_all, equity, fill_pending, place_order

LATE_AFTER = timedelta(minutes=10)
NO_DATA_QUIET = timedelta(minutes=30)
NOON = time(12, 0)


def _note_no_data(ledger: Ledger, asset: str, reason: str, now: datetime, rule_id: str | None) -> None:
    """Aynı varlık için 30 dakikada en fazla bir 'veri yok' kaydı."""
    for e in reversed(ledger.events("no_data", day=now.astimezone(clock.TZ).date())):
        if e.data.get("asset") == asset and now - e.ts < NO_DATA_QUIET:
            return
    ledger.append("no_data", {"asset": asset, "rule_id": rule_id, "message": reason}, now)


def _stops(ledger: Ledger, cfg: Config, now: datetime, quote_fn, did, only: set[str]) -> None:
    for a, p in ledger.positions().items():
        if a not in only:
            continue
        try:
            price = quote_fn(a, cfg, now).price
        except NoData as e:
            _note_no_data(ledger, a, e.reason, now, None)
            continue
        if price <= p.avg_cost * (1 - p.stop_pct / 100):
            did([place_order(ledger, cfg, a, "sell", None, f"Zarar-kes (%{p.stop_pct})", now, quote_fn=quote_fn)])
        elif p.take_pct is not None and price >= p.avg_cost * (1 + p.take_pct / 100):
            did([place_order(ledger, cfg, a, "sell", None, f"Kâr-al (%{p.take_pct})", now, quote_fn=quote_fn)])


def _price_or_none(asset: str, cfg: Config, now: datetime, quote_fn):
    try:
        return quote_fn(asset, cfg, now).price
    except NoData:
        return None


def run_once(ledger: Ledger, cfg: Config, now: datetime, quote_fn=get_quote, candle_fn=candle_after) -> list[str]:
    now = now.astimezone(clock.TZ)
    today = now.date()
    actions: list[str] = []

    def did(results):
        actions.extend(r.message for r in results)

    # 0) Özel (gece) seans: o seansta açılan pozisyonlar gece boyunca izlenir, seans sonunda kapanır.
    sp = cfg.special
    session_pos: set[str] = set()
    if sp is not None:
        session_pos = {a for a, p in ledger.positions().items()
                       if a in sp.assets and sp.start <= p.opened_ts.astimezone(clock.TZ) < sp.end}
        pend = {o.data["asset"] for o in ledger.pending_orders()}
        if session_pos and now >= sp.end:
            todo = [a for a in session_pos if a not in pend]
            if todo:
                late = now > sp.end + LATE_AFTER
                did([place_order(ledger, cfg, a, "sell", None, "Gece seansı sonu kapanışı", now, late=late, quote_fn=quote_fn)
                     for a in todo])
        elif session_pos and sp.active(now):
            _stops(ledger, cfg, now, quote_fn, did, only=session_pos - pend)
        if sp.active(now):
            return actions
    if now.time() < cfg.times.watch_from:
        return actions

    def leftovers():
        """Önceki günlerden kalan pozisyonlar ve emirler."""
        pos = [a for a, p in ledger.positions().items() if p.opened_ts.astimezone(clock.TZ).date() < today]
        pend = [o for o in ledger.pending_orders() if o.ts.astimezone(clock.TZ).date() < today]
        return pos, pend

    # 1) Önceki günden kalan pozisyonlar: geç kapanış (hafta sonu sadece BIST dışı varlıklar)
    weekend = not clock.is_weekday(today)
    pending_assets = {o.data["asset"] for o in ledger.pending_orders()}
    stale = [a for a in leftovers()[0] if a not in pending_assets]
    if weekend:
        stale = [a for a in stale if cfg.assets[a].kind != "bist"]
    if stale:
        did(close_all(ledger, cfg, now, assets=stale, late=True, quote_fn=quote_fn))
    if weekend:
        return actions

    # 2) Gecikmeli verideki bekleyen emirler
    did(fill_pending(ledger, cfg, now, candle_fn))

    # 3) Gün başı kaydı: dünden kalanlar kapanınca yazılır ki günün sonucu temiz olsun.
    #    Öğlene kadar kapanmazlarsa "eksik" işaretiyle yine yazılır.
    if ledger.day_start(today) is None:
        pos, pend = leftovers()
        if not pos and not pend or now.time() >= NOON:
            ledger.append(
                "day_start",
                {
                    "day": today.isoformat(),
                    "equity": equity(ledger, cfg, now, quote_fn),
                    "btc": _price_or_none("BTC", cfg, now, quote_fn),
                    "altin": _price_or_none("ALTIN", cfg, now, quote_fn),
                    "eksik": bool(pos or pend),
                },
                now,
            )
            actions.append("Gün başı kaydı yazıldı" + (" (dünden kalan pozisyon kapanmadı)" if pos or pend else ""))

    # 4) Zarar-kes / kâr-al
    pending_assets = {o.data["asset"] for o in ledger.pending_orders()}
    _stops(ledger, cfg, now, quote_fn, did, only=set(ledger.positions()) - pending_assets)

    # 5) Planın kuralları
    plan = active_plan(ledger, today)
    if plan is not None:
        for r in plan.rules:
            asset = cfg.assets.get(r.asset)
            if asset is None or rule_fired(ledger, today, r.id) or now.time() > r.valid_until:
                continue
            if not clock.asset_tradable(asset, now, cfg):
                continue
            has_pos = r.asset in ledger.positions()
            if r.side == "sell" and not has_pos:
                continue
            try:
                q = quote_fn(r.asset, cfg, now)
            except NoData as e:
                _note_no_data(ledger, r.asset, e.reason, now, r.id)
                continue
            if not triggered(r, q):
                continue
            if r.side == "buy":
                res = place_order(ledger, cfg, r.asset, "buy", r.amount_tl, r.reason, now, rule_id=r.id,
                                  stop_pct=r.stop_pct, take_pct=r.take_pct, quote_fn=quote_fn)
            else:
                res = place_order(ledger, cfg, r.asset, "sell", None, r.reason, now, rule_id=r.id, quote_fn=quote_fn)
            did([res])

    # 6) Kapanış saatleri (BIST 17:50, diğerleri 18:00)
    pending_assets = {o.data["asset"] for o in ledger.pending_orders()}
    due, late = [], False
    for a in ledger.positions():
        if a in pending_assets:
            continue
        close = datetime.combine(today, clock.close_time(cfg.assets[a], today, cfg), clock.TZ)
        if now >= close:
            due.append(a)
            late = late or now > close + LATE_AFTER
    if due:
        did(close_all(ledger, cfg, now, assets=due, late=late, quote_fn=quote_fn))

    return actions
