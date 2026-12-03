import json

import pytest

import asistan.__main__ as cli
from asistan import prices
from asistan.requests import make_request, process_requests
from tests.helpers import MON, FakeMarket


@pytest.fixture
def repo(tmp_path, monkeypatch):
    monkeypatch.setattr(cli, "DATA", tmp_path / "veri")
    monkeypatch.setattr(cli, "LEDGER_PATH", tmp_path / "veri" / "d.sqlite")
    monkeypatch.setattr(cli.clock, "now", lambda: MON)
    m = FakeMarket()
    m.set("BTC", 3000000)
    monkeypatch.setattr(prices, "get_quote", m.quote)
    monkeypatch.setattr(prices, "candle_after", lambda a, c, at: None)
    monkeypatch.setattr(prices, "candle_at", lambda a, c, at: None)
    return tmp_path


def result(repo, rid):
    return json.loads((repo / "sonuclar" / f"{rid}.json").read_text())


def test_make_request_writes_unique_file(repo):
    p1 = make_request(repo, "status", {})
    p2 = make_request(repo, "status", {})
    assert p1 != p2 and p1.parent == repo / "istekler"
    d = json.loads(p1.read_text())
    assert d["tur"] == "status" and d["id"] == p1.stem


def test_buy_request_is_processed_and_moved(repo):
    p = make_request(repo, "buy", {"varlik": "BTC", "tutar": "2000", "gerekce": "deneme gerekçesi"})
    done = process_requests(repo)
    r = result(repo, p.stem)
    assert done == [p.stem] and r["kod"] == 0 and r["sonuc"]["durum"] == "filled"
    assert not p.exists() and (repo / "istekler" / "islenmis" / p.name).exists()


def test_plan_request_errors_are_returned(repo):
    p = make_request(repo, "plan", {"plan": {"tarih": "2026-11-30", "ozet": "x", "kurallar": [{"id": "k1", "varlik": "DOGE"}]}})
    process_requests(repo)
    r = result(repo, p.stem)
    assert r["kod"] == 1 and r["sonuc"]["hatalar"]


def test_requests_processed_in_order_and_once(repo):
    a = make_request(repo, "log-run", {"tur_adi": "sabah"})
    b = make_request(repo, "status", {})
    assert process_requests(repo) == [a.stem, b.stem]
    assert process_requests(repo) == []


def test_unknown_or_broken_request_gets_error_result(repo):
    p = make_request(repo, "uydurma", {})
    bad = repo / "istekler" / "bozuk.json"
    bad.write_text("{bozuk")
    process_requests(repo)
    assert result(repo, p.stem)["kod"] == 1
    assert result(repo, "bozuk")["kod"] == 1


def test_request_cannot_carry_a_price(repo):
    p = make_request(repo, "buy", {"varlik": "BTC", "tutar": "1000", "gerekce": "x", "fiyat": "1"})
    process_requests(repo)
    r = result(repo, p.stem)
    assert r["kod"] == 1 and "fiyat" in r["sonuc"]["hata"]
