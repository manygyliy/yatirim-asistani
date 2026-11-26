"""Akşam denetimi: her işlemin fiyatı, kaynağın geçmiş dakika mumuyla karşılaştırılır."""
from __future__ import annotations

from datetime import date, datetime
from decimal import Decimal

from . import clock
from .config import Config
from .ledger import D, Ledger

TOL = {"gold": Decimal("0.003")}  # altın iki ayrı seriden hesaplandığı için biraz daha geniş
DEFAULT_TOL = Decimal("0.001")


def audit_day(ledger: Ledger, cfg: Config, day: date, candle_fn=None, now: datetime | None = None) -> dict:
    if candle_fn is None:
        from . import prices

        candle_fn = prices.candle_at
    results, summary = [], {"ok": 0, "uyusmazlik": 0, "dogrulanamadi": 0}
    for f in ledger.events("fill", day=day):
        d = f.data
        a = cfg.assets.get(d["asset"])
        ts = datetime.fromisoformat(d["source_ts"])
        raw = D(d["raw_price"])
        c = candle_fn(d["asset"], cfg, ts) if a else None
        if c is None:
            status = "dogrulanamadi"
        else:
            tol = TOL.get(a.kind, DEFAULT_TOL)
            status = "ok" if c.low * (1 - tol) <= raw <= c.high * (1 + tol) else "uyusmazlik"
        summary[status] += 1
        results.append({
            "fill_id": f.id, "varlik": d["asset"], "yon": d["side"], "ham_fiyat": d["raw_price"],
            "kaynak_zamani": d["source_ts"], "durum": status,
            "mum": None if c is None else {"baslangic": c.start.isoformat(), "dusuk": str(c.low), "yuksek": str(c.high)},
        })
    report = {"gun": day.isoformat(), "sonuclar": results, "ozet": summary, "zincir_saglam": ledger.verify_chain()}
    ledger.append("audit", report, now or clock.now())
    return report


def latest_audit_status(ledger: Ledger, day: date) -> dict[int, str]:
    audits = [e for e in ledger.events("audit") if e.data.get("gun") == day.isoformat()]
    if not audits:
        return {}
    return {r["fill_id"]: r["durum"] for r in audits[-1].data["sonuclar"]}
