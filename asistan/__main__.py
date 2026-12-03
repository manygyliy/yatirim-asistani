"""Komut satırı: .venv/bin/python -m asistan <komut>

Ajanlar işlemleri yalnızca bu komutlarla yapar. Hiçbir komut fiyat argümanı almaz.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import sys
from contextlib import contextmanager
from datetime import datetime, timedelta
from decimal import Decimal
from pathlib import Path

from . import clock
from .config import ROOT, load_config
from .ledger import Ledger, _default

DATA = ROOT / "veri"
LEDGER_PATH = DATA / "defter.sqlite"


def out(obj) -> None:
    print(json.dumps(obj, ensure_ascii=False, indent=2, default=_default))


@contextmanager
def locked():
    """Aynı anda iki işlemin (Bekçi ve bir ajan) defteri değiştirmesini önler."""
    DATA.mkdir(exist_ok=True)
    with open(DATA / ".kilit", "w") as f:
        fcntl.flock(f, fcntl.LOCK_EX)
        try:
            yield
        finally:
            fcntl.flock(f, fcntl.LOCK_UN)


def _open():
    cfg = load_config()
    return cfg, Ledger(LEDGER_PATH, start_cash=cfg.start_cash)


def cmd_watch(args) -> int:
    from .watchman import run_once

    with locked():
        cfg, led = _open()
        now = clock.now()
        try:
            actions = run_once(led, cfg, now)
        except Exception as e:
            led.append("warning", {"message": f"Bekçi hatası: {type(e).__name__}: {e}"}, now)
            raise
        in_window = clock.is_weekday(now.date()) and cfg.times.watch_from <= now.time() <= cfg.times.close.replace(minute=30)
        last = [e for e in led.events("run", day=now.date()) if e.data.get("tur") == "bekci"]
        heartbeat = in_window and (not last or now - last[-1].ts >= timedelta(minutes=55))
        if actions or heartbeat:
            led.append("run", {"tur": "bekci", "actions": actions}, now)
    out({"zaman": now, "islemler": actions})
    return 0


def _quote(asset, cfg, now):
    from . import prices

    return prices.get_quote(asset, cfg, now)


RUN_KINDS = ("sabah", "saatlik", "gece", "opus_extra", "aksam", "haftalik", "kacirildi", "limit")
CORE = ("BTC", "ETH", "ALTIN", "USD")
MOVE_PCT = Decimal("1.5")
NEAR_STOP_PCT = Decimal("1")


def cmd_quote(args) -> int:
    from .models import NoData

    cfg, _ = _open()
    try:
        q = _quote(args.asset, cfg, clock.now())
    except NoData as e:
        out({"varlik": args.asset, "veri_yok": e.reason})
        return 1
    out({"varlik": q.asset, "fiyat": q.price, "kaynak": q.source, "kaynak_zamani": q.source_ts, "gecikmeli": q.delayed})
    return 0


def cmd_snapshot(args) -> int:
    from .indicators import snapshot

    cfg, led = _open()
    assets = args.varliklar.split(",") if args.varliklar else None
    out(snapshot(led, cfg, clock.now(), quote_fn=_quote, assets=assets))
    return 0


def _num(value: str, name: str) -> Decimal:
    try:
        d = Decimal(str(value).replace(",", "."))
    except Exception:
        raise ValueError(f"{name} bir sayı olmalı (verilen: {value})") from None
    if not d.is_finite():
        raise ValueError(f"{name} bir sayı olmalı (verilen: {value})")
    return d


def _order(args, side) -> int:
    from .trading import place_order

    kw = {}
    amount = None
    if side == "buy":
        amount = _num(args.tutar, "tutar")
        kw = {"stop_pct": _num(args.stop, "zarar-kes"), "take_pct": _num(args.take, "kâr-al") if args.take else None}
    with locked():
        cfg, led = _open()
        now = clock.now()
        r = place_order(led, cfg, args.asset, side, amount, args.reason, now, quote_fn=_quote, **kw)
    out({"durum": r.status, "mesaj": r.message, "kayit": r.event_id})
    return 0 if r.status in ("filled", "pending") else 1


def cmd_buy(args) -> int:
    return _order(args, "buy")


def cmd_sell(args) -> int:
    return _order(args, "sell")


def cmd_plan_load(args) -> int:
    from .models import PlanError
    from .plan import load_plan

    raw = json.loads(Path(args.dosya).read_text(encoding="utf-8"))
    with locked():
        cfg, led = _open()
        try:
            p = load_plan(led, cfg, raw, clock.now())
        except PlanError as e:
            out({"durum": "reddedildi", "hatalar": e.errors})
            return 1
    out({"durum": "yuklendi", "kural_sayisi": len(p.rules)})
    return 0


def cmd_status(args) -> int:
    from .indicators import opus_left
    from .trading import equity

    cfg, led = _open()
    now = clock.now()
    out({
        "zaman": now, "nakit": led.cash(), "ozvarlik": equity(led, cfg, now, _quote),
        "pozisyonlar": {a: {"miktar": p.qty, "maliyet": p.avg_cost} for a, p in led.positions().items()},
        "bekleyen": [o.data for o in led.pending_orders()],
        "opus_kalan": opus_left(led, cfg, now), "defter_saglam": led.verify_chain(),
    })
    return 0


def cmd_log_run(args) -> int:
    from .indicators import opus_left

    if args.tur not in RUN_KINDS:
        out({"hata": f"Bilinmeyen tur: {args.tur}. Geçerli: {', '.join(RUN_KINDS)}"})
        return 1
    with locked():
        cfg, led = _open()
        now = clock.now()
        if args.tur == "opus_extra" and opus_left(led, cfg, now) <= 0:
            out({"hata": "Bugünkü ek Opus hakkı doldu"})
            return 1
        led.append("run", {"tur": args.tur, "note": args.note}, now)
        out({"durum": "kaydedildi", "tur": args.tur, "opus_kalan": opus_left(led, cfg, now)})
    return 0


def cmd_hourly_precheck(args) -> int:
    from .indicators import opus_left
    from .models import NoData
    from .plan import active_plan

    with locked():
        cfg, led = _open()
        now = clock.now()
        today = now.date()
        plan = active_plan(led, today)
        watch = set(CORE) | set(led.positions()) | ({r.asset for r in plan.rules} if plan else set())
        prev = [e for e in led.events("run", day=today) if e.data.get("tur") == "saatlik_on"]
        prev_prices = prev[-1].data.get("fiyatlar", {}) if prev else {}
        since = prev[-1].ts if prev else None
        reasons, prices_now = [], {}
        for a in sorted(watch):
            try:
                prices_now[a] = _quote(a, cfg, now).price
            except NoData as e:
                reasons.append(f"{a}: veri yok ({e.reason})")
                continue
            if a in prev_prices:
                chg = (prices_now[a] / Decimal(prev_prices[a]) - 1) * 100
                if abs(chg) >= MOVE_PCT:
                    reasons.append(f"{a}: son kontrolden bu yana %{chg:.2f} hareket")
        for a, p in led.positions().items():
            if a in prices_now:
                stop_price = p.avg_cost * (1 - p.stop_pct / 100)
                if prices_now[a] <= stop_price * (1 + NEAR_STOP_PCT / 100):
                    reasons.append(f"{a}: zarar-kes seviyesine %1'den yakın")
        if since is not None:
            fired = [e for e in led.events(day=today) if e.kind in ("order", "fill") and e.ts > since]
            if fired:
                reasons.append(f"Son kontrolden bu yana {len(fired)} işlem/emir kaydı var")
        led.append("run", {"tur": "saatlik_on", "fiyatlar": prices_now, "nedenler": reasons}, now)
        movement = [r for r in reasons if "veri yok" not in r]
        out({"onemli": bool(movement), "nedenler": reasons, "opus_kalan": opus_left(led, cfg, now)})
    return 0


def cmd_close_day(args) -> int:
    from .audit import audit_day
    from .performance import daily, record_day_end
    from .trading import close_all, fill_pending

    with locked():
        cfg, led = _open()
        now = clock.now()
        target = close_target_day(now, cfg)
        if target is None:
            out({"hata": f"Kapanış saati ({cfg.times.close.strftime('%H:%M')}) henüz gelmedi; gün kapatılmadı"})
            return 1
        from . import prices

        late_close, pending = [], set()
        if target == now.date():
            fill_pending(led, cfg, now, lambda a, c, t: prices.candle_after(a, c, t))
            pending = {o.data["asset"] for o in led.pending_orders()}
            still = [a for a in led.positions() if a not in pending]
            if still:
                close_dt = datetime.combine(target, cfg.times.close, clock.TZ)
                late = now > close_dt + timedelta(minutes=10)
                late_close = [r.message for r in close_all(led, cfg, now, assets=still, late=late, quote_fn=_quote)]
        else:
            pending = {o.data["asset"] for o in led.pending_orders()}
        record_day_end(led, cfg, now, _quote, day=target)
        audit = audit_day(led, cfg, target, now=now)
        out({"gun": target, "gec_calisti": target != now.date(), "kapanis_islemleri": late_close,
             "acik_kalan": sorted(led.positions()), "bekleyen": sorted(pending), "denetim": audit["ozet"],
             "zincir_saglam": audit["zincir_saglam"], "sonuc": daily(led, cfg, target)})
    return 0


def close_target_day(now, cfg):
    """Kapatılacak işlem günü. Kapanıştan sonra bugün; ertesi sabah ya da hafta sonu önceki hafta içi günü."""
    today = now.date()
    if clock.is_weekday(today) and now.time() >= cfg.times.close:
        return today
    if clock.is_weekday(today) and now.time() >= cfg.times.watch_from:
        return None
    d = today - timedelta(days=1)
    while not clock.is_weekday(d):
        d -= timedelta(days=1)
    return d


def cmd_export(args) -> int:
    from .export import todays_report_files, write_local_html, write_report_doc, write_state

    cfg, led = _open()
    now = clock.now()
    paths = {"durum": write_state(led, cfg, now, quote_fn=_quote)}
    reports = todays_report_files(now.date())
    if args.hafta:
        reports.append(ROOT / "raporlar" / f"{args.hafta}.md")
    for md in reports:
        if md.exists():
            paths["rapor:" + md.stem] = write_report_doc(md.stem, md)
    tpl = ROOT / "site" / "index.html"
    if tpl.exists():
        state = json.loads(paths["durum"].read_text(encoding="utf-8"))
        paths["yerel_html"] = write_local_html(state, template=tpl)
    out({k: str(v) for k, v in paths.items()})
    return 0


def cmd_verify_chain(args) -> int:
    _, led = _open()
    ok = led.verify_chain()
    out({"defter_saglam": ok, "kayit_sayisi": len(led.events())})
    return 0 if ok else 1


def cmd_process_requests(args) -> int:
    from .requests import process_requests

    out({"islenen": process_requests(ROOT)})
    return 0


def cmd_istek(args) -> int:
    from .istek_client import cmd_istek as run

    return run(args)


COMMANDS = {
    "process-requests": cmd_process_requests, "istek": cmd_istek,
    "watch": cmd_watch, "quote": cmd_quote, "snapshot": cmd_snapshot, "buy": cmd_buy, "sell": cmd_sell,
    "plan-load": cmd_plan_load, "status": cmd_status, "log-run": cmd_log_run, "hourly-precheck": cmd_hourly_precheck,
    "close-day": cmd_close_day, "export": cmd_export, "verify-chain": cmd_verify_chain,
}


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="asistan", description="Yatırım Asistanı komutları")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("watch", help="Bekçi turu (her 5 dakikada otomatik çalışır)")
    s = sub.add_parser("quote", help="Bir varlığın güncel değeri ve kaynağı")
    s.add_argument("asset")
    s = sub.add_parser("snapshot", help="Ajanlar için tam veri özeti (JSON)")
    s.add_argument("--varliklar", help="Virgülle ayrılmış liste (boşsa hepsi)")
    s = sub.add_parser("buy", help="Sanal alım. Değer kaynaktan o anda çekilir.")
    s.add_argument("asset")
    s.add_argument("tutar", help="TL tutarı")
    s.add_argument("--reason", required=True, help="Gerekçe (kaynaklarıyla)")
    s.add_argument("--stop", default="3", help="Zarar-kes yüzdesi (en fazla 3)")
    s.add_argument("--take", default=None, help="Kâr-al yüzdesi (isteğe bağlı)")
    s = sub.add_parser("sell", help="Sanal satış (pozisyonun tamamı)")
    s.add_argument("asset")
    s.add_argument("--reason", required=True)
    s = sub.add_parser("plan-load", help="Günlük plan JSON dosyasını doğrular ve yükler")
    s.add_argument("dosya")
    sub.add_parser("status", help="Nakit, pozisyonlar, Opus hakkı, defter durumu")
    s = sub.add_parser("log-run", help="Tur kaydı")
    s.add_argument("tur")
    s.add_argument("--note", default=None)
    sub.add_parser("hourly-precheck", help="Saatlik kontrol: önemli bir şey oldu mu?")
    sub.add_parser("close-day", help="Gün sonu: kapanış, denetim, günlük sonuç")
    s = sub.add_parser("export", help="site/durum.json ve bugünün raporlarını hazırlar")
    s.add_argument("--hafta", default=None, help="Haftalık rapor dosya adı (uzantısız), ör. hafta-2026-48")
    sub.add_parser("verify-chain", help="Defterin değiştirilmediğini doğrular")
    sub.add_parser("process-requests", help="(Bekçi) istekler/ klasöründeki istekleri işler")
    s = sub.add_parser("istek", help="(Bulut ajanı) istek gönderir ve sonucu bekler")
    s.add_argument("tur", help="status, buy, sell, plan, log-run, close-day, precheck, snapshot, export")
    s.add_argument("--json", default=None, help='Ek alanlar, ör. {"varlik":"BTC","tutar":"2000","gerekce":"..."}')
    s.add_argument("--dosya", default=None, help="Plan JSON dosyası (tur=plan)")
    s.add_argument("--bekle", default="600", help="En fazla bekleme süresi (saniye)")
    return p


def main(argv=None) -> int:
    args = build_parser().parse_args(argv)
    try:
        return COMMANDS[args.cmd](args)
    except Exception as e:  # her hata Türkçe ve JSON olarak döner
        out({"hata": f"{type(e).__name__}: {e}"})
        return 1


if __name__ == "__main__":
    sys.exit(main())
