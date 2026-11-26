from datetime import datetime, timedelta
from decimal import Decimal

import pytest

from asistan.clock import TZ
from asistan.trading import close_all, equity, fill_pending, place_order
from tests.helpers import MON, Env


@pytest.fixture
def env(tmp_path, cfg):
    e = Env(tmp_path, cfg)
    e.m.set("BTC", 3000000)
    e.m.set("ALTIN", 3000, lag_min=0)
    e.m.set("THYAO", 310, lag_min=0)
    return e


def buy(env, asset, amount, now=MON, **kw):
    return place_order(env.led, env.cfg, asset, "buy", Decimal(str(amount)), "test gerekçe", now, quote_fn=env.m.quote, **kw)


def sell(env, asset, now=MON, **kw):
    return place_order(env.led, env.cfg, asset, "sell", None, "test satış", now, quote_fn=env.m.quote, **kw)


def test_buy_over_40_percent_rejected(env):
    r = buy(env, "BTC", 4500)
    assert r.status == "rejected" and "%40" in r.message
    assert env.led.cash() == Decimal("10000")


def test_buy_applies_spread_and_fee(env):
    r = buy(env, "ALTIN", 1000)
    assert r.status == "filled"
    f = env.led.events("fill")[-1].data
    assert Decimal(f["raw_price"]) == Decimal("3000")
    assert Decimal(f["fill_price"]) == Decimal("3015.00")  # %1 farkın yarısı
    assert Decimal(f["fee_tl"]) == Decimal("0")
    buy(env, "THYAO", 1000)
    f = env.led.events("fill")[-1].data
    assert Decimal(f["fee_tl"]) == Decimal("2.00")  # %0,2 komisyon
    assert env.led.cash() == Decimal("10000") - Decimal("1000") - Decimal("1002.00")


def test_sell_applies_spread_and_fee(env):
    buy(env, "ALTIN", 1000)
    sell(env, "ALTIN")
    f = env.led.events("fill")[-1].data
    assert Decimal(f["fill_price"]) == Decimal("2985.00")
    assert env.led.positions() == {}


def test_no_data_means_no_trade(env):
    env.m.missing.add("BTC")
    r = buy(env, "BTC", 1000)
    assert r.status == "no_data"
    assert env.led.cash() == Decimal("10000") and env.led.events("fill") == []
    assert env.led.events("no_data")[-1].data["asset"] == "BTC"


def test_reason_is_recorded_before_fill(env):
    buy(env, "BTC", 1000)
    kinds = [e.kind for e in env.led.events()]
    assert kinds.index("order") < kinds.index("fill")
    assert env.led.events("order")[-1].data["reason"] == "test gerekçe"


def test_delayed_bist_order_pends_then_fills_at_first_candle_after(env):
    env.m.set("THYAO", 310, lag_min=15)
    r = buy(env, "THYAO", 1000)
    assert r.status == "pending" and env.led.events("fill") == []
    assert fill_pending(env.led, env.cfg, MON + timedelta(minutes=5), env.m.candle_after) == []  # mum henüz yok
    env.m.add_candle("THYAO", MON - timedelta(minutes=1), 305)  # emirden önceki mum kullanılmamalı
    env.m.add_candle("THYAO", MON + timedelta(minutes=1), 312)
    res = fill_pending(env.led, env.cfg, MON + timedelta(minutes=17), env.m.candle_after)
    assert [x.status for x in res] == ["filled"]
    f = env.led.events("fill")[-1].data
    assert Decimal(f["raw_price"]) == Decimal("312") and f["delayed"] is True
    assert f["source_ts"] == (MON + timedelta(minutes=1)).isoformat()


def test_pending_bist_buy_cancelled_at_1750_if_unfilled(env):
    env.m.set("THYAO", 310, lag_min=15)
    at = MON.replace(hour=17, minute=25)
    assert buy(env, "THYAO", 1000, now=at).status == "pending"
    res = fill_pending(env.led, env.cfg, MON.replace(hour=17, minute=50), env.m.candle_after)
    assert [x.status for x in res] == ["cancelled"]
    assert env.led.positions() == {} and env.led.pending_orders() == []


def test_second_order_while_pending_rejected(env):
    env.m.set("THYAO", 310, lag_min=15)
    buy(env, "THYAO", 1000)
    r = buy(env, "THYAO", 500)
    assert r.status == "rejected" and "bekleyen" in r.message


def test_already_open_position_rejected(env):
    buy(env, "BTC", 1000)
    assert buy(env, "BTC", 1000).status == "rejected"


def test_sell_without_position_rejected(env):
    assert sell(env, "BTC").status == "rejected"


def test_stop_above_3_rejected(env):
    r = buy(env, "BTC", 1000, stop_pct=Decimal("5"))
    assert r.status == "rejected" and "%3" in r.message


def test_bist_after_last_order_time_rejected(env):
    r = buy(env, "THYAO", 1000, now=MON.replace(hour=17, minute=31))
    assert r.status == "rejected" and "17:30" in r.message


def test_weekend_buy_rejected(env):
    r = buy(env, "BTC", 1000, now=datetime(2026, 11, 28, 11, 0, tzinfo=TZ))
    assert r.status == "rejected"


def test_daily_loss_halt_blocks_buys_but_allows_sells(env):
    env.led.append("day_start", {"day": "2026-11-30", "equity": "10000"}, MON)
    buy(env, "BTC", 4000)
    env.m.set("BTC", 2850000)  # %5 düşüş -> özvarlık ~9800
    env.m.set("ETH", 80000)
    env.led.append("day_start", {"day": "2026-11-30", "equity": "10300"}, MON)  # ilk kayıt geçerli
    assert equity(env.led, env.cfg, MON, env.m.quote) < Decimal("9800")
    env.m.set("BTC", 1500000)  # sert düşüş: özvarlık < 9500
    r = buy(env, "ETH", 500)
    assert r.status == "rejected" and "%5" in r.message
    assert sell(env, "BTC").status == "filled"


def test_close_all_sells_everything_marked_late(env):
    buy(env, "BTC", 1000)
    buy(env, "ALTIN", 1000)
    res = close_all(env.led, env.cfg, MON.replace(hour=18, minute=40), late=True, quote_fn=env.m.quote)
    assert [r.status for r in res] == ["filled", "filled"]
    assert all(e.data["late"] for e in env.led.events("fill") if e.data["side"] == "sell")
    assert env.led.positions() == {}


def test_equity_uses_last_fill_price_when_quote_missing(env):
    buy(env, "BTC", 1000)
    env.m.missing.add("BTC")
    assert equity(env.led, env.cfg, MON, env.m.quote) == env.led.cash() + Decimal("1000")
