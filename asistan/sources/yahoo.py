"""Yahoo Finance grafik verisi (gayriresmî, ücretsiz)."""
from __future__ import annotations

import urllib.parse
from datetime import datetime, timedelta
from decimal import Decimal

from ..clock import TZ
from ..models import Candle, SourceError
from . import http

BASE = "https://query1.finance.yahoo.com/v8/finance/chart/"
_RANGE = {"1m": "1d", "5m": "5d", "15m": "5d", "30m": "1mo", "1h": "1mo", "60m": "1mo", "1d": "6mo"}


def _chart(symbol: str, query: str) -> dict:
    d = http.get_json(BASE + urllib.parse.quote(symbol) + "?" + query)
    try:
        res = d["chart"]["result"]
        if not res:
            raise SourceError(f"Yahoo sonuç yok: {symbol}: {d['chart'].get('error')}")
        return res[0]
    except (KeyError, TypeError) as e:
        raise SourceError(f"Yahoo beklenmeyen yanıt: {symbol}") from e


def _candles(r: dict) -> list[Candle]:
    ts = r.get("timestamp") or []
    q = (r.get("indicators", {}).get("quote") or [{}])[0]
    out = []
    for i, t in enumerate(ts):
        vals = [q.get(k, [None] * len(ts))[i] for k in ("open", "high", "low", "close")]
        if any(v is None for v in vals):
            continue
        o, h, lo, c = (Decimal(str(v)) for v in vals)
        out.append(Candle(start=datetime.fromtimestamp(t, TZ), open=o, high=h, low=lo, close=c, source="yahoo"))
    return out


def get_price(symbol: str) -> tuple[Decimal, datetime]:
    """Son fiyat ve kaynaktaki zamanı (regularMarketTime)."""
    meta = _chart(symbol, "interval=1m&range=1d").get("meta", {})
    p, t = meta.get("regularMarketPrice"), meta.get("regularMarketTime")
    if p is None or t is None:
        raise SourceError(f"Yahoo fiyat yok: {symbol}")
    return Decimal(str(p)), datetime.fromtimestamp(t, TZ)


def get_candles(symbol: str, interval: str, limit: int) -> list[Candle]:
    rng = _RANGE.get(interval, "5d")
    return _candles(_chart(symbol, f"interval={interval}&range={rng}"))[-limit:]


def _window(symbol: str, at: datetime, ahead: timedelta) -> list[Candle]:
    p1 = int((at - timedelta(minutes=2)).timestamp())
    p2 = int((at + ahead).timestamp())
    return _candles(_chart(symbol, f"interval=1m&period1={p1}&period2={p2}"))


def get_candle_after(symbol: str, at: datetime) -> Candle | None:
    """start >= at olan ilk 1 dakikalık mum. Seans kapalıysa sonraki seansa kadar bakar (hafta sonu dahil)."""
    return next((c for c in _window(symbol, at, timedelta(days=4)) if c.start >= at), None)


def get_candle(symbol: str, at: datetime) -> Candle | None:
    """at anını içeren 1 dakikalık mum."""
    return next((c for c in _window(symbol, at, timedelta(hours=1)) if c.start <= at < c.start + timedelta(minutes=1)), None)
