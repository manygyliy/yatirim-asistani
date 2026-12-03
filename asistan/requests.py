"""Bulut ajanlarının istekleri.

Ajanlar deftere doğrudan yazmaz: `istekler/` klasörüne bir JSON dosyası bırakır.
GitHub Actions'taki Bekçi bu dosyaları sırayla işler (fiyatı o anda kendisi çeker),
sonucu `sonuclar/<id>.json` dosyasına yazar ve isteği `istekler/islenmis/` altına taşır.
"""
from __future__ import annotations

import io
import json
import secrets
import tempfile
from contextlib import redirect_stdout
from datetime import datetime, timezone
from pathlib import Path

FORBIDDEN_KEYS = {"fiyat", "price", "fill_price", "raw_price"}


def make_request(root: Path, tur: str, payload: dict) -> Path:
    inbox = Path(root) / "istekler"
    inbox.mkdir(parents=True, exist_ok=True)
    rid = f"{datetime.now(timezone.utc).strftime('%Y%m%dT%H%M%S%f')}-{tur}-{secrets.token_hex(2)}"
    p = inbox / f"{rid}.json"
    p.write_text(json.dumps({"id": rid, "tur": tur, **payload}, ensure_ascii=False, indent=2), encoding="utf-8")
    return p


def _has_forbidden(req: dict) -> bool:
    """Bir istek fiyat taşıyamaz. Plan kurallarındaki 'seviye' tetik eşiğidir, işlem fiyatı değildir."""
    if FORBIDDEN_KEYS & set(req):
        return True
    plan = req.get("plan")
    rules = plan.get("kurallar", []) if isinstance(plan, dict) else []
    return any(isinstance(r, dict) and FORBIDDEN_KEYS & set(r) for r in rules or [])


def _argv(req: dict, tmpdir: Path) -> list[str]:
    t = req.get("tur")
    if t == "status":
        return ["status"]
    if t == "buy":
        a = ["buy", str(req["varlik"]), str(req["tutar"]), "--reason", str(req.get("gerekce", ""))]
        if req.get("zarar_kes") is not None:
            a += ["--stop", str(req["zarar_kes"])]
        if req.get("kar_al") is not None:
            a += ["--take", str(req["kar_al"])]
        return a
    if t == "sell":
        return ["sell", str(req["varlik"]), "--reason", str(req.get("gerekce", ""))]
    if t == "plan":
        f = tmpdir / "plan.json"
        f.write_text(json.dumps(req["plan"], ensure_ascii=False), encoding="utf-8")
        return ["plan-load", str(f)]
    if t == "log-run":
        a = ["log-run", str(req["tur_adi"])]
        if req.get("not"):
            a += ["--note", str(req["not"])]
        return a
    if t == "close-day":
        return ["close-day"]
    if t == "precheck":
        return ["hourly-precheck"]
    if t == "snapshot":
        v = req.get("varliklar")
        return ["snapshot"] + (["--varliklar", ",".join(v) if isinstance(v, list) else str(v)] if v else [])
    if t == "export":
        return ["export"] + (["--hafta", str(req["hafta"])] if req.get("hafta") else [])
    raise ValueError(f"Bilinmeyen istek türü: {t}")


def _run(req: dict) -> tuple[int, object]:
    from . import __main__ as cli

    if _has_forbidden(req):
        return 1, {"hata": "İstek fiyat içeremez; fiyatı program kaynaktan kendisi çeker"}
    with tempfile.TemporaryDirectory() as td:
        argv = _argv(req, Path(td))
        buf = io.StringIO()
        with redirect_stdout(buf):
            code = cli.main(argv)
    text = buf.getvalue()
    try:
        return code, json.loads(text)
    except json.JSONDecodeError:
        return code, {"cikti": text}


def process_requests(root: Path) -> list[str]:
    root = Path(root)
    inbox, outbox, done = root / "istekler", root / "sonuclar", root / "istekler" / "islenmis"
    if not inbox.exists():
        return []
    outbox.mkdir(parents=True, exist_ok=True)
    done.mkdir(parents=True, exist_ok=True)
    handled = []
    for p in sorted(inbox.glob("*.json")):
        rid = p.stem
        try:
            req = json.loads(p.read_text(encoding="utf-8"))
            code, res = _run(req)
            tur = req.get("tur")
        except Exception as e:  # bozuk dosya, eksik alan
            code, res, tur = 1, {"hata": f"{type(e).__name__}: {e}"}, None
        (outbox / f"{rid}.json").write_text(json.dumps(
            {"id": rid, "tur": tur, "kod": code, "sonuc": res, "islendi": datetime.now(timezone.utc).isoformat()},
            ensure_ascii=False, indent=2), encoding="utf-8")
        p.rename(done / p.name)
        handled.append(rid)
    return handled
