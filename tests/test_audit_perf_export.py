import json
from datetime import date, timedelta
from decimal import Decimal

import pytest

from asistan.audit import audit_day
from asistan.export import write_local_html, write_report_doc, write_state
from asistan.performance import benchmarks, curve, daily, hit_rate, record_day_end
from asistan.trading import place_order
from tests.helpers import MON, Env

DAY = date(2026, 11, 30)


@pytest.fixture
def env(tmp_path, cfg):
    e = Env(tmp_path, cfg)
    e.m.set("BTC", 3000000)
    e.m.set("ALTIN", 3000)
    e.led.append("day_start", {"day": DAY.isoformat(), "equity": "10000", "btc": "3000000", "altin": "3000"}, MON)
    return e


def trade(env, asset, amount, buy_at, sell_price, sell_at):
    place_order(env.led, env.cfg, asset, "buy", Decimal(amount), "al", buy_at, quote_fn=env.m.quote)
    env.m.set(asset, sell_price)
    place_order(env.led, env.cfg, asset, "sell", None, "sat", sell_at, quote_fn=env.m.quote)


def test_audit_ok_when_price_inside_candle(env):
    place_order(env.led, env.cfg, "BTC", "buy", Decimal("1000"), "al", MON, quote_fn=env.m.quote)
    env.m.add_candle("BTC", MON, o=2999000, h=3001000, lo=2998000, c=3000500)
    res = audit_day(env.led, env.cfg, DAY, candle_fn=env.m.candle_at)
    assert [r["durum"] for r in res["sonuclar"]] == ["ok"] and res["zincir_saglam"]
    assert env.led.events("audit")[-1].data["ozet"]["ok"] == 1


def test_audit_flags_price_outside_candle(env):
    place_order(env.led, env.cfg, "BTC", "buy", Decimal("1000"), "al", MON, quote_fn=env.m.quote)
    env.m.add_candle("BTC", MON, o=2900000, h=2950000, lo=2890000, c=2940000)
    assert audit_day(env.led, env.cfg, DAY, candle_fn=env.m.candle_at)["sonuclar"][0]["durum"] == "uyusmazlik"


def test_audit_unverifiable_when_no_candle(env):
    place_order(env.led, env.cfg, "BTC", "buy", Decimal("1000"), "al", MON, quote_fn=env.m.quote)
    assert audit_day(env.led, env.cfg, DAY, candle_fn=env.m.candle_at)["sonuclar"][0]["durum"] == "dogrulanamadi"


def test_hit_rate_counts_net_of_costs(env):
    # 1000 TL BTC: %0,1 + %0,1 komisyon ≈ 2 TL maliyet; %0,15 brüt kâr (1,5 TL) -> net zarar -> isabetsiz
    trade(env, "BTC", "1000", MON, 3004500, MON + timedelta(hours=1))
    assert hit_rate(env.led) == {"isabetli": 0, "toplam": 1, "oran": Decimal("0")}
    trade(env, "BTC", "1000", MON + timedelta(hours=2), 3100000, MON + timedelta(hours=3))
    assert hit_rate(env.led)["isabetli"] == 1


def test_daily_curve_and_benchmarks(env):
    trade(env, "BTC", "1000", MON, 3030000, MON + timedelta(hours=1))
    env.m.set("ALTIN", 3060)
    record_day_end(env.led, env.cfg, MON.replace(hour=18, minute=5), env.m.quote)
    d = daily(env.led, env.cfg, DAY)
    assert d["baslangic"] == "10000" and Decimal(d["bitis"]) == env.led.cash()
    assert d["islem_sayisi"] == 1 and d["isabet"]["isabetli"] == 1
    assert curve(env.led) == [{"gun": "2026-11-30", "ozvarlik": d["bitis"]}]
    k = benchmarks(env.led, env.cfg)
    assert k["nakit"] == "10000"
    assert Decimal(k["btc_tut"]) == Decimal("10100.00") and Decimal(k["altin_tut"]) == Decimal("10200.00")


def test_benchmark_is_null_when_price_missing(env):
    env.m.missing.add("ALTIN")
    record_day_end(env.led, env.cfg, MON.replace(hour=18, minute=5), env.m.quote)
    assert benchmarks(env.led, env.cfg)["altin_tut"] is None


def test_export_under_200kib_and_lists_assumptions(env, tmp_path):
    trade(env, "BTC", "1000", MON, 3030000, MON + timedelta(hours=1))
    reports = tmp_path / "raporlar"
    reports.mkdir()
    for i in range(40):
        (reports / f"2026-10-{i % 28 + 1:02d}.md").write_text("# Başlık\n\n" + "uzun rapor " * 2000)
    p = write_state(env.led, env.cfg, MON, path=tmp_path / "durum.json", reports_dir=reports,
                    memory_path=tmp_path / "yok.md", quote_fn=env.m.quote)
    assert p.stat().st_size < 200 * 1024
    st = json.loads(p.read_text())
    assert any("BIST komisyonu" in v for v in st["varsayimlar"])
    assert any("altın" in v.lower() for v in st["varsayimlar"])
    assert st["bugun_islemler"][0]["kaynak"] == "test" and "denetim" in st["bugun_islemler"][0]
    assert st["son_guncelleme"] == MON.isoformat()


def test_state_includes_no_data_warnings(env, tmp_path):
    env.led.append("no_data", {"asset": "THYAO", "message": "THYAO fiyatı bayat"}, MON)
    env.led.append("run", {"tur": "kacirildi", "note": "sabah geç başladı"}, MON)
    st = json.loads(write_state(env.led, env.cfg, MON, path=tmp_path / "d.json", reports_dir=tmp_path,
                                memory_path=tmp_path / "yok.md", quote_fn=env.m.quote).read_text())
    texts = " ".join(u["mesaj"] for u in st["uyarilar"])
    assert "THYAO fiyatı bayat" in texts and "sabah geç başladı" in texts


def test_todays_report_files_include_morning_analysis(tmp_path):
    from asistan.export import todays_report_files

    for name in ("2026-11-30.md", "2026-11-30-sabah.md", "2026-11-29.md", "hafta-2026-48.md"):
        (tmp_path / name).write_text("# x")
    assert [p.name for p in todays_report_files(DAY, tmp_path)] == ["2026-11-30-sabah.md", "2026-11-30.md"]
    doc = json.loads(write_report_doc("2026-11-30-sabah", tmp_path / "2026-11-30-sabah.md", out_dir=tmp_path).read_text())
    assert doc["tarih"] == "2026-11-30-sabah"


def test_report_doc_and_local_html_escape(tmp_path):
    md = tmp_path / "2026-11-30.md"
    md.write_text("# Rapor\n</script><b>x</b>")
    doc = json.loads(write_report_doc(DAY, md, out_dir=tmp_path).read_text())
    assert doc == {"tarih": "2026-11-30", "markdown": "# Rapor\n</script><b>x</b>"}
    tpl = tmp_path / "t.html"
    tpl.write_text("<script>const YEREL = /*YEREL_VERI*/null;</script>")
    out = write_local_html({"x": "</script>"}, path=tmp_path / "y.html", template=tpl)
    html = out.read_text()
    assert "</script>\"" not in html and "\\u003c/script>" in html
