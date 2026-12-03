"""Bulut ajanının tarafı: isteği depoya gönderir ve Bekçinin sonucunu bekler.

Kullanım (bulut ajanı): python3 -m asistan istek <tur> [--json '{"varlik": "BTC", ...}'] [--dosya plan.json]
"""
from __future__ import annotations

import json
import subprocess
import time
from pathlib import Path

from .config import ROOT
from .requests import make_request

WAIT_S = 600
POLL_S = 15


def _git(*args: str, check: bool = True) -> subprocess.CompletedProcess:
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=check)


def push_with_retry(paths: list[str], message: str, tries: int = 5) -> None:
    _git("add", *paths)
    if _git("diff", "--cached", "--quiet", check=False).returncode == 0:
        return
    _git("commit", "-q", "-m", message)
    for i in range(tries):
        if _git("push", "-q", "origin", "HEAD:main", check=False).returncode == 0:
            return
        _git("pull", "-q", "--rebase", "origin", "main", check=False)
        time.sleep(2 + i * 2)
    raise RuntimeError("Depoya gönderilemedi (git push başarısız)")


def send_and_wait(tur: str, payload: dict, wait_s: int = WAIT_S) -> dict:
    p = make_request(ROOT, tur, payload)
    rid = p.stem
    push_with_retry([str(p.relative_to(ROOT))], f"istek: {tur}")
    result = ROOT / "sonuclar" / f"{rid}.json"
    deadline = time.time() + wait_s
    while time.time() < deadline:
        time.sleep(POLL_S)
        _git("pull", "-q", "--rebase", "origin", "main", check=False)
        if result.exists():
            return json.loads(result.read_text(encoding="utf-8"))
    return {"id": rid, "tur": tur, "kod": 1,
            "sonuc": {"hata": f"{wait_s // 60} dakika içinde sonuç gelmedi; Bekçi gecikiyor olabilir. İstek kuyrukta duruyor."}}


def cmd_istek(args) -> int:
    payload = json.loads(args.json) if args.json else {}
    if args.dosya:
        payload["plan"] = json.loads(Path(args.dosya).read_text(encoding="utf-8"))
    res = send_and_wait(args.tur, payload, int(args.bekle))
    print(json.dumps(res, ensure_ascii=False, indent=2))
    return int(res.get("kod", 1))
