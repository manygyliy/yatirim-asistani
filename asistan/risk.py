"""Risk kuralları. Yapay zekâ bu kontrolleri atlatamaz: her alım buradan geçer."""
from __future__ import annotations

from datetime import datetime
from decimal import Decimal

from . import clock
from .config import Config
from .ledger import D, Ledger


def pending_buy_total(ledger: Ledger, cfg: Config) -> Decimal:
    total = Decimal("0")
    for o in ledger.pending_orders():
        if o.data["side"] == "buy":
            a = cfg.assets[o.data["asset"]]
            amt = D(o.data["amount_tl"])
            total += amt + amt * a.fee_rate
    return total


def check_stop(cfg: Config, stop_pct: Decimal) -> str | None:
    if not stop_pct.is_finite() or stop_pct <= 0 or stop_pct > cfg.risk.max_stop_pct:
        return f"Zarar-kes %0 ile %{cfg.risk.max_stop_pct} arasında olmalı (verilen: %{stop_pct})"
    return None


def check_buy(
    ledger: Ledger, cfg: Config, asset_id: str, amount_tl: Decimal, equity_now: Decimal, now: datetime
) -> str | None:
    """Alım uygunsa None, değilse Türkçe red nedeni."""
    a = cfg.assets.get(asset_id)
    if a is None:
        return f"Bilinmeyen varlık: {asset_id}"
    if amount_tl is None or amount_tl <= 0:
        return "Alım tutarı sıfırdan büyük olmalı"
    if not clock.asset_tradable(a, now, cfg):
        return f"{asset_id} şu an işlem görmüyor (işlem saatleri dışında ya da tatil)"
    last = clock.last_order_time(a, now.astimezone(clock.TZ).date(), cfg)
    if a.kind == "bist" and now.astimezone(clock.TZ).time() > last:
        return f"BIST için son emir saati ({last.strftime('%H:%M')}) geçti"
    if asset_id in ledger.positions():
        return f"{asset_id} için zaten açık pozisyon var"
    if any(o.data["asset"] == asset_id for o in ledger.pending_orders()):
        return f"{asset_id} için bekleyen emir var"
    need = amount_tl + amount_tl * a.fee_rate
    available = ledger.cash() - pending_buy_total(ledger, cfg)
    if need > available:
        return f"Yetersiz nakit: gereken {need:.2f} TL, kullanılabilir {available:.2f} TL"
    cap = equity_now * cfg.risk.max_asset_pct / 100
    if amount_tl > cap:
        return f"Tek varlığa en fazla %{cfg.risk.max_asset_pct} yatırılabilir (en fazla {cap:.2f} TL)"
    ds = ledger.day_start(now.astimezone(clock.TZ).date())
    if ds is not None:
        floor = D(ds.data["equity"]) * (1 - cfg.risk.daily_loss_halt_pct / 100)
        if equity_now <= floor:
            return f"Günlük zarar sınırı (%{cfg.risk.daily_loss_halt_pct}) aşıldı, bugün yeni alım yapılmaz"
    return None
