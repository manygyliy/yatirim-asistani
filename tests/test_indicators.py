from datetime import timedelta
from decimal import Decimal

from asistan.indicators import ema, macd, rsi, sma, snapshot
from asistan.models import Candle
from tests.helpers import MON, Env

# StockCharts ChartSchool "Relative Strength Index (RSI)" çözümlü örneğindeki kapanış serisi:
# https://chartschool.stockcharts.com/table-of-contents/technical-indicators-and-overlays/technical-indicators/relative-strength-index-rsi
# İlk 14 değişimin ortalama kazancı 3.34/14, ortalama kaybı 1.40/14 -> RS = 2.3857..., RSI = 70.46.
# (Sitedeki tablo ortalamaları 0.24 / 0.10'a yuvarladığı için 70.53 gösterir; burada tam hesap kullanılır.)
RSI_SERIES = [Decimal(x) for x in
              "44.34 44.09 44.15 43.61 44.33 44.83 45.10 45.42 45.84 46.08 45.89 46.03 45.61 46.28 46.28".split()]
RSI_EXPECTED = Decimal("70.46")


def test_rsi_known_series():
    assert rsi(RSI_SERIES, 14).quantize(Decimal("0.01")) == RSI_EXPECTED


def test_rsi_all_gains_is_100():
    assert rsi([Decimal(i) for i in range(20)], 14) == Decimal("100")


def test_indicators_none_when_insufficient():
    assert sma([Decimal(1)] * 5, 20) is None
    assert ema([Decimal(1)] * 5, 20) is None
    assert rsi([Decimal(1)] * 10, 14) is None
    assert macd([Decimal(1)] * 30) is None


def test_sma_and_ema_of_constant_series():
    vals = [Decimal(5)] * 40
    assert sma(vals, 20) == Decimal(5) and ema(vals, 9) == Decimal(5)
    m, s, h = macd(vals)
    assert m == 0 and s == 0 and h == 0


def _candles(n, start_price=100):
    return [Candle(MON - timedelta(minutes=15 * (n - i)), Decimal(start_price + i), Decimal(start_price + i + 1),
                   Decimal(start_price + i - 1), Decimal(start_price + i), "test") for i in range(n)]


def test_snapshot_marks_missing_data(tmp_path, cfg):
    env = Env(tmp_path, cfg)
    env.m.set("BTC", 3000000)
    snap = snapshot(env.led, cfg, MON, quote_fn=env.m.quote, candles_fn=lambda a, c, i, n: _candles(60),
                    assets=["BTC", "THYAO"])
    thyao = snap["varliklar"]["THYAO"]
    assert thyao["veri_yok"] and "fiyat" not in thyao
    # anlık fiyat yokken (ör. sabah 09:30) geçmiş mumlardan göstergeler yine hesaplanır
    assert thyao["gostergeler"]["1h"]["rsi14"] is not None and thyao["gostergeler"]["1h"]["son_mum_zamani"]
    btc = snap["varliklar"]["BTC"]
    assert btc["fiyat"] == "3000000" and btc["kaynak"] == "test"
    assert btc["gostergeler"]["15m"]["rsi14"] is not None
    assert snap["nakit"] == "10000" and snap["opus_kalan"] == 2
