"""Son incelemede bulunan hataları sabitleyen testler."""
import json
from datetime import date, datetime, timedelta
from decimal import Decimal

import pytest

import asistan.__main__ as cli
from asistan import prices
from asistan.clock import TZ
from asistan.models import PlanError
from asistan.plan import validate_plan
from asistan.sources import yahoo
from asistan.trading import fill_pending, place_order
from asistan.watchman import run_once
from tests.helpers import MON, Env, FakeMarket

TUE = MON + timedelta(days=1)


@pytest.fixture
def env(tmp_path, cfg):
    e = Env(tmp_path, cfg)
    e.m.set("BTC", 3000000)
    e.m.set("ALTIN", 3000)
    e.m.set("THYAO", 310)
    return e


def run(env, at):
    return run_once(env.led, env.cfg, at, env.m.quote, env.m.candle_after)


# 1 (kritik): bekleyen satış, ertesi seansın mumunu bulabilmeli
def test_yahoo_candle_after_searches_days_ahead(monkeypatch):
    seen = []
    monkeypatch.setattr(yahoo, "_chart", lambda s, q: seen.append(q) or {"timestamp": [], "indicators": {"quote": [{}]}})
    at = MON.replace(hour=18, minute=5)
    yahoo.get_candle_after("THYAO.IS", at)
    p2 = int(seen[0].split("period2=")[1].split("&")[0])
    assert p2 >= int((at + timedelta(days=3)).timestamp())


def test_late_pending_sell_fills_next_session_marked_late(env):
    place_order(env.led, env.cfg, "THYAO", "buy", Decimal("1000"), "al", MON, quote_fn=env.m.quote)
    env.m.set("THYAO", 310, lag_min=15)
    late = MON.replace(hour=18, minute=5)
    r = place_order(env.led, env.cfg, "THYAO", "sell", None, "Geç kapanış", late, late=True, quote_fn=env.m.quote)
    assert r.status == "pending"
    env.m.add_candle("THYAO", TUE.replace(hour=10, minute=0), 305)
    res = fill_pending(env.led, env.cfg, TUE.replace(hour=10, minute=20), env.m.candle_after)
    assert [x.status for x in res] == ["filled"]
    f = env.led.events("fill")[-1].data
    assert f["late"] is True and f["raw_price"] == "305" and env.led.positions() == {}


def test_stuck_pending_sell_writes_warning_once(env):
    place_order(env.led, env.cfg, "THYAO", "buy", Decimal("1000"), "al", MON, quote_fn=env.m.quote)
    env.m.set("THYAO", 310, lag_min=15)
    place_order(env.led, env.cfg, "THYAO", "sell", None, "kapanış", MON.replace(hour=17, minute=50), quote_fn=env.m.quote)
    fill_pending(env.led, env.cfg, MON.replace(hour=19, minute=0), env.m.candle_after)
    fill_pending(env.led, env.cfg, MON.replace(hour=19, minute=5), env.m.candle_after)
    w = [e for e in env.led.events("warning") if "bekleyen satış" in e.data["message"]]
    assert len(w) == 1


# 2: bekleyen alım, emrin seansı kapandıktan sonraki bir mumla dolmamalı
def test_pending_buy_not_filled_from_candle_after_close(env):
    env.m.set("THYAO", 310, lag_min=15)
    assert place_order(env.led, env.cfg, "THYAO", "buy", Decimal("1000"), "al", MON.replace(hour=17, minute=29),
                       quote_fn=env.m.quote).status == "pending"
    env.m.add_candle("THYAO", MON.replace(hour=17, minute=58), 311)
    res = fill_pending(env.led, env.cfg, MON.replace(hour=18, minute=15), env.m.candle_after)
    assert [x.status for x in res] == ["cancelled"] and env.led.positions() == {}


def test_yesterdays_pending_buy_cancelled_next_morning(env):
    env.m.set("THYAO", 310, lag_min=15)
    place_order(env.led, env.cfg, "THYAO", "buy", Decimal("1000"), "al", MON.replace(hour=17, minute=29), quote_fn=env.m.quote)
    env.m.add_candle("THYAO", TUE.replace(hour=10, minute=0), 300)
    res = fill_pending(env.led, env.cfg, TUE.replace(hour=10, minute=30), env.m.candle_after)
    assert [x.status for x in res] == ["cancelled"] and env.led.positions() == {}


# 3: dünden kalan pozisyon kapanmadan gün başı yazılmamalı
def test_day_start_waits_for_previous_day_positions(env):
    place_order(env.led, env.cfg, "THYAO", "buy", Decimal("1000"), "al", MON, quote_fn=env.m.quote)
    env.m.missing.add("THYAO")  # sabah 09:55: BIST verisi yok
    run(env, TUE.replace(hour=9, minute=55))
    assert env.led.day_start(TUE.date()) is None
    env.m.missing.clear()
    run(env, TUE.replace(hour=10, minute=20))
    ds = env.led.day_start(TUE.date())
    assert ds is not None and Decimal(ds.data["equity"]) == env.led.cash() and env.led.positions() == {}


def test_day_start_written_anyway_after_noon_marked_incomplete(env):
    place_order(env.led, env.cfg, "THYAO", "buy", Decimal("1000"), "al", MON, quote_fn=env.m.quote)
    env.m.missing.add("THYAO")
    run(env, TUE.replace(hour=12, minute=5))
    ds = env.led.day_start(TUE.date())
    assert ds is not None and ds.data["eksik"] is True


# 7: hafta sonu, cumadan kalan kripto pozisyonu kapatılmalı (BIST değil)
def test_weekend_late_close_for_crypto(env):
    fri = MON - timedelta(days=3)
    place_order(env.led, env.cfg, "BTC", "buy", Decimal("1000"), "al", fri, quote_fn=env.m.quote)
    run(env, datetime(2026, 11, 28, 10, 0, tzinfo=TZ))
    assert env.led.positions() == {} and env.led.events("fill")[-1].data["late"] is True
    assert env.led.events("day_start") == []


# 6: girdi doğrulama
def test_take_profit_must_be_positive(env):
    r = place_order(env.led, env.cfg, "BTC", "buy", Decimal("1000"), "al", MON, take_pct=Decimal("0"), quote_fn=env.m.quote)
    assert r.status == "rejected" and "kâr-al" in r.message.lower()


def test_nan_amount_and_stop_rejected(env):
    assert place_order(env.led, env.cfg, "BTC", "buy", Decimal("NaN"), "al", MON, quote_fn=env.m.quote).status == "rejected"
    assert place_order(env.led, env.cfg, "BTC", "buy", Decimal("100"), "al", MON, stop_pct=Decimal("NaN"),
                       quote_fn=env.m.quote).status == "rejected"


def test_plan_nan_and_non_dict_rule_itemized(cfg):
    good = {"id": "k1", "varlik": "BTC", "yon": "al", "tetik": "hemen", "tutar_tl": "NaN", "gecerlilik": "16:00", "gerekce": "x"}
    with pytest.raises(PlanError) as e:
        validate_plan({"tarih": "2026-11-30", "ozet": "x", "kurallar": [good, "bozuk"]}, cfg, MON)
    assert len(e.value.errors) == 2


# CLI
@pytest.fixture
def clirun(tmp_path, monkeypatch, capsys):
    monkeypatch.setattr(cli, "DATA", tmp_path)
    monkeypatch.setattr(cli, "LEDGER_PATH", tmp_path / "d.sqlite")
    m = FakeMarket()
    m.set("BTC", 3000000)
    monkeypatch.setattr(prices, "get_quote", m.quote)
    monkeypatch.setattr(prices, "candle_at", lambda a, c, at: None)
    monkeypatch.setattr(prices, "candle_after", lambda a, c, at: None)

    def _run(now, *argv):
        monkeypatch.setattr(cli.clock, "now", lambda: now)
        code = cli.main(list(argv))
        return code, json.loads(capsys.readouterr().out)

    return _run


def test_cli_bad_number_gives_turkish_error(clirun):
    code, res = clirun(MON, "buy", "BTC", "abc", "--reason", "x")
    assert code == 1 and "sayı" in res["hata"]


# 4: gece geç çalışan close-day önceki işlem gününü kapatmalı
def test_close_day_next_morning_targets_previous_trading_day(clirun):
    clirun(MON, "buy", "BTC", "1000", "--reason", "x")
    code, res = clirun(TUE.replace(hour=8, minute=0), "close-day")
    assert code == 0 and res["gun"] == "2026-11-30"
    code, res = clirun(TUE.replace(hour=18, minute=6), "close-day")
    assert res["gun"] == "2026-12-01"


def test_close_day_monday_morning_targets_friday(clirun):
    code, res = clirun(MON.replace(hour=7), "close-day")
    assert res["gun"] == "2026-11-27"


def test_close_day_before_close_on_trading_day_refuses(clirun):
    code, res = clirun(MON.replace(hour=14), "close-day")
    assert code == 1 and "kapanış" in res["hata"].lower()


# 5: bekçi hatası deftere yazılmalı
def test_watch_crash_is_logged(clirun, monkeypatch):
    import asistan.watchman as w

    def boom(*a, **k):
        raise IndexError("bozuk yanıt")

    monkeypatch.setattr(w, "run_once", boom)
    code, res = clirun(MON, "watch")
    assert code == 1
    from asistan.ledger import Ledger

    led = Ledger(cli.LEDGER_PATH)
    assert any("Bekçi hatası" in e.data["message"] for e in led.events("warning"))
