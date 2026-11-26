import json
import subprocess
import sys
from decimal import Decimal

import pytest

import asistan.__main__ as cli
from asistan import prices
from tests.helpers import MON, FakeMarket

PY = sys.executable


@pytest.fixture
def run(tmp_path, monkeypatch, capsys):
    monkeypatch.setattr(cli, "DATA", tmp_path)
    monkeypatch.setattr(cli, "LEDGER_PATH", tmp_path / "d.sqlite")
    monkeypatch.setattr(cli.clock, "now", lambda: MON)
    m = FakeMarket()
    m.set("BTC", 3000000)
    monkeypatch.setattr(prices, "get_quote", m.quote)

    def _run(*argv):
        code = cli.main(list(argv))
        return code, json.loads(capsys.readouterr().out)

    _run.market = m
    return _run


def test_cli_buy_has_no_price_argument():
    r = subprocess.run([PY, "-m", "asistan", "buy", "--help"], capture_output=True, text=True)
    assert r.returncode == 0
    assert "price" not in r.stdout.lower() and "fiyat" not in r.stdout.lower()


def test_cli_buy_and_status(run):
    code, res = run("buy", "BTC", "2000", "--reason", "deneme gerekçesi")
    assert code == 0 and res["durum"] == "filled"
    code, st = run("status")
    assert "BTC" in st["pozisyonlar"] and Decimal(st["nakit"]) == Decimal("7998.00")


def test_cli_sell_without_reason_fails(run):
    code, _ = run("sell", "BTC", "--reason", " ")
    assert code == 1


def test_cli_plan_load_reports_errors(run, tmp_path):
    p = tmp_path / "plan.json"
    p.write_text(json.dumps({"tarih": "2026-11-30", "ozet": "x", "kurallar": [{"id": "k1", "varlik": "DOGE"}]}))
    code, res = run("plan-load", str(p))
    assert code == 1 and res["hatalar"]


def test_opus_budget_counts_down(run):
    assert run("log-run", "opus_extra")[0] == 0
    assert run("log-run", "opus_extra")[0] == 0
    code, res = run("log-run", "opus_extra")
    assert code == 1 and "hakkı" in res["hata"]
    assert run("status")[1]["opus_kalan"] == 0


def test_log_run_rejects_unknown_kind(run):
    assert run("log-run", "rastgele")[0] == 1


def test_close_day_closes_late_and_audits(run, monkeypatch):
    run("buy", "BTC", "2000", "--reason", "deneme")
    monkeypatch.setattr(cli.clock, "now", lambda: MON.replace(hour=18, minute=40))
    monkeypatch.setattr(prices, "candle_at", lambda a, c, at: None)
    code, res = run("close-day")
    assert code == 0 and res["acik_kalan"] == [] and len(res["kapanis_islemleri"]) == 1
    assert res["denetim"]["dogrulanamadi"] == 2 and res["zincir_saglam"]
    assert res["sonuc"]["islem_sayisi"] == 1


def test_hourly_precheck_flags_big_move(run):
    run("hourly-precheck")
    run.market.set("BTC", 3060000)  # %2
    code, res = run("hourly-precheck")
    assert code == 0 and res["onemli"] and any("BTC" in n for n in res["nedenler"])
