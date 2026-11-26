import sqlite3
from datetime import date, datetime
from decimal import Decimal

import pytest

from asistan.clock import TZ
from asistan.ledger import Ledger

NOW = datetime(2026, 11, 30, 11, 0, tzinfo=TZ)
FILL_PRICE = Decimal("3003000")


def fill(led, order_id, side, amount, fee, asset="BTC", price=FILL_PRICE, ts=NOW):
    return led.append(
        "fill",
        {
            "order_id": order_id, "asset": asset, "side": side, "qty": str(Decimal(amount) / price),
            "raw_price": str(price), "fill_price": str(price), "amount_tl": str(amount), "fee_tl": str(fee),
            "source": "binance", "source_ts": ts.isoformat(), "delayed": False, "late": False,
            "stop_pct": "3", "take_pct": None, "rule_id": None, "reason": "test",
        },
        ts,
    )


def test_update_and_delete_are_blocked(tmp_path):
    led = Ledger(tmp_path / "d.sqlite", start_cash=Decimal("10000"))
    led.append("warning", {"m": "x"}, NOW)
    with pytest.raises(sqlite3.DatabaseError):
        led._db.execute("UPDATE events SET kind='x'")
    with pytest.raises(sqlite3.DatabaseError):
        led._db.execute("DELETE FROM events")


def test_chain_verifies_and_tampered_row_breaks_it(tmp_path):
    led = Ledger(tmp_path / "d.sqlite", start_cash=Decimal("10000"))
    led.append("warning", {"m": "x"}, NOW)
    assert led.verify_chain()
    led._db.execute("DROP TRIGGER events_no_update")
    led._db.execute("""UPDATE events SET data='{"m": "y"}' WHERE kind='warning'""")
    assert not led.verify_chain()


def test_start_event_written_once(tmp_path):
    p = tmp_path / "d.sqlite"
    Ledger(p, start_cash=Decimal("10000"))
    led = Ledger(p, start_cash=Decimal("10000"))
    assert len(led.events("start")) == 1
    assert led.cash() == Decimal("10000")


def test_cash_and_positions_from_fills(tmp_path):
    led = Ledger(tmp_path / "d.sqlite", start_cash=Decimal("10000"))
    o = led.append("order", {"asset": "BTC", "side": "buy", "status": "filled"}, NOW)
    fill(led, o.id, "buy", "3000", "3")
    assert led.cash() == Decimal("6997")
    pos = led.positions()["BTC"]
    assert pos.qty == Decimal("3000") / FILL_PRICE and pos.avg_cost == FILL_PRICE and pos.stop_pct == Decimal("3")


def test_sell_closes_position_and_returns_cash(tmp_path):
    led = Ledger(tmp_path / "d.sqlite", start_cash=Decimal("10000"))
    fill(led, 1, "buy", "3000", "3")
    fill(led, 2, "sell", "3100", "3.1")
    assert led.positions() == {}
    assert led.cash() == Decimal("10000") - Decimal("3003") + Decimal("3096.9")


def test_pending_orders_exclude_filled_and_cancelled(tmp_path):
    led = Ledger(tmp_path / "d.sqlite", start_cash=Decimal("10000"))
    a = led.append("order", {"asset": "THYAO", "side": "buy", "status": "pending"}, NOW)
    b = led.append("order", {"asset": "AKBNK", "side": "buy", "status": "pending"}, NOW)
    c = led.append("order", {"asset": "GARAN", "side": "buy", "status": "pending"}, NOW)
    fill(led, a.id, "buy", "1000", "2", asset="THYAO", price=Decimal("310"))
    led.append("cancel", {"order_id": b.id, "reason": "x"}, NOW)
    assert [e.id for e in led.pending_orders()] == [c.id]


def test_events_filter_by_day_and_day_start(tmp_path):
    led = Ledger(tmp_path / "d.sqlite", start_cash=Decimal("10000"))
    led.append("day_start", {"day": "2026-11-30", "equity": "10000"}, NOW)
    assert led.day_start(date(2026, 11, 30)).data["equity"] == "10000"
    assert led.day_start(date(2026, 12, 1)) is None
    assert [e.kind for e in led.events(day=date(2026, 11, 30))] == ["day_start"]
