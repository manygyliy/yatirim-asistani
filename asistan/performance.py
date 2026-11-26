"""Performans: günlük sonuç, özvarlık eğrisi, kıyas senaryoları ve isabet oranı (net maliyetlerle)."""
from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal

from . import clock
from .config import Config
from .ledger import D, Ledger
from .models import NoData
from .prices import get_quote
from .trading import equity

CENT = Decimal("0.01")


def round_trips(ledger: Ledger, day: date | None = None) -> list[dict]:
    """Kapanmış alım-satım çiftleri, net sonuçlarıyla."""
    open_buys: dict[str, dict] = {}
    trips = []
    for e in ledger.events("fill"):
        d = e.data
        if d["side"] == "buy":
            open_buys[d["asset"]] = {**d, "_ts": e.ts}
            continue
        b = open_buys.pop(d["asset"], None)
        if b is None:
            continue
        cost = D(b["amount_tl"]) + D(b["fee_tl"])
        proceeds = D(d["amount_tl"]) - D(d["fee_tl"])
        if day is None or e.ts.astimezone(clock.TZ).date() == day:
            trips.append({
                "varlik": d["asset"], "alis_zamani": b["_ts"].isoformat(), "satis_zamani": e.ts.isoformat(),
                "maliyet": str(cost), "gelir": str(proceeds), "net_tl": str((proceeds - cost).quantize(CENT)),
                "net_yuzde": str(((proceeds / cost - 1) * 100).quantize(CENT)), "satis_nedeni": d["reason"],
                "gec": bool(d.get("late")),
            })
    return trips


def hit_rate(ledger: Ledger, day: date | None = None) -> dict:
    trips = round_trips(ledger, day)
    wins = sum(1 for t in trips if D(t["net_tl"]) > 0)
    return {"isabetli": wins, "toplam": len(trips), "oran": (Decimal(wins) / len(trips) * 100).quantize(CENT) if trips else None}


def _price(asset, cfg, now, quote_fn):
    try:
        return quote_fn(asset, cfg, now).price
    except NoData:
        return None


def record_day_end(ledger: Ledger, cfg: Config, now: datetime, quote_fn=get_quote, day: date | None = None):
    today = now.astimezone(clock.TZ).date()
    day = day or today
    existing = [e for e in ledger.events("day_end") if e.data.get("day") == day.isoformat()]
    if existing:
        return existing[-1]
    return ledger.append("day_end", {
        "day": day.isoformat(), "equity": equity(ledger, cfg, now, quote_fn),
        "btc": _price("BTC", cfg, now, quote_fn), "altin": _price("ALTIN", cfg, now, quote_fn),
        "acik_pozisyon": sorted(ledger.positions()), "gec": day != today,
    }, now)


def _day_end(ledger: Ledger, day: date):
    return next((e for e in reversed(ledger.events("day_end")) if e.data.get("day") == day.isoformat()), None)


def daily(ledger: Ledger, cfg: Config, day: date) -> dict:
    ds, de = ledger.day_start(day), _day_end(ledger, day)
    start = ds.data["equity"] if ds else None
    end = de.data["equity"] if de else None
    change = None if start is None or end is None else (D(end) - D(start)).quantize(CENT)
    trips = round_trips(ledger, day)
    return {
        "gun": day.isoformat(), "baslangic": start, "bitis": end,
        "degisim_tl": None if change is None else str(change),
        "degisim_yuzde": None if change is None else str((change / D(start) * 100).quantize(CENT)),
        "islem_sayisi": len(trips), "islemler": trips, "isabet": hit_rate(ledger, day),
    }


def curve(ledger: Ledger) -> list[dict]:
    seen = {}
    for e in ledger.events("day_end"):
        seen[e.data["day"]] = e.data["equity"]
    return [{"gun": k, "ozvarlik": v} for k, v in sorted(seen.items())]


def benchmarks(ledger: Ledger, cfg: Config) -> dict:
    """Hiç işlem yapmasaydık / sadece BTC / sadece altın tutsaydık."""
    start = cfg.start_cash
    first = next((e for e in ledger.events("day_start")), None)
    last = next((e for e in reversed(ledger.events("day_end"))), None)

    def hold(key):
        if not first or not last or first.data.get(key) is None or last.data.get(key) is None:
            return None
        return str((start * D(last.data[key]) / D(first.data[key])).quantize(CENT))

    return {"nakit": str(start), "btc_tut": hold("btc"), "altin_tut": hold("altin"),
            "baslangic_gunu": first.data["day"] if first else None, "son_gun": last.data["day"] if last else None}
