import json
from datetime import datetime, timedelta
from decimal import Decimal
from pathlib import Path

import pytest

from asistan.clock import TZ
from asistan.models import SourceError
from asistan.sources import binance, http, yahoo

FIX = Path(__file__).parent / "fixtures"
NOW = datetime(2026, 11, 27, 11, 0, tzinfo=TZ)


def load(name):
    return json.loads((FIX / name).read_text())


@pytest.fixture
def serve(monkeypatch):
    seen = []

    def _serve(payload):
        def fake(url, timeout=10):
            seen.append(url)
            return payload

        monkeypatch.setattr(http, "get_json", fake)
        return seen

    return _serve


def test_binance_price_parses_decimal(serve):
    serve(load("binance_ticker_btctry.json"))
    price, ts = binance.get_price("BTCTRY", NOW)
    assert isinstance(price, Decimal) and price == Decimal(load("binance_ticker_btctry.json")["price"])
    assert ts == NOW


def test_binance_candle_after_requests_start_time(serve):
    rows = load("binance_klines_btctry.json")
    seen = serve(rows)
    at = datetime.fromtimestamp(rows[0][0] / 1000, TZ)
    c = binance.get_candle_after("BTCTRY", at)
    assert "startTime=%d" % (rows[0][0]) in seen[0]
    assert c.start == at and c.open == Decimal(rows[0][1]) and c.high == Decimal(rows[0][2])


def test_binance_candle_at_returns_none_when_minute_missing(serve):
    rows = load("binance_klines_btctry.json")
    serve(rows)
    at = datetime.fromtimestamp(rows[0][0] / 1000, TZ) - timedelta(minutes=10)
    assert binance.get_candle("BTCTRY", at) is None


def test_yahoo_price_uses_regular_market_time(serve):
    d = load("yahoo_chart_thyao.json")
    serve(d)
    price, ts = yahoo.get_price("THYAO.IS")
    meta = d["chart"]["result"][0]["meta"]
    assert price == Decimal(str(meta["regularMarketPrice"]))
    assert ts == datetime.fromtimestamp(meta["regularMarketTime"], TZ)


def test_yahoo_skips_null_candles(serve):
    serve(load("yahoo_chart_thyao.json"))
    candles = yahoo.get_candles("THYAO.IS", "1m", 50)
    assert len(candles) == 5  # 6 satırdan biri null
    assert all(c.close is not None for c in candles)


def test_yahoo_candle_after_picks_first_at_or_after(serve):
    d = load("yahoo_chart_thyao.json")
    serve(d)
    ts = d["chart"]["result"][0]["timestamp"]
    at = datetime.fromtimestamp(ts[2], TZ)  # null olan satır
    c = yahoo.get_candle_after("THYAO.IS", at)
    assert c.start == datetime.fromtimestamp(ts[3], TZ)


def test_http_error_raises_source_error(monkeypatch):
    def boom(*a, **k):
        raise OSError("ağ yok")

    monkeypatch.setattr(http.urllib.request, "urlopen", boom)
    with pytest.raises(SourceError):
        http.get_json("https://example.invalid/x")


def test_yahoo_error_payload_raises_source_error(serve):
    serve({"chart": {"result": None, "error": {"code": "Not Found"}}})
    with pytest.raises(SourceError):
        yahoo.get_price("YOKBOYLE.IS")


@pytest.mark.live
def test_live_binance_btctry():
    assert binance.get_price("BTCTRY", datetime.now(TZ))[0] > 0


@pytest.mark.live
def test_live_yahoo_thyao():
    price, ts = yahoo.get_price("THYAO.IS")
    assert price > 0 and ts.tzinfo is not None
