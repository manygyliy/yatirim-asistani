"""Değiştirilemez defter.

Her olay bir öncekinin hash'ini içerir (zincir). UPDATE ve DELETE SQLite trigger'larıyla engellenir.
Nakit ve pozisyonlar saklanmaz; her seferinde olaylardan yeniden hesaplanır.
"""
from __future__ import annotations

import hashlib
import json
import sqlite3
from datetime import date, datetime
from decimal import Decimal
from pathlib import Path

from .clock import TZ, now as clock_now
from .models import Event, Position

GENESIS = "0" * 64

SCHEMA = """
CREATE TABLE IF NOT EXISTS events (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  ts TEXT NOT NULL, kind TEXT NOT NULL, data TEXT NOT NULL,
  prev_hash TEXT NOT NULL, hash TEXT NOT NULL
);
CREATE TRIGGER IF NOT EXISTS events_no_update BEFORE UPDATE ON events
BEGIN SELECT RAISE(ABORT, 'defter değiştirilemez'); END;
CREATE TRIGGER IF NOT EXISTS events_no_delete BEFORE DELETE ON events
BEGIN SELECT RAISE(ABORT, 'defter değiştirilemez'); END;
"""


def _default(o):
    if isinstance(o, Decimal):
        return str(o)
    if isinstance(o, (datetime, date)):
        return o.isoformat()
    raise TypeError(f"JSON'a çevrilemez: {type(o)}")


def canonical(data: dict) -> str:
    return json.dumps(data, sort_keys=True, ensure_ascii=False, default=_default, separators=(",", ":"))


def _hash(prev: str, ts: str, kind: str, data_json: str) -> str:
    return hashlib.sha256((prev + ts + kind + data_json).encode("utf-8")).hexdigest()


def D(x) -> Decimal:
    return Decimal(str(x))


class Ledger:
    def __init__(self, path: Path, start_cash: Decimal | None = None):
        path = Path(path)
        path.parent.mkdir(parents=True, exist_ok=True)
        self._db = sqlite3.connect(path, isolation_level=None)
        self._db.executescript(SCHEMA)
        if start_cash is not None and not self.events("start"):
            self.append("start", {"cash": start_cash}, clock_now())

    # --- yazma ---
    def append(self, kind: str, data: dict, ts: datetime) -> Event:
        data_json = canonical(data)
        ts_s = ts.astimezone(TZ).isoformat()
        self._db.execute("BEGIN IMMEDIATE")
        try:
            row = self._db.execute("SELECT hash FROM events ORDER BY id DESC LIMIT 1").fetchone()
            prev = row[0] if row else GENESIS
            h = _hash(prev, ts_s, kind, data_json)
            cur = self._db.execute(
                "INSERT INTO events(ts, kind, data, prev_hash, hash) VALUES (?,?,?,?,?)",
                (ts_s, kind, data_json, prev, h),
            )
            self._db.execute("COMMIT")
        except Exception:
            self._db.execute("ROLLBACK")
            raise
        return Event(cur.lastrowid, datetime.fromisoformat(ts_s), kind, json.loads(data_json), prev, h)

    # --- okuma ---
    def _rows(self):
        return self._db.execute("SELECT id, ts, kind, data, prev_hash, hash FROM events ORDER BY id").fetchall()

    def events(self, kind: str | None = None, day: date | None = None) -> list[Event]:
        out = []
        for i, ts, k, data, prev, h in self._rows():
            if kind is not None and k != kind:
                continue
            t = datetime.fromisoformat(ts)
            if day is not None and t.astimezone(TZ).date() != day:
                continue
            out.append(Event(i, t, k, json.loads(data), prev, h))
        return out

    def verify_chain(self) -> bool:
        prev = GENESIS
        for _i, ts, k, data, p, h in self._rows():
            if p != prev or _hash(p, ts, k, data) != h:
                return False
            prev = h
        return True

    def cash(self) -> Decimal:
        starts = self.events("start")
        total = D(starts[0].data["cash"]) if starts else Decimal("0")
        for e in self.events("fill"):
            amt, fee = D(e.data["amount_tl"]), D(e.data["fee_tl"])
            total += -(amt + fee) if e.data["side"] == "buy" else (amt - fee)
        return total

    def positions(self) -> dict[str, Position]:
        pos: dict[str, Position] = {}
        for e in self.events("fill"):
            d = e.data
            if d["side"] == "buy":
                pos[d["asset"]] = Position(
                    asset=d["asset"],
                    qty=D(d["qty"]),
                    avg_cost=D(d["fill_price"]),
                    stop_pct=D(d["stop_pct"]),
                    take_pct=D(d["take_pct"]) if d.get("take_pct") is not None else None,
                    opened_event_id=e.id,
                    opened_ts=e.ts,
                )
            else:
                pos.pop(d["asset"], None)
        return pos

    def pending_orders(self) -> list[Event]:
        done = {e.data.get("order_id") for e in self.events() if e.kind in ("fill", "cancel")}
        return [e for e in self.events("order") if e.data.get("status") == "pending" and e.id not in done]

    def day_start(self, day: date) -> Event | None:
        return next((e for e in self.events("day_start") if e.data.get("day") == day.isoformat()), None)
