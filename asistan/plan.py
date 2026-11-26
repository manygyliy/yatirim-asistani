"""Günlük plan: yöneticinin yazdığı, makinenin kontrol edebileceği kurallar."""
from __future__ import annotations

from datetime import date, datetime, time
from decimal import Decimal, InvalidOperation

from . import clock
from .config import Config
from .ledger import Ledger
from .models import Plan, PlanError, Quote, Rule

SIDES = {"al": "buy", "sat": "sell"}
TRIGGERS = {"hemen": "now", "alti": "below", "ustu": "above"}


def _dec(v) -> Decimal | None:
    if v is None or v == "":
        return None
    try:
        d = Decimal(str(v))
    except InvalidOperation:
        return None
    return d if d.is_finite() else None


def _time(v) -> time | None:
    try:
        h, m = str(v).split(":")
        return time(int(h), int(m))
    except (ValueError, TypeError):
        return None


def validate_plan(raw: dict, cfg: Config, now: datetime) -> Plan:
    errors: list[str] = []
    today = now.astimezone(clock.TZ).date()
    try:
        day = date.fromisoformat(str(raw.get("tarih")))
    except ValueError:
        day = None
    if day != today:
        errors.append(f"Plan tarihi bugün ({today.isoformat()}) olmalı, verilen: {raw.get('tarih')}")
    summary = str(raw.get("ozet") or "").strip()
    if not summary:
        errors.append("Plan özeti (ozet) boş olamaz")
    raw_rules = raw.get("kurallar")
    if not isinstance(raw_rules, list):
        errors.append("kurallar bir liste olmalı")
        raw_rules = []

    rules, seen = [], set()
    cap = cfg.start_cash * cfg.risk.max_asset_pct / 100
    for i, r in enumerate(raw_rules, 1):
        if not isinstance(r, dict):
            errors.append(f"Kural {i}: geçersiz biçim (bir nesne olmalı)")
            continue
        rid = str(r.get("id") or "").strip()
        tag = f"Kural {rid or i}"
        n_before = len(errors)
        if not rid:
            errors.append(f"{tag}: id eksik")
        elif rid in seen:
            errors.append(f"{tag}: aynı id iki kez kullanılmış")
        seen.add(rid)
        asset = cfg.assets.get(str(r.get("varlik")))
        if asset is None:
            errors.append(f"{tag}: bilinmeyen varlık {r.get('varlik')}")
        side = SIDES.get(r.get("yon"))
        if side is None:
            errors.append(f"{tag}: yon 'al' ya da 'sat' olmalı")
        trig = TRIGGERS.get(r.get("tetik"))
        if trig is None:
            errors.append(f"{tag}: tetik 'hemen', 'alti' ya da 'ustu' olmalı")
        level = _dec(r.get("seviye"))
        if trig in ("below", "above") and (level is None or level <= 0):
            errors.append(f"{tag}: '{r.get('tetik')}' tetiği için pozitif bir seviye gerekli")
        amount = _dec(r.get("tutar_tl"))
        if side == "buy" and (amount is None or amount <= 0 or amount > cap):
            errors.append(f"{tag}: tutar 0'dan büyük ve en fazla %{cfg.risk.max_asset_pct} ({cap:.0f} TL) olmalı")
        stop = _dec(r.get("zarar_kes_yuzde")) if r.get("zarar_kes_yuzde") is not None else cfg.risk.max_stop_pct
        if stop is None or stop <= 0 or stop > cfg.risk.max_stop_pct:
            errors.append(f"{tag}: zarar-kes %0 ile %{cfg.risk.max_stop_pct} arasında olmalı")
        take = _dec(r.get("kar_al_yuzde"))
        if r.get("kar_al_yuzde") is not None and (take is None or take <= 0):
            errors.append(f"{tag}: kâr-al pozitif olmalı")
        until = _time(r.get("gecerlilik"))
        if until is None:
            errors.append(f"{tag}: gecerlilik 'SS:DD' biçiminde olmalı")
        elif asset is not None and until > clock.close_time(asset, today, cfg):
            errors.append(f"{tag}: gecerlilik kapanış saatinden ({clock.close_time(asset, today, cfg).strftime('%H:%M')}) sonra olamaz")
        reason = str(r.get("gerekce") or "").strip()
        if not reason:
            errors.append(f"{tag}: gerekçe boş olamaz")
        if len(errors) == n_before:
            rules.append(Rule(rid, asset.id, side, trig, level, amount if side == "buy" else None,
                              stop, take, until, reason))
    if errors:
        raise PlanError(errors)
    return Plan(day=today, summary=summary, rules=rules)


def _rule_dict(r: Rule) -> dict:
    return {"id": r.id, "asset": r.asset, "side": r.side, "trigger": r.trigger, "level": r.level,
            "amount_tl": r.amount_tl, "stop_pct": r.stop_pct, "take_pct": r.take_pct,
            "valid_until": r.valid_until.strftime("%H:%M"), "reason": r.reason}


def load_plan(ledger: Ledger, cfg: Config, raw: dict, now: datetime) -> Plan:
    try:
        p = validate_plan(raw, cfg, now)
    except PlanError as e:
        ledger.append("reject", {"kind": "plan", "errors": e.errors, "raw": raw}, now)
        raise
    ledger.append("plan", {"day": p.day.isoformat(), "summary": p.summary, "rules": [_rule_dict(r) for r in p.rules]}, now)
    return p


def active_plan(ledger: Ledger, day: date) -> Plan | None:
    evs = [e for e in ledger.events("plan") if e.data.get("day") == day.isoformat()]
    if not evs:
        return None
    d = evs[-1].data
    rules = [
        Rule(r["id"], r["asset"], r["side"], r["trigger"], _dec(r["level"]), _dec(r["amount_tl"]),
             _dec(r["stop_pct"]), _dec(r["take_pct"]), _time(r["valid_until"]), r["reason"])
        for r in d["rules"]
    ]
    return Plan(day=day, summary=d["summary"], rules=rules)


def rule_fired(ledger: Ledger, day: date, rule_id: str) -> bool:
    """Bu kural bugün emir ya da red üretti mi? (veri yokken tekrar denenir)"""
    return any(e.data.get("rule_id") == rule_id for e in ledger.events(day=day) if e.kind in ("order", "reject"))


def triggered(rule: Rule, quote: Quote) -> bool:
    if rule.trigger == "now":
        return True
    if rule.trigger == "below":
        return quote.price <= rule.level
    return quote.price >= rule.level
