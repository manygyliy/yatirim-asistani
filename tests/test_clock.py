from datetime import date, datetime, time

from asistan.clock import TZ, asset_tradable, close_time, is_trading_day, last_order_time


def test_weekend_and_holiday_not_trading_day(cfg):
    assert not is_trading_day(date(2026, 11, 28), cfg)  # cumartesi
    assert not is_trading_day(date(2027, 1, 1), cfg)  # yılbaşı, cuma
    assert is_trading_day(date(2026, 11, 30), cfg)  # pazartesi


def test_bist_closes_1750_others_1800(cfg):
    d = date(2026, 11, 30)
    assert close_time(cfg.assets["THYAO"], d, cfg) == time(17, 50)
    assert close_time(cfg.assets["BTC"], d, cfg) == time(18, 0)


def test_half_day_bist_closes_early(cfg):
    d = date(2027, 10, 28)  # yarım gün
    assert close_time(cfg.assets["THYAO"], d, cfg) == time(12, 50)
    assert last_order_time(cfg.assets["THYAO"], d, cfg) == time(12, 30)
    assert close_time(cfg.assets["BTC"], d, cfg) == time(18, 0)


def test_bist_not_tradable_on_holiday_but_crypto_is(cfg):
    # 19 Mayıs 2027 çarşamba: BIST tatil, ama hafta içi
    now = datetime(2027, 5, 19, 11, 0, tzinfo=TZ)
    assert not asset_tradable(cfg.assets["THYAO"], now, cfg)
    assert asset_tradable(cfg.assets["BTC"], now, cfg)


def test_nothing_tradable_before_open_or_after_close(cfg):
    assert not asset_tradable(cfg.assets["BTC"], datetime(2026, 11, 30, 9, 59, tzinfo=TZ), cfg)
    assert not asset_tradable(cfg.assets["THYAO"], datetime(2026, 11, 30, 17, 50, tzinfo=TZ), cfg)
    assert asset_tradable(cfg.assets["BTC"], datetime(2026, 11, 30, 17, 55, tzinfo=TZ), cfg)
    assert not asset_tradable(cfg.assets["BTC"], datetime(2026, 11, 28, 11, 0, tzinfo=TZ), cfg)
