# Yatırım Asistanı — Uygulama Planı

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Gerçek piyasa verisiyle sanal 10.000 TL üzerinden gün içi al-sat yapan, kararlarını ajanlarla (gündem, grafik, tarihçi, yönetici) veren ve sonuçları bir sitede dürüstçe raporlayan sistem.

**Architecture:** Sayılar programda, yorum yapay zekâda. Python paketi `asistan` fiyatları çeker, işlemleri değiştirilemez bir SQLite defterine (hash zinciri) yazar, risk kurallarını ve planı uygular. Bekçi bunu macOS launchd ile her 5 dakikada çalıştırır. Claude zamanlanmış görevleri yalnızca CLI'yi çağırır ve karar verir. Site, claude.ai üzerinde bir kez yayınlanan sabit bir sayfadır. Veriyi `db`'den okur, her turda ArtifactData ile `site/durum.json` gönderilir.

**Tech Stack:** Python 3.14 (stdlib: `sqlite3`, `urllib`, `decimal`, `zoneinfo`, `json`), pytest (sadece test), macOS launchd, Claude desktop zamanlanmış görevleri, claude.ai Artifact (`db` kapasitesi).

**Spec:** `docs/2026-11-27-yatirim-asistani-tasarim.md`

## Global Constraints

- Ürün kodunda hiçbir fiyat sabit yazılmaz, tahmin edilmez, enterpolasyon yapılmaz. Her fiyat `prices.get_quote` ya da kaynakların `get_candle` fonksiyonlarından gelir. Test fixture'ları yalnızca `tests/fixtures/` altında durur ve ürün kodu onları asla okumaz.
- Veri alınamazsa işlem yapılmaz ve `no_data` sonucu deftere yazılır.
- Defter yalnızca ekleme kabul eder. UPDATE ve DELETE SQLite trigger'ı ile engellenir. Her olay bir önceki olayın hash'ini içerir.
- Para hesabı `Decimal` ile yapılır, `float` kullanılmaz.
- Saat dilimi `Europe/Istanbul`. Bütün zaman damgaları saat dilimi bilgisi taşır ve ISO 8601 formatında saklanır.
- Başlangıç parası 10.000 TL. Tek varlık en fazla %40. Pozisyon başına zarar-kes en fazla %3. Gün içi toplam zarar %5'i bulursa yeni alım yapılmaz. Kaldıraç ve açığa satış yok.
- BIST pozisyonları 17:50'de, diğerleri 18:00'de kapanır. Hafta sonu ve BIST tatillerinde (BIST varlıkları için) işlem yapılmaz.
- Bayatlık sınırı: kripto 120 sn, diğer varlıklar 1200 sn.
- Maliyetler (her biri yön başına): kripto komisyonu %0,1; BIST komisyonu %0,2 (varsayım); gram altın alış-satış farkı toplam %1 (varsayım); dolar/TL farkı toplam %0,5 (varsayım). Varsayımlar `config/ayarlar.json` içinde `"varsayim": true` ile işaretlenir ve sitede gösterilir.
- Kullanıcıya görünen bütün metinler Türkçe.
- Opus en fazla sabah 1 kez, gün içinde de en fazla 2 kez ek olarak çağrılır.
- Python komutları her zaman `.venv/bin/python -m asistan ...` şeklinde çalıştırılır.

## Review Focus

1. **Mac geç uyanır** (örneğin 18:40'ta). Bekçi açık pozisyonları ilk turda kapatmalı ve bunu `late: true` olarak işaretlemeli. Ertesi günün `day_start` kaydını bozmamalı.
2. **Yahoo, piyasa kapalıyken dünkü fiyatı döndürür.** `regularMarketTime` eski olacağı için bayatlık kontrolü bunu `no_data` saymalı. Fiyat "bugünkü" gibi kullanılmamalı.
3. **Aynı kural iki kez tetiklenir** (Bekçi iki ardışık turda koşulu hâlâ doğru görür). Bir kural günde en fazla bir kez emir üretmeli.
4. **Bekleyen BIST emri 17:50'ye kadar dolmaz.** Emir iptal edilmeli ve `cancel` kaydı düşülmeli. Pozisyon sanki varmış gibi davranılmamalı.
5. **Yapay zekâ geçersiz ya da kuralları aşan bir plan JSON'u yazar** (%60 tutar, %10 zarar-kes, bilinmeyen varlık). Plan reddedilmeli, hata Türkçe ve madde madde dönmeli, eski plan geçerli kalmalı.

---

## Dosya yapısı

```
Yatırım Asistanı/
  config/ayarlar.json           # varlıklar, maliyetler, risk, saatler, tatiller
  asistan/
    __init__.py
    __main__.py                 # CLI giriş noktası
    models.py                   # Quote, Candle, Event, Position, OrderResult, Rule, Plan
    config.py                   # load_config
    clock.py                    # takvim ve kapanış saatleri
    sources/http.py             # get_json, SourceError
    sources/binance.py
    sources/yahoo.py
    prices.py                   # get_quote: yönlendirme, gram altın, bayatlık
    ledger.py                   # değiştirilemez SQLite defteri
    risk.py
    trading.py                  # emir, gerçekleşme, bekleyen emirler, özvarlık
    plan.py                     # plan doğrulama ve kural tetikleme
    watchman.py                 # Bekçi turu
    indicators.py               # SMA, EMA, RSI, MACD, analiz özeti
    audit.py
    performance.py
    export.py                   # site/durum.json ve yedek HTML
  ajanlar/                      # ajan talimatları (markdown)
  hafiza/olaylar.md             # olay hafızası
  raporlar/                     # günlük raporlar YYYY-MM-DD.md
  site/index.html               # claude.ai sayfası (bir kez yayınlanır)
  launchd/com.yatirimasistani.bekci.plist
  veri/defter.sqlite            # git'e girmez
  tests/
```

## Ortak tipler (`asistan/models.py`, Task 1'de yazılır)

```python
@dataclass(frozen=True)
class Quote:
    asset: str            # "BTC", "ETH", "ALTIN", "USD", "THYAO", ...
    price: Decimal        # maliyetler uygulanmamış ham fiyat (TL)
    source: str           # "binance", "yahoo", "yahoo:GC=F+USDTRY=X"
    source_ts: datetime   # fiyatın kaynaktaki zamanı
    fetched_at: datetime
    delayed: bool         # kaynak gecikmeliyse True

@dataclass(frozen=True)
class Candle:
    start: datetime; open: Decimal; high: Decimal; low: Decimal; close: Decimal
    source: str

@dataclass(frozen=True)
class Event:
    id: int; ts: datetime; kind: str; data: dict; prev_hash: str; hash: str

@dataclass(frozen=True)
class Position:
    asset: str; qty: Decimal; avg_cost: Decimal; stop_pct: Decimal; take_pct: Decimal | None
    opened_event_id: int

@dataclass(frozen=True)
class OrderResult:
    status: Literal["filled", "pending", "rejected", "no_data", "cancelled"]
    event_id: int; message: str           # message Türkçe

@dataclass(frozen=True)
class Rule:
    id: str; asset: str; side: Literal["buy", "sell"]
    trigger: Literal["now", "below", "above"]; level: Decimal | None
    amount_tl: Decimal | None             # buy için zorunlu, sell'de None = tamamı
    stop_pct: Decimal; take_pct: Decimal | None; valid_until: time; reason: str

@dataclass(frozen=True)
class Plan:
    day: date; summary: str; rules: list[Rule]

class NoData(Exception): ...               # .reason: str (Türkçe)
class SourceError(Exception): ...
class PlanError(Exception): ...            # .errors: list[str] (Türkçe)
```

Olay türleri (`Event.kind`): `start`, `day_start`, `order`, `fill`, `cancel`, `reject`, `no_data`, `plan`, `run`, `warning`, `audit`, `report`.

---

### Task 0: Proje iskeleti ve canlı kaynak doğrulaması

**Files:**
- Create: `.gitignore` (`.venv/`, `veri/`, `__pycache__/`, `.pytest_cache/`), `requirements-dev.txt` (`pytest`), `asistan/__init__.py`, `tests/__init__.py`, `docs/dogrulama.md`

- [ ] **Step 1:** `git init` çalıştır, `python3 -m venv .venv`, ardından `.venv/bin/pip install -r requirements-dev.txt`.
- [ ] **Step 2:** Canlı doğrulamayı curl ile yap ve sonuçları `docs/dogrulama.md` dosyasına tarih ve saatiyle yaz. Her biri için: çalışıyor mu, `source_ts` ile gerçek saat arasındaki fark ne kadar.
  - Binance: `https://data-api.binance.vision/api/v3/ticker/price?symbol=BTCTRY` (ayrıca ETHTRY, USDTTRY) ve `.../api/v3/klines?symbol=BTCTRY&interval=1m&startTime=<ms>&limit=1`.
  - Yahoo: `https://query1.finance.yahoo.com/v8/finance/chart/<SYM>?interval=1m&range=1d`, `User-Agent: Mozilla/5.0` başlığıyla. Semboller: `USDTRY=X`, `GC=F`, `XU100.IS` ve BIST 30'un güncel bileşenleri (`.IS` uzantılı).
  - BIST 30 bileşen listesini Borsa İstanbul'un ya da güvenilir bir finans sitesinin güncel sayfasından al ve kaynağı belgeye yaz. Yahoo'da veri vermeyen hisseyi listeden çıkar.
  - Yahoo'nun BIST gecikmesini borsa açıkken ölç: `regularMarketTime` ile şimdiki zaman arasındaki fark. Ölçüm piyasa kapalıyken yapılıyorsa belgeye "ölçülemedi, Task 11'deki kuru çalışmada ölçülecek" diye yaz.
- [ ] **Step 3:** 2026 ve 2027 BIST tatil günlerini Borsa İstanbul'un resmî sayfasından al ve kaynak linkiyle `docs/dogrulama.md` dosyasına yaz (Task 1'de config'e girecek).
- [ ] **Step 4:** Commit: `chore: proje iskeleti ve veri kaynağı doğrulaması`.

### Task 1: Ayarlar, modeller ve takvim

**Files:**
- Create: `config/ayarlar.json`, `asistan/models.py`, `asistan/config.py`, `asistan/clock.py`
- Test: `tests/test_config.py`, `tests/test_clock.py`

**Interfaces:**
- Produces: `load_config(path: Path | None = None) -> Config`. `Config` alanları: `start_cash: Decimal`, `assets: dict[str, AssetCfg]`, `risk: RiskCfg`, `staleness_s: dict[str, int]` (`{"crypto":120,"other":1200}`), `holidays: set[date]`, `times: TimesCfg`.
- `AssetCfg(id: str, kind: Literal["crypto","fx","gold","bist"], source: str, symbol: str, fee_rate: Decimal, spread_rate: Decimal, assumption: bool)`.
- `RiskCfg(max_asset_pct=Decimal("40"), max_stop_pct=Decimal("3"), daily_loss_halt_pct=Decimal("5"), max_opus_extra=2)`.
- `TimesCfg(open=time(10,0), bist_last_order=time(17,30), bist_close=time(17,50), close=time(18,0), watch_from=time(9,55), watch_until=time(23,59))`.
- `clock.TZ: ZoneInfo`, `clock.is_trading_day(d: date, cfg) -> bool` (hafta içi ve tatil değil), `clock.asset_tradable(asset: AssetCfg, now: datetime, cfg) -> bool`, `clock.close_time(asset: AssetCfg, cfg) -> time`.
- Kripto, dolar/TL ve altın BIST tatilinde de işlem görebilir (hafta içiyse). Bu durumda sadece BIST varlıkları kapalıdır.

- [ ] **Step 1: Failing testleri yaz**

```python
def test_config_loads_risk_and_costs():
    cfg = load_config()
    assert cfg.start_cash == Decimal("10000")
    assert cfg.risk.max_asset_pct == Decimal("40")
    assert cfg.assets["BTC"].fee_rate == Decimal("0.001")
    assert cfg.assets["ALTIN"].spread_rate == Decimal("0.01") and cfg.assets["ALTIN"].assumption

def test_weekend_and_holiday_not_trading_day(cfg):
    assert not is_trading_day(date(2026, 11, 28), cfg)          # cumartesi
    assert not is_trading_day(next(iter(cfg.holidays)), cfg)

def test_bist_closes_1750_others_1800(cfg):
    assert close_time(cfg.assets["THYAO"], cfg) == time(17, 50)
    assert close_time(cfg.assets["BTC"], cfg) == time(18, 0)

def test_bist_not_tradable_on_holiday_but_crypto_is(cfg): ...   # hafta içi bir tatil günü 11:00
```

- [ ] **Step 2:** `.venv/bin/python -m pytest tests/test_config.py tests/test_clock.py -v` komutunu çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula. `ayarlar.json`'daki tatiller ve BIST 30 listesi Task 0'daki `docs/dogrulama.md`'den gelir.
- [ ] **Step 4:** Testleri çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: ayarlar, modeller ve borsa takvimi`.

### Task 2: Veri kaynakları (Binance, Yahoo)

**Files:**
- Create: `asistan/sources/__init__.py`, `asistan/sources/http.py`, `asistan/sources/binance.py`, `asistan/sources/yahoo.py`, `tests/fixtures/*.json` (Task 0'daki gerçek yanıtlardan kaydedilmiş örnekler)
- Test: `tests/test_sources.py`

**Interfaces:**
- `http.get_json(url: str, timeout: float = 10) -> Any`. Ağ hatası, HTTP ≠ 200 ya da bozuk JSON durumunda `SourceError` fırlatır.
- `binance.get_price(symbol: str, now: datetime) -> tuple[Decimal, datetime]`. Zaman = `now`, çünkü ticker gerçek zamanlı.
- `binance.get_candle(symbol: str, at: datetime) -> Candle | None`. `start ≤ at < start+1dk` aralığındaki 1 dakikalık mum.
- `binance.get_candle_after(symbol: str, at: datetime) -> Candle | None`. `start ≥ at` olan ilk 1 dakikalık mum.
- `binance.get_candles(symbol: str, interval: str, limit: int) -> list[Candle]`.
- `yahoo.get_price(symbol: str) -> tuple[Decimal, datetime]`. Fiyat `meta.regularMarketPrice`, zaman `meta.regularMarketTime`.
- `yahoo.get_candle`, `yahoo.get_candle_after`, `yahoo.get_candles` aynı imzalarla. `chart?interval=1m&period1=..&period2=..` kullanılır. `null` değerli mumlar atlanır.
- Testler `http.get_json`'u monkeypatch ile fixture döndürecek şekilde değiştirir. Ağa çıkan testler `@pytest.mark.live` ile işaretlenir ve varsayılan olarak atlanır (`pytest.ini`: `addopts = -m "not live"`).

- [ ] **Step 1: Failing testleri yaz**

```python
def test_binance_price_parses_decimal(monkeypatch): # fixture: ticker_btctry.json
    price, ts = binance.get_price("BTCTRY", NOW)
    assert isinstance(price, Decimal) and price > 0 and ts == NOW

def test_yahoo_price_uses_regular_market_time(monkeypatch):
    price, ts = yahoo.get_price("THYAO.IS")
    assert ts == datetime.fromtimestamp(FIXTURE_RMT, TZ)

def test_yahoo_skips_null_candles(monkeypatch):  # fixture'da null bir satır var
    assert all(c.close is not None for c in yahoo.get_candles("THYAO.IS", "5m", 50))

def test_http_error_raises_source_error(monkeypatch): ...

@pytest.mark.live
def test_live_binance_btctry(): assert binance.get_price("BTCTRY", datetime.now(TZ))[0] > 0
```

- [ ] **Step 2:** Testleri çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula.
- [ ] **Step 4:** Önce `.venv/bin/python -m pytest tests/test_sources.py -v`, sonra `-m live` ile tekrar çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: Binance ve Yahoo veri kaynakları`.

### Task 3: Fiyat servisi (`prices.get_quote`)

**Files:**
- Create: `asistan/prices.py`
- Test: `tests/test_prices.py`

**Interfaces:**
- Consumes: Task 1 (`Config`, `AssetCfg`, `clock`) ve Task 2 kaynakları.
- Produces: `get_quote(asset_id: str, cfg: Config, now: datetime) -> Quote`. Veri yoksa ya da bayatsa `NoData(reason)` fırlatır.
- Produces: `candle_after(asset_id: str, cfg, at: datetime) -> Candle | None` ve `candle_at(asset_id: str, cfg, at: datetime) -> Candle | None`. Gram altın için iki bileşenden hesaplanır.
- Yönlendirme `AssetCfg.source` alanına göre yapılır. Yedek kaynak varsa (USD için `binance:USDTTRY`) birincil kaynak `SourceError` verdiğinde ona geçilir ve `source` alanına hangisinin kullanıldığı yazılır.
- Gram altın = `GC=F × USDTRY=X ÷ 31.1035`. `source_ts` iki zamandan eskisidir. `source="yahoo:GC=F+USDTRY=X"`.
- Bayatlık: `now - source_ts > staleness_s[kind]` ise `NoData("Fiyat bayat: ... dakika önceki veri")`.
- `delayed = (now - source_ts) > 60 sn`.

- [ ] **Step 1: Failing testleri yaz**

```python
def test_gram_gold_is_derived_from_ounce_and_usdtry(stub_sources):  # GC=F 3600, USDTRY 50
    q = get_quote("ALTIN", cfg, NOW)
    assert q.price == (Decimal("3600") * Decimal("50") / Decimal("31.1035")).quantize(Decimal("0.01"))
    assert q.source == "yahoo:GC=F+USDTRY=X"

def test_stale_yahoo_price_raises_no_data(stub_sources):          # Review Focus 2
    stub_sources.yahoo_ts = NOW - timedelta(hours=16)
    with pytest.raises(NoData): get_quote("THYAO", cfg, NOW)

def test_usd_falls_back_to_binance_usdttry(stub_sources):
    stub_sources.yahoo_fails = True
    assert get_quote("USD", cfg, NOW).source == "binance"

def test_source_error_without_fallback_raises_no_data(stub_sources): ...
```

- [ ] **Step 2:** Testleri çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula.
- [ ] **Step 4:** Testleri çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: fiyat servisi, gram altın ve bayatlık kontrolü`.

### Task 4: Değiştirilemez defter

**Files:**
- Create: `asistan/ledger.py`
- Test: `tests/test_ledger.py`

**Interfaces:**
- Produces: `Ledger(path: Path)`. Açılışta şema oluşturulur: `events(id INTEGER PK, ts TEXT, kind TEXT, data TEXT, prev_hash TEXT, hash TEXT)` ve `BEFORE UPDATE` / `BEFORE DELETE` trigger'ları ile `RAISE(ABORT, 'defter değiştirilemez')`.
- `append(kind: str, data: dict, ts: datetime) -> Event`. `hash = sha256(prev_hash + ts + kind + canonical_json(data))`. Decimal değerler string olarak saklanır.
- `events(kind: str | None = None, day: date | None = None) -> list[Event]`, `verify_chain() -> bool`.
- `cash() -> Decimal`: `start` kaydı + `fill` kayıtlarından hesaplanır (alımda `-(tutar+komisyon)`, satımda `+(tutar-komisyon)`).
- `positions() -> dict[str, Position]`: açık pozisyonlar `fill` kayıtlarından türetilir. Satış pozisyonu tamamen kapatır.
- `pending_orders() -> list[Event]`: `status="pending"` olan ve sonrasında `fill` ya da `cancel` kaydı olmayan `order` kayıtları.
- `day_start(day: date) -> Event | None`.
- `fill.data` alanları: `order_id, asset, side, qty, raw_price, fill_price, amount_tl, fee_tl, source, source_ts, delayed, late, stop_pct, take_pct, rule_id, reason`.
- İlk açılışta `start` kaydı yoksa `start_cash` ile yazılır.

- [ ] **Step 1: Failing testleri yaz**

```python
def test_update_and_delete_are_blocked(tmp_path):
    led = Ledger(tmp_path/"d.sqlite"); led.append("warning", {"m": "x"}, NOW)
    with pytest.raises(sqlite3.DatabaseError): led._db.execute("UPDATE events SET kind='x'")
    with pytest.raises(sqlite3.DatabaseError): led._db.execute("DELETE FROM events")

def test_tampered_row_breaks_chain(tmp_path): ...  # trigger'ı düşürüp data'yı değiştir -> verify_chain() False

def test_cash_and_positions_from_fills(tmp_path):
    # 10000 başlangıç, 3000 TL'lik BTC alımı, komisyon 3 TL
    assert led.cash() == Decimal("6997")
    assert led.positions()["BTC"].qty == Decimal("3000") / FILL_PRICE

def test_start_event_written_once(tmp_path): ...
```

- [ ] **Step 2:** Testleri çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula.
- [ ] **Step 4:** Testleri çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: hash zincirli değiştirilemez defter`.

### Task 5: Risk ve işlem motoru

**Files:**
- Create: `asistan/risk.py`, `asistan/trading.py`
- Test: `tests/test_risk.py`, `tests/test_trading.py`

**Interfaces:**
- Consumes: `get_quote`, `candle_after` (Task 3), `Ledger` (Task 4).
- `risk.check_buy(ledger, cfg, asset_id, amount_tl, equity_now: Decimal, now) -> str | None`. Red nedeni Türkçe döner. Kontroller:
  - varlık tanımlı mı, şu an işlem görüyor mu (`clock.asset_tradable`),
  - BIST için `now ≤ bist_last_order` mı,
  - nakit yeterli mi (komisyon dahil),
  - mevcut pozisyon + yeni tutar ≤ özvarlığın %40'ı mı,
  - gün içi zarar ≥ %5 değil mi (`equity_now` ile `day_start.equity` karşılaştırması),
  - aynı varlıkta açık pozisyon var mı (varsa red: "zaten açık pozisyon var").
- `trading.equity(ledger, cfg, now, quote_fn=get_quote) -> Decimal`: nakit + açık pozisyonların güncel ham fiyatla değeri. Fiyat alınamayan pozisyon son `fill_price` ile değerlenir ve `warning` kaydı düşülür.
- `trading.place_order(ledger, cfg, asset_id, side, amount_tl: Decimal | None, reason: str, now, rule_id: str | None = None, stop_pct: Decimal = Decimal("3"), take_pct: Decimal | None = None, quote_fn=get_quote) -> OrderResult`. Akış:
  1. Alımsa risk kontrolü yapılır. Red varsa `reject` kaydı.
  2. Önce `order` kaydı yazılır (gerekçe burada kilitlenir).
  3. `quote_fn` çağrılır. `NoData` gelirse `no_data` kaydı.
  4. `quote.source_ts ≥ now - 60sn` ise hemen `fill`. Değilse `order` durumu `pending` olur.
- Gerçekleşme fiyatı: alımda `raw × (1 + spread_rate/2)`, satımda `raw × (1 − spread_rate/2)`. `fee_tl = amount × fee_rate`.
- `trading.fill_pending(ledger, cfg, now, candle_fn=candle_after) -> list[OrderResult]`. Bekleyen her emir için `candle_fn(asset, order.ts)` çağrılır. Mum varsa `open` fiyatından `fill` yapılır. Yoksa ve `now ≥ close_time` ise `cancel` ("gecikmeli veri zamanında gelmedi").
- `trading.close_all(ledger, cfg, now, assets: list[str] | None = None, late: bool = False) -> list[OrderResult]`.

- [ ] **Step 1: Failing testleri yaz**

```python
def test_buy_over_40_percent_rejected(env):
    r = place_order(env.led, cfg, "BTC", "buy", Decimal("4500"), "test", NOW, quote_fn=env.q)
    assert r.status == "rejected" and "%40" in r.message

def test_buy_applies_spread_and_fee(env):   # ALTIN ham 3000, spread %1
    f = env.led.events("fill")[-1].data
    assert Decimal(f["fill_price"]) == Decimal("3015.00") and Decimal(f["fee_tl"]) == ...

def test_no_data_means_no_trade(env):
    r = place_order(..., quote_fn=raising(NoData("x")))
    assert r.status == "no_data" and env.led.cash() == Decimal("10000")

def test_reason_is_recorded_before_fill(env):
    ids = [e.kind for e in env.led.events()]
    assert ids.index("order") < ids.index("fill")

def test_delayed_bist_order_pends_then_fills_at_first_candle_after(env): ...
def test_pending_bist_cancelled_at_1750_if_unfilled(env): ...          # Review Focus 4
def test_daily_loss_halt_blocks_buys_but_allows_sells(env): ...
```

- [ ] **Step 2:** Testleri çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula.
- [ ] **Step 4:** Testleri çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: risk kuralları ve sanal işlem motoru`.

### Task 6: Günlük plan

**Files:**
- Create: `asistan/plan.py`, `ajanlar/plan-ornegi.json`
- Test: `tests/test_plan.py`

**Interfaces:**
- Plan JSON biçimi (yönetici bunu yazar):

```json
{"tarih": "2026-11-30", "ozet": "…", "kurallar": [
  {"id": "k1", "varlik": "BTC", "yon": "al", "tetik": "alti", "seviye": "3050000",
   "tutar_tl": "3000", "zarar_kes_yuzde": "2.5", "kar_al_yuzde": "2", "gecerlilik": "16:00",
   "gerekce": "…"}]}
```

  `tetik` değerleri: `hemen` / `alti` / `ustu`. `yon` değerleri: `al` / `sat`.
- `validate_plan(raw: dict, cfg, now) -> Plan`. Hatalar `PlanError(errors: list[str])` ile toplu döner. Kontroller: bilinmeyen varlık, tutar > %40 × `start_cash` ya da ≤ 0, `zarar_kes_yuzde` > 3 ya da ≤ 0, `alti`/`ustu` için seviye yok, `gecerlilik` kapanış saatinden sonra, tarih bugün değil, tekrarlanan `id`, boş `gerekce`.
- `load_plan(ledger, cfg, raw, now) -> Plan`. Plan geçerliyse `plan` kaydı yazılır (önceki plan yenisiyle geçersiz olur ama silinmez). Geçersizse `reject` kaydı yazılır ve `PlanError` yeniden fırlatılır.
- `active_plan(ledger, day) -> Plan | None` (günün son `plan` kaydı).
- `rule_fired(ledger, day, rule_id) -> bool`. Bu kuralla günün herhangi bir planında `order` yazılmış mı.
- `triggered(rule: Rule, quote: Quote) -> bool`.

- [ ] **Step 1: Failing testleri yaz**

```python
def test_plan_errors_are_collected_in_turkish():                 # Review Focus 5
    with pytest.raises(PlanError) as e:
        validate_plan({"tarih": TODAY, "ozet": "x", "kurallar": [
            {"id": "k1", "varlik": "DOGE", "yon": "al", "tetik": "hemen", "tutar_tl": "6000",
             "zarar_kes_yuzde": "10", "gecerlilik": "16:00", "gerekce": ""}]}, cfg, NOW)
    assert len(e.value.errors) == 4  # varlık, tutar, zarar-kes, gerekçe

def test_invalid_plan_keeps_previous_plan(led): ...
def test_below_trigger(): assert triggered(rule_below(100), quote(99)) and not triggered(rule_below(100), quote(101))
```

- [ ] **Step 2:** Testleri çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula.
- [ ] **Step 4:** Testleri çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: günlük plan doğrulama ve tetikler`.

### Task 7: Bekçi ve launchd

**Files:**
- Create: `asistan/watchman.py`, `launchd/com.yatirimasistani.bekci.plist`, `scripts/bekci-kur.sh`
- Test: `tests/test_watchman.py`

**Interfaces:**
- `run_once(ledger, cfg, now, quote_fn=get_quote, candle_fn=candle_after) -> list[str]`. Yaptıklarının Türkçe özetini döner. Sıra:
  1. `now` işlem günü değilse ya da `watch_from` öncesiyse hiçbir şey yapma.
  2. Günün `day_start` kaydı yoksa yaz: özvarlık, ayrıca kıyas senaryoları için BTC ve ALTIN ham fiyatları (fiyat alınamazsa o kıyas alanı `null`).
  3. Önceki günden açık pozisyon varsa `close_all(late=True)` çağır (Review Focus 1).
  4. `fill_pending` çağır.
  5. Açık pozisyonlarda zarar-kes ve kâr-al kontrolü: ham fiyat ≤ `avg_cost × (1 − stop/100)` ya da ≥ `avg_cost × (1 + take/100)` ise sat.
  6. Aktif planın kuralları: kural bugün tetiklenmemişse, süresi geçmemişse ve `triggered` doğruysa `place_order`.
  7. BIST için `now ≥ 17:50`, diğerleri için `now ≥ 18:00` ise ilgili açık pozisyonları kapat. Kapanış saatinden 10 dakikadan fazla sonra kapatılıyorsa `late=True`.
- CLI: `.venv/bin/python -m asistan watch`. Her çalıştırmada `run` kaydı yazılır (`{"kind": "watch", "actions": [...]}`).
- plist: `StartInterval` 300, `ProgramArguments` = venv python'un mutlak yolu, `-m asistan watch`, `WorkingDirectory` proje klasörü, log dosyası `veri/bekci.log`. `bekci-kur.sh` plist'i `~/Library/LaunchAgents` altına kopyalar ve `launchctl bootstrap gui/$(id -u)` ile yükler. **Kullanıcıya hangi dosyanın nereye kopyalanacağı söylenip onay alındıktan sonra çalıştırılır.**

- [ ] **Step 1: Failing testleri yaz**

```python
def test_rule_fires_only_once_per_day(env):                       # Review Focus 3
    run_once(env.led, cfg, T1, env.q, env.c); run_once(env.led, cfg, T1 + timedelta(minutes=5), env.q, env.c)
    assert len([e for e in env.led.events("order") if e.data["rule_id"] == "k1"]) == 1

def test_stop_loss_sells_at_3_percent(env): ...
def test_closes_bist_at_1750_and_crypto_at_1800(env): ...
def test_late_wakeup_closes_previous_day_positions_marked_late(env):  # Review Focus 1
    # pozisyon dün açık kalmış, bugün 09:56'da ilk tur
    f = env.led.events("fill")[-1].data
    assert f["late"] is True and env.led.positions() == {}
    assert env.led.day_start(TODAY) is not None

def test_weekend_does_nothing(env): assert run_once(env.led, cfg, SATURDAY_11, env.q, env.c) == []
```

- [ ] **Step 2:** Testleri çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula.
- [ ] **Step 4:** Testleri çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: bekçi ve launchd zamanlayıcısı`.

### Task 8: Göstergeler ve ajanlara veri özeti

**Files:**
- Create: `asistan/indicators.py`
- Modify: `asistan/__main__.py` (`snapshot`, `quote`, `buy`, `sell`, `plan-load`, `status`, `hourly-precheck`, `log-run` komutları)
- Test: `tests/test_indicators.py`, `tests/test_cli.py`

**Interfaces:**
- `sma(values: list[Decimal], n) -> Decimal | None`, `ema(values, n) -> Decimal | None`, `rsi(values, n=14) -> Decimal | None` (Wilder yöntemi), `macd(values) -> tuple[macd, signal, hist] | None` (12, 26, 9). Veri yetersizse `None` döner. Uydurma değer üretilmez.
- `snapshot(ledger, cfg, now) -> dict`. Her varlık için: `quote` (fiyat, kaynak, zaman, gecikmeli) ya da `{"veri_yok": reason}`; 15 dakikalık ve 1 saatlik mumlardan göstergeler; günlük değişim yüzdesi. Ayrıca açık pozisyonlar, nakit, özvarlık, aktif plan, bugünkü işlemler ve `opus_kalan` (`2 − bugünkü opus_extra run sayısı`).
- `hourly_precheck(ledger, cfg, now) -> dict`. İçerik: `{"onemli": bool, "nedenler": [...], "opus_kalan": int}`. `onemli` şu durumlarda True olur: son kontrolden bu yana herhangi bir varlıkta %1,5'ten büyük hareket, açık pozisyon zarar-kes seviyesinin %1 yakınında, ya da plan tetiklenmiş.
- CLI çıktıları JSON (`ensure_ascii=False`) olarak stdout'a yazılır. Hata durumunda çıkış kodu 1 ve Türkçe mesaj.
- `buy <VARLIK> <TL> --reason "…" [--stop 3] [--take 2]` ve `sell <VARLIK> --reason "…"` komutları `place_order` çağırır. **Fiyat argümanı yoktur.**
- `log-run <tur> [--note]`. Tur değerleri: `sabah`, `saatlik`, `opus_extra`, `aksam`, `haftalik`, `kacirildi`, `limit`.

- [ ] **Step 1: Failing testleri yaz**

```python
def test_rsi_known_series(): assert rsi(RSI_SERIES, 14).quantize(Decimal("0.01")) == RSI_EXPECTED
def test_indicators_none_when_insufficient(): assert sma([Decimal(1)] * 5, 20) is None
def test_cli_buy_has_no_price_argument():
    assert "price" not in subprocess.run([PY, "-m", "asistan", "buy", "--help"], capture_output=True, text=True).stdout.lower()
def test_snapshot_marks_missing_data(env): assert "veri_yok" in snapshot(...)["varliklar"]["THYAO"]
def test_opus_budget_counts_down(env): ...
```

  (`RSI_SERIES` ve `RSI_EXPECTED`: yayımlanmış, çözümlü bir RSI örneğinden alınır, örneğin StockCharts'ın RSI hesaplama örneği. Seri ve beklenen değer, kaynak linkiyle birlikte test dosyasına yazılır. Beklenen değer ezberden yazılmaz.)

- [ ] **Step 2:** Testleri çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula.
- [ ] **Step 4:** Testleri çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: teknik göstergeler ve ajan CLI'si`.

### Task 9: Denetim, performans ve dışa aktarma

**Files:**
- Create: `asistan/audit.py`, `asistan/performance.py`, `asistan/export.py`
- Modify: `asistan/__main__.py` (`close-day`, `export`, `verify-chain`)
- Test: `tests/test_audit.py`, `tests/test_performance.py`, `tests/test_export.py`

**Interfaces:**
- `audit_day(ledger, cfg, day, candle_fn=candle_at) -> dict`. Günün her `fill` kaydı için `source_ts` anındaki 1 dakikalık mum alınır. `low × 0.999 ≤ raw_price ≤ high × 1.001` ise `ok`, değilse `uyusmazlik`, mum alınamazsa `dogrulanamadi`. Defter zinciri de doğrulanır. Sonuç `audit` kaydı olarak yazılır.
- `performance.daily(ledger, cfg, day) -> dict`. İçerik: `baslangic`, `bitis`, `degisim_tl`, `degisim_yuzde`, `islemler`, `isabet` (kârla kapanan / kapanan, net maliyetlerle).
- `performance.curve(ledger) -> list[dict]`. Her işlem günü için kapanış özvarlığı.
- `performance.benchmarks(ledger) -> dict`. `nakit` sabit 10.000. `btc_tut` ve `altin_tut` ilk `day_start` ham fiyatından alınıp en son `day_start` (ya da kapanış) fiyatıyla değerlenir. Hesaplanamayan kıyas `null` olur.
- `performance.hit_rate(ledger) -> {"isabetli": int, "toplam": int, "oran": Decimal | None}`.
- `close-day` komutu (18:05'te çalışır): kapanmamış pozisyon varsa `close_all(late=True)`, ardından `audit_day` ve `daily`. Sonuç JSON olarak döner.
- `export.write_state(ledger, cfg, now, path=Path("site/durum.json")) -> Path`. İçerik: `son_guncelleme`, `ozvarlik`, `nakit`, `pozisyonlar`, `plan`, `bugun_islemler` (her işlemde kaynak, saat, gecikmeli/geç etiketi ve denetim sonucu), `egri`, `kiyas`, `isabet`, son 30 günün raporlarının başlık ve özeti, `varsayimlar` (config'te `assumption=true` olan maliyetler), `uyarilar` (bugünkü `warning`, `no_data`, `kacirildi` ve `limit` kayıtları). Dosya 200 KiB'ı geçmemeli. Geçerse en eski raporlar çıkarılır.
- `export.write_report_doc(day, markdown_path) -> Path`. `site/rapor-YYYY-MM-DD.json` dosyasını `{"tarih", "markdown"}` içeriğiyle yazar.
- `export.write_local_html(state, path=Path("site/yerel.html"))`. Yedek plan: `site/index.html` görünümünü durum verisi gömülü olarak üretir. JSON'daki `<` karakterleri `<` olarak yazılır.

- [ ] **Step 1: Failing testleri yaz**

```python
def test_audit_flags_price_outside_candle(env): assert audit_day(...)["sonuclar"][0]["durum"] == "uyusmazlik"
def test_audit_unverifiable_when_no_candle(env): ...
def test_hit_rate_counts_net_of_costs(env):  # 3 TL brüt kâr, 4 TL maliyet -> isabetsiz
    assert hit_rate(env.led) == {"isabetli": 0, "toplam": 1, "oran": Decimal("0")}
def test_export_under_200kib_and_lists_assumptions(env): ...
def test_state_includes_no_data_warnings(env): ...
```

- [ ] **Step 2:** Testleri çalıştır. Beklenen: FAIL.
- [ ] **Step 3:** Uygula.
- [ ] **Step 4:** Testleri çalıştır. Beklenen: PASS.
- [ ] **Step 5:** Commit: `feat: akşam denetimi, performans ve dışa aktarma`.

### Task 10: Site

**Files:**
- Create: `site/index.html`
- Modify: `asistan/export.py` (`write_local_html` aynı HTML şablonunu kullanır)

**Interfaces:**
- Consumes: `site/durum.json` şeması (Task 9). Bu veri `db`'ye `durum/guncel` belgesi olarak, raporlar `raporlar/<YYYY-MM-DD>` belgeleri olarak gönderilir.
- Sayfa yayınlamadan önce `artifact-design` ve `artifact-capabilities` becerileri yüklenir. Kapasiteler: `{db: {rules: [{path: "durum", read: "view", write: "owner"}, {path: "raporlar", read: "view", write: "owner"}]}}`. Sayfa hiçbir şey yazmaz.
- Bölümler: Bugün, İşlem defteri, Raporlar, Performans (özvarlık eğrisi ve kıyas çizgileri, `dataviz` becerisiyle), Olay hafızası, Varsayımlar ve uyarılar. Her bölümde "son güncelleme" saati. `gecikmeli`, `geç`, `uyuşmazlık`, `veri yok` etiketleri belirgin renklerle gösterilir. Telefonda da düzgün görünmeli.
- `db` boşken "Henüz veri yok. İlk tur yapılınca burada görünecek." mesajı gösterilir. Sayfada örnek ya da uydurma rakam bulunmaz.
- Veriler `textContent` ile yerleştirilir. Raporların markdown'u güvenli biçimde (HTML escape edilmiş) işlenir.

- [ ] **Step 1:** Sayfayı yaz ve yayınla (icon: `chart`). URL'i `config/ayarlar.json` dosyasındaki `site_url` alanına yaz.
- [ ] **Step 2:** `.venv/bin/python -m asistan export` çalıştır, ardından ArtifactData `set` ile `durum/guncel` belgesini `file_path: site/durum.json` vererek gönder.
- [ ] **Step 3:** Doğrula: ArtifactData `list` ile `durum` koleksiyonunda belgenin olduğunu kontrol et. Sayfayı aç ve boş durum ile dolu durumun ikisini de kontrol et.
- [ ] **Step 4:** Commit: `feat: takip sitesi`.

### Task 11: Ajanlar, zamanlanmış görevler ve kuru çalışma

**Files:**
- Create: `ajanlar/ortak.md` (bütün ajanlara ortak kurallar), `ajanlar/gundem.md`, `ajanlar/grafik.md`, `ajanlar/tarihci.md`, `ajanlar/yonetici-sabah.md`, `ajanlar/saatlik.md`, `ajanlar/aksam.md`, `ajanlar/haftalik.md`, `hafiza/olaylar.md` (boş başlık), `CLAUDE.md` (projenin kısa tanımı ve "fiyat asla elle yazılmaz" kuralı)

**Interfaces:**
- `ortak.md` içeriği:
  - Fiyat, oran ya da rakam asla kendi bilginden yazılmaz. Rakamlar yalnızca `snapshot` / `quote` çıktısından ya da kaynağı linklenmiş haberden alınır.
  - Her haber iddiasında kaynak URL'si ve yayın zamanı bulunur. Son 48 saatten eski haber "güncel" diye sunulmaz.
  - Tarihçi her geçmiş benzerlik için tarih, olay, piyasanın tepkisi ve kaynak verir. Emin olmadığı yeri "doğrulanamadı" diye yazar.
  - İşlem yalnızca `buy` / `sell` / `plan-load` CLI komutlarıyla yapılır.
- Zamanlanmış görevler (`mcp__scheduled-tasks__create_scheduled_task`, yerel saat). Her görevin talimatı kendi başına yeterli olacak şekilde yazılır: proje yolu, okunacak ajan dosyası ve komutlar.

| taskId | cron | Ne yapar |
|---|---|---|
| `yatirim-sabah` | `30 9 * * 1-5` | `log-run sabah` + `snapshot`. Gündem ve grafik ajanları paralel (Sonnet), ardından tarihçi (Sonnet), `hafiza/olaylar.md` dosyasını da okur. Ana oturum yönetici rolünde planı yazar ve `plan-load` ile yükler (hata varsa düzeltip tekrar dener, en fazla 2 kez). Ardından `export` ve ArtifactData `set`. |
| `yatirim-saatlik` | `0 10-17 * * 1-5` | `log-run saatlik` + `hourly-precheck`. Haiku alt ajanı son 1 saatin önemli haber başlıklarına bakar. `onemli` doğruysa ya da önemli bir haber varsa ve `opus_kalan > 0` ise `log-run opus_extra`, plan güncellenir. Ardından `export` ve `set`. Önemli bir şey yoksa sadece `export` ve `set`. |
| `yatirim-aksam` | `5 18 * * 1-5` | `close-day`. Raporcu (Sonnet) `raporlar/YYYY-MM-DD.md` dosyasını yazar: günün işlemleri, kâr/zarar, isabet, tutan ve tutmayan tahminler, denetim sonucu, kıyaslar. Ardından `hafiza/olaylar.md`'ye günün olay → tepki kayıtları eklenir (rakamlar defterden). Sonra `export`, `write_report_doc`, ArtifactData `set` (durum ve rapor) ve PushNotification ("Günün raporu hazır: 10.000 → X TL"). |
| `yatirim-haftalik` | `30 18 * * 5` | Haftanın raporlarını ve performansı okur, `raporlar/hafta-YYYY-WW.md` yazar. Kural değişikliklerini **sadece öneri** olarak yazar, ayarları değiştirmez. |

- **Geç başlayan görev** (uygulama kapalıyken kaçırılıp sonradan çalışan): sabah görevi 10:30'dan sonra başladıysa `log-run kacirildi --note "sabah geç başladı"` çalıştırır ve plan özetine "GEÇ" yazarak devam eder. 17:00'den sonra başladıysa plan yazmaz. Saatlik görev planlanan saatten 30 dakikadan fazla geç başladıysa `log-run kacirildi` yazar ve sadece `export` yapar. Akşam görevi ne zaman başlarsa başlasın çalışır, çünkü `close-day` geç kapanışları zaten işaretler.
- Kullanım limiti ya da hata durumunda talimat şunu söyler: mümkünse `log-run limit --note "…"` çalıştır, ardından planı değiştirmeden dur. Bekçi çalışmaya devam eder.

- [ ] **Step 1:** Ajan dosyalarını ve `CLAUDE.md`'yi yaz.
- [ ] **Step 2:** `yatirim-saatlik` görevini `fireAt` ile 2 dakika sonrası için tek seferlik deneme olarak oluştur. Kullanıcı başında olmadan tamamlandığını doğrula: izin istemi olmamalı, `run` kaydı yazılmalı, site güncellenmeli. İzin istemine takılırsa durup kullanıcıya hangi aracın onay istediğini söyle. **İzin ayarlarını kendin değiştirme.**
- [ ] **Step 3:** Bekçiyi kur. Önce kullanıcıya `~/Library/LaunchAgents/com.yatirimasistani.bekci.plist` dosyasının kopyalanacağını söyle ve onay al, sonra `scripts/bekci-kur.sh` çalıştır. `veri/bekci.log` dosyasında 5 dakika arayla iki tur görülmeli.
- [ ] **Step 4:** Dört tekrarlayan görevi oluştur. Kullanıcıya iki şey söylenir: görevler uygulama açıkken çalışır, ve Mac'in hafta içi 09:00–18:30 arası uyumaması gerekir (Sistem Ayarları > Pil/Enerji).
- [ ] **Step 5:** Commit: `feat: ajanlar ve zamanlanmış görevler`.
- [ ] **Step 6: Kuru çalışma (5 işlem günü).** Her akşam kontrol edilecekler: `verify-chain` true mu, denetimde `uyusmazlik` var mı, `kacirildi` ve `limit` kayıtları, gerçek BIST gecikmesi (`docs/dogrulama.md`'ye yazılır), Pro kullanımı (`mcp__ccd_session_mgmt__get_usage`). Hafta sonunda kullanıcıya bir özet sunulur. Pro limitine sığmıyorsa önerilen düzeltme sohbette onaya sunulur.

---

## Kapsam dışı (bu planda yok)

Gerçek borsa hesabı bağlantısı, API anahtarları, kaldıraç, açığa satış, siteden ayar değiştirme.
