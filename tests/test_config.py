from decimal import Decimal

from asistan.config import load_config


def test_config_loads_risk_and_costs():
    cfg = load_config()
    assert cfg.start_cash == Decimal("10000")
    assert cfg.risk.max_asset_pct == Decimal("40")
    assert cfg.risk.max_stop_pct == Decimal("3")
    assert cfg.risk.daily_loss_halt_pct == Decimal("5")
    assert cfg.risk.max_opus_extra == 2
    assert cfg.assets["BTC"].fee_rate == Decimal("0.001")
    assert cfg.assets["ALTIN"].spread_rate == Decimal("0.01") and cfg.assets["ALTIN"].assumption
    assert cfg.assets["USD"].spread_rate == Decimal("0.005") and cfg.assets["USD"].assumption
    assert cfg.assets["THYAO"].fee_rate == Decimal("0.002") and cfg.assets["THYAO"].assumption


def test_config_has_all_bist30_and_core_assets():
    cfg = load_config()
    kinds = [a.kind for a in cfg.assets.values()]
    assert kinds.count("bist") == 30
    assert {"BTC", "ETH", "ALTIN", "USD"} <= set(cfg.assets)
    assert cfg.assets["THYAO"].symbol == "THYAO.IS"
    assert cfg.staleness_s == {"crypto": 120, "other": 1200}
