from datetime import date, time
from decimal import Decimal

import pytest

from asistan.models import PlanError, Quote
from asistan.plan import active_plan, load_plan, rule_fired, triggered, validate_plan
from tests.helpers import MON, Env

TODAY = "2026-11-30"


def rule(**kw):
    r = {"id": "k1", "varlik": "BTC", "yon": "al", "tetik": "alti", "seviye": "3050000", "tutar_tl": "3000",
         "zarar_kes_yuzde": "2.5", "kar_al_yuzde": "2", "gecerlilik": "16:00", "gerekce": "Destek seviyesi"}
    r.update(kw)
    return r


def plan(*rules, tarih=TODAY):
    return {"tarih": tarih, "ozet": "Test planı", "kurallar": list(rules)}


def q(price):
    return Quote("BTC", Decimal(str(price)), "test", MON, MON, False)


def test_valid_plan_is_parsed(cfg):
    p = validate_plan(plan(rule()), cfg, MON)
    r = p.rules[0]
    assert p.day == date(2026, 11, 30)
    assert (r.side, r.trigger, r.level, r.amount_tl) == ("buy", "below", Decimal("3050000"), Decimal("3000"))
    assert r.stop_pct == Decimal("2.5") and r.take_pct == Decimal("2") and r.valid_until == time(16, 0)


def test_plan_errors_are_collected_in_turkish(cfg):
    with pytest.raises(PlanError) as e:
        validate_plan(plan(rule(varlik="DOGE", tetik="hemen", tutar_tl="6000", zarar_kes_yuzde="10", gerekce="")), cfg, MON)
    assert len(e.value.errors) == 4, e.value.errors
    joined = " ".join(e.value.errors)
    assert "DOGE" in joined and "%40" in joined and "%3" in joined and "gerekçe" in joined.lower()


def test_level_required_for_below_and_validity_before_close(cfg):
    with pytest.raises(PlanError) as e:
        validate_plan(plan(rule(seviye=None), rule(id="k2", varlik="THYAO", gecerlilik="17:55")), cfg, MON)
    assert len(e.value.errors) == 2


def test_wrong_date_and_duplicate_ids_rejected(cfg):
    with pytest.raises(PlanError) as e:
        validate_plan(plan(rule(), rule(), tarih="2026-11-29"), cfg, MON)
    assert len(e.value.errors) == 2


def test_default_stop_is_3_when_missing(cfg):
    r = rule()
    del r["zarar_kes_yuzde"]
    assert validate_plan(plan(r), cfg, MON).rules[0].stop_pct == Decimal("3")


def test_invalid_plan_keeps_previous_plan(tmp_path, cfg):
    env = Env(tmp_path, cfg)
    load_plan(env.led, cfg, plan(rule()), MON)
    with pytest.raises(PlanError):
        load_plan(env.led, cfg, plan(rule(varlik="DOGE")), MON)
    p = active_plan(env.led, date(2026, 11, 30))
    assert p.rules[0].asset == "BTC"
    assert env.led.events("reject")[-1].data["kind"] == "plan"


def test_newer_plan_replaces_older(tmp_path, cfg):
    env = Env(tmp_path, cfg)
    load_plan(env.led, cfg, plan(rule()), MON)
    load_plan(env.led, cfg, plan(rule(id="k2", varlik="ETH", tutar_tl="1000")), MON)
    assert [r.id for r in active_plan(env.led, date(2026, 11, 30)).rules] == ["k2"]
    assert len(env.led.events("plan")) == 2  # eski plan silinmez


def test_rule_fired_counts_orders_and_rejects(tmp_path, cfg):
    env = Env(tmp_path, cfg)
    assert not rule_fired(env.led, date(2026, 11, 30), "k1")
    env.led.append("reject", {"rule_id": "k1", "asset": "BTC"}, MON)
    assert rule_fired(env.led, date(2026, 11, 30), "k1")


def test_triggers():
    from asistan.models import Rule

    r = Rule("k1", "BTC", "buy", "below", Decimal("100"), Decimal("1"), Decimal("3"), None, time(16), "x")
    assert triggered(r, q(99)) and triggered(r, q(100)) and not triggered(r, q(101))
    r2 = Rule("k2", "BTC", "buy", "above", Decimal("100"), Decimal("1"), Decimal("3"), None, time(16), "x")
    assert triggered(r2, q(101)) and not triggered(r2, q(99))
    r3 = Rule("k3", "BTC", "buy", "now", None, Decimal("1"), Decimal("3"), None, time(16), "x")
    assert triggered(r3, q(1))
