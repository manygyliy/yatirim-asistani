from datetime import date, datetime, timedelta
from decimal import Decimal

import pytest

from asistan.clock import TZ
from asistan.plan import load_plan
from asistan.trading import place_order
from asistan.watchman import run_once
from tests.helpers import MON, Env

T1 = MON.replace(hour=11, minute=0)


@pytest.fixture
def env(tmp_path, cfg):
    e = Env(tmp_path, cfg)
    e.m.set("BTC", 3000000)
    e.m.set("ALTIN", 3000)
    e.m.set("THYAO", 310)
    return e


def run(env, at):
    return run_once(env.led, env.cfg, at, env.m.quote, env.m.candle_after)


def plan(env, *rules, at=MON.replace(hour=9, minute=40)):
    load_plan(env.led, env.cfg, {"tarih": "2026-11-30", "ozet": "test", "kurallar": list(rules)}, at)


def rule(**kw):
    r = {"id": "k1", "varlik": "BTC", "yon": "al", "tetik": "alti", "seviye": "3000000", "tutar_tl": "3000",
         "zarar_kes_yuzde": "3", "gecerlilik": "16:00", "gerekce": "test"}
    r.update(kw)
    return r


def buy(env, asset, amount, at=T1, **kw):
    return place_order(env.led, env.cfg, asset, "buy", Decimal(amount), "test", at, quote_fn=env.m.quote, **kw)


def test_weekend_does_nothing(env):
    assert run(env, datetime(2026, 11, 28, 11, 0, tzinfo=TZ)) == []
    assert env.led.events("day_start") == []


def test_day_start_written_once_with_benchmark_prices(env):
    run(env, MON.replace(hour=9, minute=55))
    run(env, MON.replace(hour=10, minute=0))
    ds = env.led.events("day_start")
    assert len(ds) == 1
    assert ds[0].data["equity"] == "10000.00" and ds[0].data["btc"] == "3000000" and ds[0].data["altin"] == "3000"


def test_rule_fires_only_once_per_day(env):
    plan(env, rule())
    run(env, T1)
    run(env, T1 + timedelta(minutes=5))
    orders = [e for e in env.led.events("order") if e.data["rule_id"] == "k1"]
    assert len(orders) == 1 and "BTC" in env.led.positions()


def test_rule_waits_until_triggered_and_respects_validity(env):
    plan(env, rule(seviye="2900000"))
    run(env, T1)
    assert env.led.events("order") == []
    env.m.set("BTC", 2890000)
    run(env, MON.replace(hour=16, minute=5))  # geçerlilik 16:00'da bitti
    assert env.led.events("order") == []


def test_sell_rule_without_position_does_nothing(env):
    plan(env, rule(id="s1", yon="sat", tetik="hemen", seviye=None, tutar_tl=None))
    run(env, T1)
    assert env.led.events("order") == [] and env.led.events("reject") == []


def test_stop_loss_sells_at_3_percent(env):
    buy(env, "BTC", "3000")
    env.m.set("BTC", 2915000)  # %2,8 düşüş
    run(env, T1 + timedelta(minutes=5))
    assert "BTC" in env.led.positions()
    env.m.set("BTC", 2905000)  # %3'ü aştı
    run(env, T1 + timedelta(minutes=10))
    assert "BTC" not in env.led.positions()
    assert "Zarar-kes" in env.led.events("order")[-1].data["reason"]


def test_take_profit_sells(env):
    buy(env, "BTC", "3000", take_pct=Decimal("2"))
    env.m.set("BTC", 3070000)
    run(env, T1 + timedelta(minutes=5))
    assert env.led.positions() == {}
    assert "Kâr-al" in env.led.events("order")[-1].data["reason"]


def test_closes_bist_at_1750_and_crypto_at_1800(env):
    buy(env, "BTC", "2000")
    buy(env, "THYAO", "2000")
    run(env, MON.replace(hour=17, minute=45))
    assert set(env.led.positions()) == {"BTC", "THYAO"}
    run(env, MON.replace(hour=17, minute=50))
    assert set(env.led.positions()) == {"BTC"}
    run(env, MON.replace(hour=18, minute=0))
    assert env.led.positions() == {}
    assert not any(e.data["late"] for e in env.led.events("fill"))


def test_late_wakeup_closes_previous_day_positions_marked_late(env):
    buy(env, "BTC", "3000")
    tue = datetime(2026, 12, 1, 9, 56, tzinfo=TZ)
    run(env, tue)
    f = env.led.events("fill")[-1].data
    assert f["side"] == "sell" and f["late"] is True and env.led.positions() == {}
    assert env.led.day_start(date(2026, 12, 1)) is not None


def test_close_after_1810_is_marked_late(env):
    buy(env, "BTC", "3000")
    run(env, MON.replace(hour=18, minute=40))
    assert env.led.events("fill")[-1].data["late"] is True


def test_no_data_on_rule_is_logged_once_per_half_hour(env):
    plan(env, rule(tetik="hemen", seviye=None))
    env.m.missing.add("BTC")
    run(env, T1)
    run(env, T1 + timedelta(minutes=5))
    assert len(env.led.events("no_data")) == 1
    env.m.missing.clear()
    run(env, T1 + timedelta(minutes=10))
    assert "BTC" in env.led.positions()  # veri gelince kural çalışır
