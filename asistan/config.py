"""config/ayarlar.json dosyasını okur."""
from __future__ import annotations

import json
from dataclasses import dataclass
from datetime import date, datetime, time
from decimal import Decimal
from pathlib import Path
from typing import Literal

ROOT = Path(__file__).resolve().parent.parent
DEFAULT_PATH = ROOT / "config" / "ayarlar.json"


@dataclass(frozen=True)
class AssetCfg:
    id: str
    name: str
    kind: Literal["crypto", "fx", "gold", "bist"]
    source: str
    symbol: str
    fallback: str | None
    fee_rate: Decimal
    spread_rate: Decimal
    assumption: bool


@dataclass(frozen=True)
class RiskCfg:
    max_asset_pct: Decimal
    max_stop_pct: Decimal
    daily_loss_halt_pct: Decimal
    max_opus_extra: int


@dataclass(frozen=True)
class TimesCfg:
    open: time
    bist_last_order: time
    bist_close: time
    close: time
    watch_from: time
    half_bist_last_order: time
    half_bist_close: time


@dataclass(frozen=True)
class SpecialSession:
    """Normal saatler dışında, belirli varlıklarda geçici işlem penceresi (ör. gece kripto seansı)."""
    start: datetime
    end: datetime
    assets: frozenset[str]

    def active(self, at: datetime) -> bool:
        return self.start <= at < self.end


@dataclass(frozen=True)
class Config:
    start_cash: Decimal
    site_url: str | None
    assets: dict[str, AssetCfg]
    risk: RiskCfg
    staleness_s: dict[str, int]
    times: TimesCfg
    holidays: frozenset[date]
    half_days: frozenset[date]
    special: SpecialSession | None = None


def _t(s: str) -> time:
    h, m = s.split(":")
    return time(int(h), int(m))


def load_config(path: Path | None = None) -> Config:
    raw = json.loads(Path(path or DEFAULT_PATH).read_text(encoding="utf-8"))
    assets = {
        k: AssetCfg(
            id=k,
            name=v["ad"],
            kind=v["tur"],
            source=v["kaynak"],
            symbol=v["sembol"],
            fallback=v.get("yedek"),
            fee_rate=Decimal(v["komisyon"]),
            spread_rate=Decimal(v["fark"]),
            assumption=bool(v["varsayim"]),
        )
        for k, v in raw["varliklar"].items()
    }
    r, s = raw["risk"], raw["saatler"]
    return Config(
        start_cash=Decimal(raw["baslangic_nakit"]),
        site_url=raw.get("site_url"),
        assets=assets,
        risk=RiskCfg(
            max_asset_pct=Decimal(r["varlik_basina_azami_yuzde"]),
            max_stop_pct=Decimal(r["azami_zarar_kes_yuzde"]),
            daily_loss_halt_pct=Decimal(r["gunluk_zarar_durdurma_yuzde"]),
            max_opus_extra=int(r["gunluk_ek_opus"]),
        ),
        staleness_s=dict(raw["bayatlik_sn"]),
        times=TimesCfg(
            open=_t(s["acilis"]),
            bist_last_order=_t(s["bist_son_emir"]),
            bist_close=_t(s["bist_kapanis"]),
            close=_t(s["kapanis"]),
            watch_from=_t(s["bekci_baslangic"]),
            half_bist_last_order=_t(s["yarim_gun_bist_son_emir"]),
            half_bist_close=_t(s["yarim_gun_bist_kapanis"]),
        ),
        holidays=frozenset(date.fromisoformat(d) for d in raw["tatiller"]),
        half_days=frozenset(date.fromisoformat(d) for d in raw["yarim_gunler"]),
        special=(SpecialSession(datetime.fromisoformat(raw["ozel_seans"]["baslangic"]),
                                datetime.fromisoformat(raw["ozel_seans"]["bitis"]),
                                frozenset(raw["ozel_seans"]["varliklar"]))
                 if raw.get("ozel_seans") else None),
    )
