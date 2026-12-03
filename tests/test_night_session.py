"""Özel (gece) kripto seansı."""
from dataclasses import replace
from datetime import datetime, timedelta
from decimal import Decimal

import pytest

from asistan.clock import TZ, asset_tradable
from asistan.config import SpecialSession
from asistan.trading import place_order
from asistan.watchman import run_once
from tests.helpers import Env

START = datetime(2026, 12, 3, 22, 30, tzinfo=TZ)
END = datetime(2026, 12, 4, 9, 30, tzinfo=TZ)


@pytest.fixture
def ncfg(cfg):
    return replace(cfg, special=SpecialSession(START, END, frozenset({"BTC", "ETH"})))


@pytest.fixture
def env(tmp_path, ncfg):
    e = Env(tmp_path, ncfg)
    e.m.set("BTC", 3000000)
    e.m.set("ETH", 80000)
    return e


def test_crypto_tradable_only_inside_session(ncfg):
    assert asset_tradable(ncfg.assets["BTC"], START + timedelta(hours=2), ncfg)
    assert not asset_tradable(ncfg.assets["THYAO"], START + timedelta(hours=2), ncfg)
    assert not asset_tradable(ncfg.assets["BTC"], END + timedelta(minutes=1), ncfg)


def test_night_buy_survives_watch_and_closes_at_session_end(env):
    at = START + timedelta(hours=1)
    assert place_order(env.led, env.cfg, "BTC", "buy", Decimal("2000"), "gece", at, quote_fn=env.m.quote).status == "filled"
    run_once(env.led, env.cfg, at + timedelta(minutes=10), env.m.quote, env.m.candle_after)
    run_once(env.led, env.cfg, datetime(2026, 12, 4, 3, 0, tzinfo=TZ), env.m.quote, env.m.candle_after)
    assert "BTC" in env.led.positions()  # gece boyunca açık kalır
    run_once(env.led, env.cfg, END + timedelta(minutes=2), env.m.quote, env.m.candle_after)
    assert env.led.positions() == {}
    assert "Gece seansı" in env.led.events("order")[-1].data["reason"]


def test_night_stop_loss_applies(env):
    at = START + timedelta(hours=1)
    place_order(env.led, env.cfg, "BTC", "buy", Decimal("2000"), "gece", at, quote_fn=env.m.quote)
    env.m.set("BTC", 2900000)
    run_once(env.led, env.cfg, datetime(2026, 12, 4, 2, 0, tzinfo=TZ), env.m.quote, env.m.candle_after)
    assert env.led.positions() == {}


def test_day_start_waits_for_night_positions(env):
    place_order(env.led, env.cfg, "BTC", "buy", Decimal("2000"), "gece", START + timedelta(hours=1), quote_fn=env.m.quote)
    run_once(env.led, env.cfg, datetime(2026, 12, 4, 9, 20, tzinfo=TZ), env.m.quote, env.m.candle_after)
    assert "BTC" in env.led.positions() and env.led.events("day_start") == []
    run_once(env.led, env.cfg, END + timedelta(minutes=2), env.m.quote, env.m.candle_after)
    assert env.led.positions() == {}
    run_once(env.led, env.cfg, datetime(2026, 12, 4, 10, 0, tzinfo=TZ), env.m.quote, env.m.candle_after)
    assert len(env.led.events("day_start")) == 1
