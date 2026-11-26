"""Paylaşılan veri tipleri ve hatalar."""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date, datetime, time
from decimal import Decimal
from typing import Literal


@dataclass(frozen=True)
class Quote:
    asset: str
    price: Decimal  # maliyetler uygulanmamış ham fiyat (TL)
    source: str
    source_ts: datetime  # fiyatın kaynaktaki zamanı
    fetched_at: datetime
    delayed: bool


@dataclass(frozen=True)
class Candle:
    start: datetime
    open: Decimal
    high: Decimal
    low: Decimal
    close: Decimal
    source: str


@dataclass(frozen=True)
class Event:
    id: int
    ts: datetime
    kind: str
    data: dict
    prev_hash: str
    hash: str


@dataclass(frozen=True)
class Position:
    asset: str
    qty: Decimal
    avg_cost: Decimal  # gerçekleşme fiyatı (TL)
    stop_pct: Decimal
    take_pct: Decimal | None
    opened_event_id: int
    opened_ts: datetime


@dataclass(frozen=True)
class OrderResult:
    status: Literal["filled", "pending", "rejected", "no_data", "cancelled"]
    event_id: int
    message: str


@dataclass(frozen=True)
class Rule:
    id: str
    asset: str
    side: Literal["buy", "sell"]
    trigger: Literal["now", "below", "above"]
    level: Decimal | None
    amount_tl: Decimal | None
    stop_pct: Decimal
    take_pct: Decimal | None
    valid_until: time
    reason: str


@dataclass(frozen=True)
class Plan:
    day: date
    summary: str
    rules: list[Rule]


class NoData(Exception):
    def __init__(self, reason: str):
        super().__init__(reason)
        self.reason = reason


class SourceError(Exception):
    pass


class PlanError(Exception):
    def __init__(self, errors: list[str]):
        super().__init__("; ".join(errors))
        self.errors = errors
