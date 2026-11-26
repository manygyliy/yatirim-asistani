"""Basit JSON indirici. Her hata SourceError olur."""
from __future__ import annotations

import json
import urllib.request
from typing import Any

from ..models import SourceError

UA = "Mozilla/5.0 (YatirimAsistani)"


def get_json(url: str, timeout: float = 10) -> Any:
    req = urllib.request.Request(url, headers={"User-Agent": UA, "Accept": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            if resp.status != 200:
                raise SourceError(f"HTTP {resp.status}: {url}")
            return json.loads(resp.read().decode("utf-8"))
    except SourceError:
        raise
    except Exception as e:  # ağ, zaman aşımı, bozuk JSON
        raise SourceError(f"{type(e).__name__}: {e}") from e
