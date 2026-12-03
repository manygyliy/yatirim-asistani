"""Borsa takvimi ve kapanış saatleri."""
from __future__ import annotations

from datetime import date, datetime, time
from zoneinfo import ZoneInfo

from .config import AssetCfg, Config

TZ = ZoneInfo("Europe/Istanbul")


def now() -> datetime:
    return datetime.now(TZ)


def is_weekday(d: date) -> bool:
    return d.weekday() < 5


def is_trading_day(d: date, cfg: Config) -> bool:
    """Hafta içi ve BIST tatili değil."""
    return is_weekday(d) and d not in cfg.holidays


def close_time(asset: AssetCfg, d: date, cfg: Config) -> time:
    if asset.kind == "bist":
        return cfg.times.half_bist_close if d in cfg.half_days else cfg.times.bist_close
    return cfg.times.close


def last_order_time(asset: AssetCfg, d: date, cfg: Config) -> time:
    if asset.kind == "bist":
        return cfg.times.half_bist_last_order if d in cfg.half_days else cfg.times.bist_last_order
    return cfg.times.close


def asset_tradable(asset: AssetCfg, at: datetime, cfg: Config) -> bool:
    """Bu varlıkta şu an sanal işlem yapılabilir mi?"""
    at = at.astimezone(TZ)
    sp = cfg.special
    if sp is not None and asset.id in sp.assets and sp.active(at):
        return True
    d = at.date()
    if not is_weekday(d):
        return False
    if asset.kind == "bist" and d in cfg.holidays:
        return False
    return cfg.times.open <= at.time() < close_time(asset, d, cfg)
