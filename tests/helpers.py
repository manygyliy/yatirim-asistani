"""Test yardımcıları. Ürün kodu bu dosyayı asla kullanmaz."""
from __future__ import annotations

from datetime import datetime, timedelta
from decimal import Decimal

from asistan.clock import TZ
from asistan.ledger import Ledger
from asistan.models import Candle, NoData, Quote

MON = datetime(2026, 11, 30, 11, 0, tzinfo=TZ)  # pazartesi


class FakeMarket:
    """Testte fiyatları biz belirleriz; her fiyatın bir zamanı vardır."""

    def __init__(self):
        self.prices: dict[str, Decimal] = {}
        self.lag: dict[str, timedelta] = {}
        self.missing: set[str] = set()
        self.candles: dict[str, list[Candle]] = {}

    def set(self, asset, price, lag_min=0):
        self.prices[asset] = Decimal(str(price))
        self.lag[asset] = timedelta(minutes=lag_min)

    def quote(self, asset_id, cfg, now):
        if asset_id in self.missing or asset_id not in self.prices:
            raise NoData(f"{asset_id} fiyatı alınamadı (test)")
        lag = self.lag.get(asset_id, timedelta(0))
        return Quote(asset_id, self.prices[asset_id], "test", now - lag, now, lag > timedelta(seconds=60))

    def add_candle(self, asset, start, o, h=None, lo=None, c=None):
        o = Decimal(str(o))
        self.candles.setdefault(asset, []).append(
            Candle(start, o, Decimal(str(h or o)), Decimal(str(lo or o)), Decimal(str(c or o)), "test")
        )

    def candle_after(self, asset_id, cfg, at):
        return next((c for c in sorted(self.candles.get(asset_id, []), key=lambda c: c.start) if c.start >= at), None)

    def candle_at(self, asset_id, cfg, at):
        return next(
            (c for c in self.candles.get(asset_id, []) if c.start <= at < c.start + timedelta(minutes=1)), None
        )


class Env:
    def __init__(self, tmp_path, cfg):
        self.cfg = cfg
        self.led = Ledger(tmp_path / "d.sqlite", start_cash=cfg.start_cash)
        self.m = FakeMarket()
