"""Cryptographically paired peers (internet P2P / Wireweave).

A display name alone is never identity. Records are keyed by a fingerprint or
public-key identifier issued by the pairing transport; until a transport
registers such a record, no device can be auto-accepted as paired.
"""

from __future__ import annotations

import json
import os
import time
from pathlib import Path


class PairedStore:
    def __init__(self, path: Path):
        self.path = Path(path)

    def load(self) -> list[dict]:
        try:
            data = json.loads(self.path.read_text(encoding="utf-8"))
        except (FileNotFoundError, ValueError, OSError):
            return []
        if not isinstance(data, list):
            return []
        out = []
        for item in data:
            if (isinstance(item, dict) and isinstance(item.get("id"), str)
                    and item["id"] and isinstance(item.get("name"), str)):
                out.append(item)
        return out

    def save(self, records: list[dict]) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
        tmp = self.path.with_name(self.path.name + ".tmp")
        tmp.write_text(json.dumps(records, ensure_ascii=False, indent=2) + "\n",
                       encoding="utf-8")
        try:
            os.chmod(tmp, 0o600)
        except OSError:
            pass
        os.replace(tmp, self.path)

    def list(self) -> list[dict]:
        return self.load()

    def add(self, record: dict) -> dict:
        if not isinstance(record, dict):
            raise ValueError("paired device must be an object")
        ident = record.get("id")
        fingerprint = record.get("fingerprint")
        if not isinstance(ident, str) or not ident.strip():
            raise ValueError("paired device needs an id")
        if not isinstance(fingerprint, str) or not fingerprint.strip():
            raise ValueError("paired device needs a cryptographic fingerprint")
        if not isinstance(record.get("name"), str) or not record["name"].strip():
            raise ValueError("paired device needs a name")
        clean = {
            "id": ident.strip()[:256],
            "name": record["name"].strip()[:120],
            "fingerprint": fingerprint.strip()[:256],
            "protocol": str(record.get("protocol") or "wireweave")[:40],
            "paired_at": float(record.get("paired_at") or time.time()),
        }
        if record.get("last_seen") is not None:
            try:
                clean["last_seen"] = float(record["last_seen"])
            except (TypeError, ValueError):
                pass
        records = [r for r in self.load() if r.get("id") != clean["id"]]
        records.append(clean)
        self.save(records)
        return clean

    def update_last_seen(self, ident: str, when: float | None = None) -> bool:
        records = self.load()
        for r in records:
            if r.get("id") == ident:
                r["last_seen"] = float(when if when is not None else time.time())
                self.save(records)
                return True
        return False

    def revoke(self, ident: str) -> bool:
        records = self.load()
        kept = [r for r in records if r.get("id") != ident]
        if len(kept) == len(records):
            return False
        self.save(kept)
        return True

    def find_by_fingerprint(self, fingerprint: str | None) -> dict | None:
        if not fingerprint:
            return None
        for r in self.load():
            if r.get("fingerprint") == fingerprint:
                return r
        return None
