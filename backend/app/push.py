from __future__ import annotations

import os
import time
from typing import Optional

import httpx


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

    now = int(time.time())
    return jwt.encode(
        {"iss": cfg["team_id"], "iat": now},
        cfg["private_key"],
        algorithm="ES256",
        headers={"alg": "ES256", "kid": cfg["key_id"]},
    )


async def send_apns_push(
    device_token: str,
    title: str,
    body: str,
    apns_env: str = "production",
    custom_data: Optional[dict] = None,
) -> tuple[bool, str]:
    """Sends a native Apple Push Notification (HTTP/2 + ES256 JWT) to an iPhone device token."""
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
        async with httpx.AsyncClient(http2=True, timeout=10.0) as client:
            resp = await client.post(url, json=payload, headers=headers)
            if resp.status_code == 200:
                return True, "sent"
            return False, f"APNs HTTP {resp.status_code}: {resp.text[:160]}"
    except Exception as exc:
        return False, f"APNs transport error: {exc}"
