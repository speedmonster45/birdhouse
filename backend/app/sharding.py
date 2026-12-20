"""On-demand tenant/device database shard router for AvianLens S3.

Starts on a single primary database (SQLite WAL or PostgreSQL via DATABASE_URL) with
zero overhead, and scales horizontally when you spin up additional Postgres shards by
setting DATABASE_SHARD_URLS (e.g. `shard-us-east=postgresql://...,shard-us-west=postgresql://...`).
"""
from __future__ import annotations

import hashlib
import os
import time
from dataclasses import dataclass
from typing import Dict, List, Optional


@dataclass(frozen=True)
class ShardInfo:
    shard_id: str
    region: str
    dsn_env_var: str
    configured: bool
    status: str = "active"


class ShardRouter:
    """Deterministic Rendezvous (HRW) hash router for spinning up DB shards cleanly."""

    def __init__(self) -> None:
        self._shards: Dict[str, str] = {}
        self.reload_from_env()

    def reload_from_env(self) -> None:
        self._shards.clear()
        raw = os.getenv("DATABASE_SHARD_URLS", "").strip()
        if raw:
            for item in raw.split(","):
                if "=" in item:
                    sid, dsn = item.split("=", 1)
                    sid = sid.strip()
                    dsn = dsn.strip()
                    if sid and dsn:
                        self._shards[sid] = dsn
        if not self._shards:
            primary = os.getenv("DATABASE_URL", "").strip() or "sqlite:///./data/feeder.db"
            self._shards["shard-primary"] = primary

    def register_shard(self, shard_id: str, dsn: str) -> None:
        self._shards[shard_id.strip()] = dsn.strip()

    def route_key(self, tenant_key: str) -> str:
        """Selects shard via Highest Random Weight (HRW) hashing so adding a new shard
        only remaps ~1/N keys instead of reshuffling the entire fleet."""
        if len(self._shards) == 1:
            return next(iter(self._shards.keys()))
        best_shard = ""
        best_score = -1
        for sid in sorted(self._shards.keys()):
            digest = hashlib.sha256(f"{tenant_key}:{sid}".encode("utf-8")).digest()
            score = int.from_bytes(digest[:8], "big")
            if score > best_score:
                best_score = score
                best_shard = sid
        return best_shard

    def dsn_for_tenant(self, tenant_key: str) -> str:
        return self._shards[self.route_key(tenant_key)]

    def status_report(self) -> dict:
        return {
            "sharding_mode": "multi_shard_hrw" if len(self._shards) > 1 else "single_primary",
            "shard_count": len(self._shards),
            "shards": [
                {
                    "shard_id": sid,
                    "engine": "postgresql" if dsn.startswith(("postgres://", "postgresql://")) else "sqlite_wal",
                    "status": "active",
                }
                for sid, dsn in sorted(self._shards.items())
            ],
            "checked_at": int(time.time()),
        }


shard_router = ShardRouter()
