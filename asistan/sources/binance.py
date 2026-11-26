"""Binance herkese açık piyasa verisi (hesap/anahtar gerekmez)."""
from __future__ import annotations

from datetime import datetime, timedelta
from decimal import Decimal

from ..clock import TZ
from ..models import Candle, SourceError
from . import http

BASE = "https://data-api.binance.vision/api/v3"


def _ms(dt: datetime) -> int:
    return int(dt.timestamp() * 1000)


def _floor_minute(dt: datetime) -> datetime:
    return dt.replace(second=0, microsecond=0)


def _candles(rows) -> list[Candle]:
    if not isinstance(rows, list):
        raise SourceError(f"Binance beklenmeyen yanıt: {rows!r:.200}")
    return [
        Candle(
            start=datetime.fromtimestamp(r[0] / 1000, TZ),
            open=Decimal(r[1]),
            high=Decimal(r[2]),
            low=Decimal(r[3]),
            close=Decimal(r[4]),
            source="binance",
        )
        for r in rows
    ]


def get_price(symbol: str, now: datetime) -> tuple[Decimal, datetime]:
    """Anlık fiyat. Ticker gerçek zamanlıdır, zaman = sorgu anı."""
    d = http.get_json(f"{BASE}/ticker/price?symbol={symbol}")
    try:
        return Decimal(d["price"]), now
    except (KeyError, TypeError) as e:
        raise SourceError(f"Binance fiyat yok: {d!r:.200}") from e


def get_candles(symbol: str, interval: str, limit: int) -> list[Candle]:
    return _candles(http.get_json(f"{BASE}/klines?symbol={symbol}&interval={interval}&limit={limit}"))


def get_candle_after(symbol: str, at: datetime) -> Candle | None:
    """start >= at olan ilk 1 dakikalık mum."""
    start = _floor_minute(at)
    if start < at:
        start += timedelta(minutes=1)
    rows = _candles(http.get_json(f"{BASE}/klines?symbol={symbol}&interval=1m&startTime={_ms(start)}&limit=3"))
    return next((c for c in rows if c.start >= at), None)


def get_candle(symbol: str, at: datetime) -> Candle | None:
    """at anını içeren 1 dakikalık mum."""
    start = _floor_minute(at)
    rows = _candles(http.get_json(f"{BASE}/klines?symbol={symbol}&interval=1m&startTime={_ms(start)}&limit=1"))
    return next((c for c in rows if c.start == start), None)
