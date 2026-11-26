"""Fiyat servisi: varlığı doğru kaynağa yönlendirir, gram altını hesaplar, bayat veriyi reddeder.

Burada hiçbir fiyat tahmin edilmez: kaynak yoksa ya da veri eskiyse NoData fırlatılır.
"""
from __future__ import annotations

from datetime import datetime
from decimal import Decimal

from .config import AssetCfg, Config
from .models import Candle, NoData, Quote, SourceError
from .sources import binance, yahoo

OZ_GRAMS = Decimal("31.1035")
CENT = Decimal("0.01")


def _raw(source: str, symbol: str, now: datetime) -> tuple[Decimal, datetime]:
    if source == "binance":
        return binance.get_price(symbol, now)
    if source == "yahoo":
        return yahoo.get_price(symbol)
    raise SourceError(f"bilinmeyen kaynak: {source}")


def _fetch(a: AssetCfg, now: datetime) -> tuple[Decimal, datetime, str]:
    if a.kind == "gold":
        oz, t1 = yahoo.get_price("GC=F")
        usd, t2 = yahoo.get_price("USDTRY=X")
        return (oz * usd / OZ_GRAMS).quantize(CENT), min(t1, t2), "yahoo:GC=F+USDTRY=X"
    try:
        p, t = _raw(a.source, a.symbol, now)
        return p, t, a.source
    except SourceError:
        if not a.fallback:
            raise
        src, sym = a.fallback.split(":", 1)
        p, t = _raw(src, sym, now)
        return p, t, src


def get_quote(asset_id: str, cfg: Config, now: datetime) -> Quote:
    a = cfg.assets.get(asset_id)
    if a is None:
        raise NoData(f"Bilinmeyen varlık: {asset_id}")
    try:
        price, ts, source = _fetch(a, now)
    except SourceError as e:
        raise NoData(f"{asset_id} fiyatı alınamadı ({e})") from e
    age = (now - ts).total_seconds()
    limit = cfg.staleness_s["crypto" if a.kind == "crypto" else "other"]
    if age > limit:
        raise NoData(f"{asset_id} fiyatı bayat: {int(age // 60)} dakika önceki veri")
    if price <= 0:
        raise NoData(f"{asset_id} fiyatı geçersiz: {price}")
    return Quote(asset=asset_id, price=price, source=source, source_ts=ts, fetched_at=now, delayed=age > 60)


def _gold_candle(fn, at: datetime) -> Candle | None:
    oz, usd = fn("GC=F", at), fn("USDTRY=X", at)
    if oz is None or usd is None:
        return None
    f = lambda x, y: (x * y / OZ_GRAMS).quantize(CENT)  # noqa: E731
    return Candle(
        start=max(oz.start, usd.start),
        open=f(oz.open, usd.open),
        high=f(oz.high, usd.high),
        low=f(oz.low, usd.low),
        close=f(oz.close, usd.close),
        source="yahoo:GC=F+USDTRY=X",
    )


def _candle(asset_id: str, cfg: Config, at: datetime, which: str) -> Candle | None:
    a = cfg.assets.get(asset_id)
    if a is None:
        return None
    try:
        if a.kind == "gold":
            return _gold_candle(getattr(yahoo, which), at)
        mod = binance if a.source == "binance" else yahoo
        return getattr(mod, which)(a.symbol, at)
    except SourceError:
        return None


def candles(asset_id: str, cfg: Config, interval: str, limit: int) -> list[Candle]:
    """Gösterge hesabı için geçmiş mumlar. Altın için ons (USD) mumları kullanılır: şekil aynıdır."""
    a = cfg.assets.get(asset_id)
    if a is None:
        return []
    try:
        if a.kind == "gold":
            return yahoo.get_candles("GC=F", "60m" if interval == "1h" else interval, limit)
        if a.source == "binance":
            return binance.get_candles(a.symbol, interval, limit)
        return yahoo.get_candles(a.symbol, "60m" if interval == "1h" else interval, limit)
    except SourceError:
        return []


def candle_after(asset_id: str, cfg: Config, at: datetime) -> Candle | None:
    return _candle(asset_id, cfg, at, "get_candle_after")


def candle_at(asset_id: str, cfg: Config, at: datetime) -> Candle | None:
    return _candle(asset_id, cfg, at, "get_candle")
