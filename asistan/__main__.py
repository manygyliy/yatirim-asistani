"""Komut satırı: .venv/bin/python -m asistan <komut>

Ajanlar işlemleri yalnızca bu komutlarla yapar. Hiçbir komut fiyat argümanı almaz.
"""
from __future__ import annotations

import argparse
import fcntl
import json
import sys
from contextlib import contextmanager
from datetime import timedelta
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
        actions = run_once(led, cfg, now)
        in_window = clock.is_weekday(now.date()) and cfg.times.watch_from <= now.time() <= cfg.times.close.replace(minute=30)
        last = [e for e in led.events("run", day=now.date()) if e.data.get("tur") == "bekci"]
        heartbeat = in_window and (not last or now - last[-1].ts >= timedelta(minutes=55))
        if actions or heartbeat:
            led.append("run", {"tur": "bekci", "actions": actions}, now)
    out({"zaman": now, "islemler": actions})
    return 0


COMMANDS = {"watch": cmd_watch}


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="asistan", description="Yatırım Asistanı komutları")
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("watch", help="Bekçi turu (her 5 dakikada otomatik çalışır)")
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
