"""Teknik göstergeler ve ajanlara verilen veri özeti.

Veri yetersizse gösterge None döner; hiçbir değer uydurulmaz.
"""
from __future__ import annotations

from datetime import datetime
from decimal import Decimal

from . import clock
from .config import Config
from .ledger import D, Ledger
from .models import NoData
from .plan import active_plan
from .prices import candles as get_candles, get_quote
from .trading import equity

Q4 = Decimal("0.0001")


def sma(values: list[Decimal], n: int) -> Decimal | None:
    if len(values) < n:
        return None
    return sum(values[-n:]) / n


def _ema_series(values: list[Decimal], n: int) -> list[Decimal]:
    if len(values) < n:
        return []
    k = Decimal(2) / (n + 1)
    e = sum(values[:n]) / n
    out = [e]
    for v in values[n:]:
        e = v * k + e * (1 - k)
        out.append(e)
    return out


def ema(values: list[Decimal], n: int) -> Decimal | None:
    s = _ema_series(values, n)
    return s[-1] if s else None


def rsi(values: list[Decimal], n: int = 14) -> Decimal | None:
    """Wilder yöntemi."""
    if len(values) < n + 1:
        return None
    ch = [b - a for a, b in zip(values, values[1:])]
    gain = sum(c for c in ch[:n] if c > 0) / n
    loss = sum(-c for c in ch[:n] if c < 0) / n
    for c in ch[n:]:
        gain = (gain * (n - 1) + max(c, 0)) / n
        loss = (loss * (n - 1) + max(-c, 0)) / n
    if loss == 0:
        return Decimal(100)
    return 100 - 100 / (1 + gain / loss)


def macd(values: list[Decimal]) -> tuple[Decimal, Decimal, Decimal] | None:
    """MACD(12, 26, 9): (macd, sinyal, histogram)."""
    e12, e26 = _ema_series(values, 12), _ema_series(values, 26)
    if not e26:
        return None
    line = [a - b for a, b in zip(e12[len(e12) - len(e26):], e26)]
    sig = _ema_series(line, 9)
    if not sig:
        return None
    return line[-1], sig[-1], line[-1] - sig[-1]


def _r(x: Decimal | None) -> str | None:
    return None if x is None else str(x.quantize(Q4))


def indicator_block(closes: list[Decimal]) -> dict:
    m = macd(closes)
    chg = None
    if len(closes) >= 2 and closes[0] != 0:
        chg = (closes[-1] / closes[0] - 1) * 100
    return {
        "mum_sayisi": len(closes),
        "son_kapanis": _r(closes[-1]) if closes else None,
        "sma20": _r(sma(closes, 20)),
        "ema9": _r(ema(closes, 9)),
        "ema21": _r(ema(closes, 21)),
        "rsi14": _r(rsi(closes, 14)),
        "macd": None if m is None else {"macd": _r(m[0]), "sinyal": _r(m[1]), "histogram": _r(m[2])},
        "donem_degisim_yuzde": _r(chg),
    }


def opus_left(ledger: Ledger, cfg: Config, now: datetime) -> int:
    used = sum(1 for e in ledger.events("run", day=now.astimezone(clock.TZ).date()) if e.data.get("tur") == "opus_extra")
    return max(cfg.risk.max_opus_extra - used, 0)


def snapshot(ledger: Ledger, cfg: Config, now: datetime, quote_fn=get_quote, candles_fn=get_candles,
             assets: list[str] | None = None) -> dict:
    today = now.astimezone(clock.TZ).date()
    out_assets = {}
    for a in assets or list(cfg.assets):
        acfg = cfg.assets[a]
        blocks = {}
        for interval in ("15m", "1h"):
            cs = candles_fn(a, cfg, interval, 100)
            if cs:
                blocks[interval] = {**indicator_block([c.close for c in cs]), "son_mum_zamani": cs[-1].start.isoformat()}
            else:
                blocks[interval] = {"veri_yok": "mum verisi alınamadı"}
        try:
            q = quote_fn(a, cfg, now)
        except NoData as e:
            out_assets[a] = {"ad": acfg.name, "veri_yok": e.reason, "islem_goruyor": False, "gostergeler": blocks,
                             "not": "Anlık fiyat yok; göstergeler son mumlardan (zamanı belirtilmiş) hesaplandı"}
            continue
        out_assets[a] = {
            "ad": acfg.name, "fiyat": str(q.price), "kaynak": q.source, "kaynak_zamani": q.source_ts.isoformat(),
            "gecikmeli": q.delayed, "islem_goruyor": clock.asset_tradable(acfg, now, cfg),
            "gostergeler": blocks,
            **({"not": "Göstergeler ons altın (USD) mumlarından hesaplandı"} if acfg.kind == "gold" else {}),
        }
    plan = active_plan(ledger, today)
    ds = ledger.day_start(today)
    positions = []
    for p in ledger.positions().values():
        cur = out_assets.get(p.asset, {}).get("fiyat")
        positions.append({
            "varlik": p.asset, "miktar": str(p.qty), "maliyet": str(p.avg_cost), "zarar_kes_yuzde": str(p.stop_pct),
            "kar_al_yuzde": None if p.take_pct is None else str(p.take_pct), "guncel_fiyat": cur,
            "degisim_yuzde": None if cur is None else _r((D(cur) / p.avg_cost - 1) * 100),
        })
    return {
        "zaman": now.isoformat(),
        "nakit": str(ledger.cash()),
        "ozvarlik": str(equity(ledger, cfg, now, quote_fn)),
        "gun_basi_ozvarlik": ds.data["equity"] if ds else None,
        "pozisyonlar": positions,
        "bekleyen_emirler": [{"id": o.id, **o.data} for o in ledger.pending_orders()],
        "plan": None if plan is None else {
            "ozet": plan.summary,
            "kurallar": [{"id": r.id, "varlik": r.asset, "yon": r.side, "tetik": r.trigger,
                          "seviye": None if r.level is None else str(r.level),
                          "tutar_tl": None if r.amount_tl is None else str(r.amount_tl),
                          "gecerlilik": r.valid_until.strftime("%H:%M")} for r in plan.rules],
        },
        "bugun_islemler": [e.data for e in ledger.events("fill", day=today)],
        "opus_kalan": opus_left(ledger, cfg, now),
        "varliklar": out_assets,
    }
