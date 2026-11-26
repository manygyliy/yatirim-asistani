"""Site için veri dışa aktarımı (site/durum.json) ve yedek yerel HTML."""
from __future__ import annotations

import json
from datetime import date, datetime, timedelta
from pathlib import Path

from . import clock
from .audit import latest_audit_status
from .config import ROOT, Config
from .ledger import Ledger, _default
from .performance import benchmarks, curve, daily, hit_rate
from .plan import active_plan
from .prices import get_quote
from .trading import equity

MAX_BYTES = 200 * 1024
WARN_KINDS = ("warning", "no_data", "reject")
WARN_RUNS = ("kacirildi", "limit")


def _assumptions(cfg: Config) -> list[str]:
    out = []
    kinds = {}
    for a in cfg.assets.values():
        if a.assumption:
            kinds.setdefault(a.kind, a)
    if "bist" in kinds:
        out.append(f"BIST komisyonu yön başına %{kinds['bist'].fee_rate * 100:.2f} (varsayım; aracı kuruma göre değişir)")
    if "gold" in kinds:
        out.append(f"Gram altın alış-satış farkı toplam %{kinds['gold'].spread_rate * 100:.2f} (varsayım)")
    if "fx" in kinds:
        out.append(f"Dolar/TL alış-satış farkı toplam %{kinds['fx'].spread_rate * 100:.2f} (varsayım)")
    out.append("Gram altın = ons altın (GC=F vadeli) × dolar/TL ÷ 31,1035 olarak hesaplanır")
    return out


def _report_list(reports_dir: Path, limit: int = 30) -> list[dict]:
    items = []
    for p in sorted(Path(reports_dir).glob("*.md"), reverse=True)[:limit]:
        text = p.read_text(encoding="utf-8")
        lines = [l for l in text.splitlines() if l.strip()]
        title = next((l.lstrip("# ").strip() for l in lines if l.startswith("#")), p.stem)
        body = next((l for l in lines if not l.startswith("#")), "")
        items.append({"tarih": p.stem, "baslik": title, "ozet": body[:400]})
    return items


def _fill_view(e, audit: dict[int, str]) -> dict:
    d = e.data
    return {
        "id": e.id, "zaman": e.ts.isoformat(), "varlik": d["asset"], "yon": d["side"], "miktar": d["qty"],
        "ham_fiyat": d["raw_price"], "gerceklesme_fiyati": d["fill_price"], "tutar_tl": d["amount_tl"],
        "komisyon_tl": d["fee_tl"], "kaynak": d["source"], "kaynak_zamani": d["source_ts"],
        "gecikmeli": d.get("delayed", False), "gec": d.get("late", False), "gerekce": d["reason"],
        "kural": d.get("rule_id"), "denetim": audit.get(e.id),
    }


def build_state(ledger: Ledger, cfg: Config, now: datetime, reports_dir: Path, memory_path: Path, quote_fn=get_quote) -> dict:
    today = now.astimezone(clock.TZ).date()
    plan = active_plan(ledger, today)
    week = [today - timedelta(days=i) for i in range(7)]
    warnings = []
    for e in ledger.events(day=today):
        if e.kind in WARN_KINDS:
            warnings.append({"zaman": e.ts.isoformat(), "tur": e.kind,
                             "mesaj": e.data.get("message") or "; ".join(e.data.get("errors", [])) or e.kind})
        elif e.kind == "run" and e.data.get("tur") in WARN_RUNS:
            warnings.append({"zaman": e.ts.isoformat(), "tur": e.data["tur"], "mesaj": e.data.get("note") or e.data["tur"]})
    memory = Path(memory_path).read_text(encoding="utf-8") if Path(memory_path).exists() else ""
    runs = [e for e in ledger.events("run", day=today)]
    return {
        "son_guncelleme": now.isoformat(),
        "baslangic_nakit": str(cfg.start_cash),
        "ozvarlik": str(equity(ledger, cfg, now, quote_fn)),
        "nakit": str(ledger.cash()),
        "pozisyonlar": [{"varlik": p.asset, "miktar": str(p.qty), "maliyet": str(p.avg_cost),
                         "zarar_kes_yuzde": str(p.stop_pct), "acilis": p.opened_ts.isoformat()}
                        for p in ledger.positions().values()],
        "bekleyen": [{"varlik": o.data["asset"], "yon": o.data["side"], "zaman": o.ts.isoformat()} for o in ledger.pending_orders()],
        "plan": None if plan is None else {"ozet": plan.summary, "kurallar": [
            {"id": r.id, "varlik": r.asset, "yon": r.side, "tetik": r.trigger,
             "seviye": None if r.level is None else str(r.level),
             "tutar_tl": None if r.amount_tl is None else str(r.amount_tl), "zarar_kes_yuzde": str(r.stop_pct),
             "kar_al_yuzde": None if r.take_pct is None else str(r.take_pct),
             "gecerlilik": r.valid_until.strftime("%H:%M"), "gerekce": r.reason} for r in plan.rules]},
        "bugun": daily(ledger, cfg, today),
        "bugun_islemler": [_fill_view(e, latest_audit_status(ledger, today)) for e in ledger.events("fill", day=today)],
        "islem_defteri": [_fill_view(e, latest_audit_status(ledger, e.ts.astimezone(clock.TZ).date()))
                          for d in week for e in ledger.events("fill", day=d)],
        "egri": curve(ledger),
        "kiyas": benchmarks(ledger, cfg),
        "isabet": hit_rate(ledger),
        "raporlar": _report_list(reports_dir),
        "olay_hafizasi": memory,
        "varsayimlar": _assumptions(cfg),
        "uyarilar": warnings,
        "turlar": [{"zaman": e.ts.isoformat(), "tur": e.data.get("tur")} for e in runs if e.data.get("tur") != "bekci"][-20:],
        "defter_saglam": ledger.verify_chain(),
    }


def _dump(state: dict) -> str:
    return json.dumps(state, ensure_ascii=False, default=_default, separators=(",", ":"))


def write_state(ledger: Ledger, cfg: Config, now: datetime, path: Path = ROOT / "site" / "durum.json",
                reports_dir: Path = ROOT / "raporlar", memory_path: Path = ROOT / "hafiza" / "olaylar.md",
                quote_fn=get_quote) -> Path:
    state = build_state(ledger, cfg, now, reports_dir, memory_path, quote_fn)
    text = _dump(state)
    while len(text.encode("utf-8")) > MAX_BYTES and state["raporlar"]:
        state["raporlar"].pop()
        text = _dump(state)
    if len(text.encode("utf-8")) > MAX_BYTES:  # olay hafızası çok büyüdüyse en yeni kısmı tut
        keep = MAX_BYTES - (len(text.encode("utf-8")) - len(state["olay_hafizasi"].encode("utf-8"))) - 1024
        state["olay_hafizasi"] = "…(eski kayıtlar hafiza/olaylar.md dosyasında)\n" + state["olay_hafizasi"][-max(keep // 2, 0):]
        text = _dump(state)
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")
    return path


def todays_report_files(day: date, reports_dir: Path = ROOT / "raporlar") -> list[Path]:
    """Bugünün raporları: YYYY-MM-DD.md, YYYY-MM-DD-sabah.md gibi. Haftalık rapor cuma günü ayrıca eklenir."""
    return sorted(p for p in Path(reports_dir).glob(f"{day.isoformat()}*.md"))


def write_report_doc(key, markdown_path: Path, out_dir: Path = ROOT / "site") -> Path:
    key = key.isoformat() if isinstance(key, date) else str(key)
    p = Path(out_dir) / f"rapor-{key}.json"
    p.write_text(json.dumps({"tarih": key, "markdown": Path(markdown_path).read_text(encoding="utf-8")},
                            ensure_ascii=False), encoding="utf-8")
    return p


def write_local_html(state: dict, path: Path = ROOT / "site" / "yerel.html", template: Path = ROOT / "site" / "index.html") -> Path:
    """Yedek plan: sitenin aynısını, veri gömülü olarak klasöre yazar."""
    data = _dump(state).replace("<", "\\u003c")
    html = Path(template).read_text(encoding="utf-8").replace("/*YEREL_VERI*/null", data)
    Path(path).write_text(html, encoding="utf-8")
    return Path(path)
