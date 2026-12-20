from __future__ import annotations

import hashlib
import os
import time
from typing import Optional

import httpx

APNS_JWT_TTL_SEC = 45 * 60  # Refresh every 45 min (Apple allows up to 60 min)
_APNS_JWT_CACHE: dict[str, object] = {"cache_key": "", "token": "", "issued_at": 0.0}
_APNS_HTTP_CLIENT: Optional[httpx.AsyncClient] = None


def _get_apns_config() -> dict:
    raw_key = os.getenv("APNS_PRIVATE_KEY", "").strip()
    # Support escaped newlines (\n) in Render / CI env vars
    if "\\n" in raw_key and "\n" not in raw_key:
        raw_key = raw_key.replace("\\n", "\n")
    key_path = os.getenv("APNS_PRIVATE_KEY_PATH", "").strip()
    if not raw_key and key_path and os.path.exists(key_path):
        with open(key_path, "r", encoding="utf-8") as f:
            raw_key = f.read()
    return {
        "key_id": os.getenv("APNS_KEY_ID", "").strip(),
        "team_id": os.getenv("APNS_TEAM_ID", "").strip(),
        "bundle_id": os.getenv("APNS_BUNDLE_ID", "com.nathangillespie.avianlens.s3").strip(),
        "private_key": raw_key,
    }


def is_apns_configured() -> bool:
    cfg = _get_apns_config()
    return bool(cfg["key_id"] and cfg["team_id"] and cfg["bundle_id"] and cfg["private_key"])


def _build_apns_jwt(cfg: dict) -> str:
    import jwt

    now = time.time()
    key_digest = hashlib.sha256(cfg["private_key"].encode("utf-8")).hexdigest()[:16]
    cache_key = f"{cfg['team_id']}:{cfg['key_id']}:{key_digest}"
    if (
        _APNS_JWT_CACHE["cache_key"] == cache_key
        and _APNS_JWT_CACHE["token"]
        and (now - float(_APNS_JWT_CACHE["issued_at"])) < APNS_JWT_TTL_SEC
    ):
        return str(_APNS_JWT_CACHE["token"])

    token = jwt.encode(
        {"iss": cfg["team_id"], "iat": int(now)},
        cfg["private_key"],
        algorithm="ES256",
        headers={"alg": "ES256", "kid": cfg["key_id"]},
    )
    if isinstance(token, bytes):
        token = token.decode("ascii")
    _APNS_JWT_CACHE["cache_key"] = cache_key
    _APNS_JWT_CACHE["token"] = token
    _APNS_JWT_CACHE["issued_at"] = now
    return token


def _get_apns_client() -> httpx.AsyncClient:
    global _APNS_HTTP_CLIENT
    if _APNS_HTTP_CLIENT is None or _APNS_HTTP_CLIENT.is_closed:
        _APNS_HTTP_CLIENT = httpx.AsyncClient(http2=True, timeout=10.0)
    return _APNS_HTTP_CLIENT


async def close_apns_client() -> None:
    global _APNS_HTTP_CLIENT
    if _APNS_HTTP_CLIENT is not None and not _APNS_HTTP_CLIENT.is_closed:
        await _APNS_HTTP_CLIENT.aclose()
    _APNS_HTTP_CLIENT = None


async def send_apns_push(
    device_token: str,
    title: str,
    body: str,
    apns_env: str = "production",
    custom_data: Optional[dict] = None,
) -> tuple[bool, str]:
    """Sends a native Apple Push Notification (HTTP/2 + cached ES256 JWT) to an iPhone device token."""
    cfg = _get_apns_config()
    if not is_apns_configured():
        return False, "APNs credentials not configured (set APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY)."

    try:
        auth_jwt = _build_apns_jwt(cfg)
    except Exception as exc:
        return False, f"APNs JWT signing error: {exc}"

    host = (
        "https://api.sandbox.push.apple.com"
        if apns_env == "development"
        else "https://api.push.apple.com"
    )
    url = f"{host}/3/device/{device_token.strip()}"
    payload: dict = {
        "aps": {
            "alert": {"title": title, "body": body},
            "sound": "default",
            "mutable-content": 1,
        }
    }
    if custom_data:
        payload.update(custom_data)

    headers = {
        "authorization": f"bearer {auth_jwt}",
        "apns-topic": cfg["bundle_id"],
        "apns-push-type": "alert",
        "apns-priority": "10",
    }

    try:
        client = _get_apns_client()
        resp = await client.post(url, json=payload, headers=headers)
        if resp.status_code == 200:
            return True, "sent"
        return False, f"APNs HTTP {resp.status_code}: {resp.text[:160]}"
    except Exception as exc:
        return False, f"APNs transport error: {exc}"
