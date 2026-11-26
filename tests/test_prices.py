from datetime import datetime, timedelta
from decimal import Decimal

import pytest

from asistan import prices
from asistan.clock import TZ
from asistan.models import NoData, SourceError

NOW = datetime(2026, 11, 30, 11, 0, tzinfo=TZ)


class Stub:
    def __init__(self):
        self.yahoo = {"GC=F": Decimal("3600"), "USDTRY=X": Decimal("50"), "THYAO.IS": Decimal("310")}
        self.yahoo_ts = NOW - timedelta(minutes=15)
        self.yahoo_fails = set()
        self.binance = {"BTCTRY": Decimal("3000000"), "USDTTRY": Decimal("50.1")}
        self.binance_fails = False

    def y_price(self, symbol):
        if symbol in self.yahoo_fails:
            raise SourceError("yahoo kapalı")
        return self.yahoo[symbol], self.yahoo_ts

    def b_price(self, symbol, now):
        if self.binance_fails:
            raise SourceError("binance kapalı")
        return self.binance[symbol], now


@pytest.fixture
def stub(monkeypatch):
    s = Stub()
    monkeypatch.setattr(prices.yahoo, "get_price", s.y_price)
    monkeypatch.setattr(prices.binance, "get_price", s.b_price)
    return s


def test_crypto_quote_is_realtime(cfg, stub):
    q = prices.get_quote("BTC", cfg, NOW)
    assert q.price == Decimal("3000000") and q.source == "binance" and q.source_ts == NOW
    assert q.delayed is False


def test_gram_gold_is_derived_from_ounce_and_usdtry(cfg, stub):
    q = prices.get_quote("ALTIN", cfg, NOW)
    assert q.price == (Decimal("3600") * Decimal("50") / Decimal("31.1035")).quantize(Decimal("0.01"))
    assert q.source == "yahoo:GC=F+USDTRY=X"
    assert q.delayed is True


def test_gram_gold_uses_older_of_two_timestamps(cfg, stub, monkeypatch):
    def y(symbol):
        ts = NOW - timedelta(minutes=19) if symbol == "GC=F" else NOW - timedelta(minutes=1)
        return stub.yahoo[symbol], ts

    monkeypatch.setattr(prices.yahoo, "get_price", y)
    assert prices.get_quote("ALTIN", cfg, NOW).source_ts == NOW - timedelta(minutes=19)


def test_stale_yahoo_price_raises_no_data(cfg, stub):
    stub.yahoo_ts = NOW - timedelta(hours=16)  # dünkü kapanış
    with pytest.raises(NoData) as e:
        prices.get_quote("THYAO", cfg, NOW)
    assert "bayat" in e.value.reason


def test_stale_crypto_threshold_is_120s(cfg, stub, monkeypatch):
    monkeypatch.setattr(prices.binance, "get_price", lambda s, now: (Decimal("1"), now - timedelta(seconds=121)))
    with pytest.raises(NoData):
        prices.get_quote("BTC", cfg, NOW)


def test_usd_falls_back_to_binance_usdttry(cfg, stub):
    stub.yahoo_fails = {"USDTRY=X"}
    q = prices.get_quote("USD", cfg, NOW)
    assert q.source == "binance" and q.price == Decimal("50.1")


def test_source_error_without_fallback_raises_no_data(cfg, stub):
    stub.binance_fails = True
    with pytest.raises(NoData):
        prices.get_quote("BTC", cfg, NOW)


def test_unknown_asset_raises_no_data(cfg, stub):
    with pytest.raises(NoData):
        prices.get_quote("DOGE", cfg, NOW)
