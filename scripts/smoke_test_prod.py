#!/usr/bin/env python3
"""Non-destructive end-to-end smoke test for AvianLens S3 backend (local or live Render).

Verifies:
1. GET /health returns 200
2. GET /setup does NOT leak FEEDER_API_KEY
3. POST /api/v1/push/test rejects unauthenticated requests (401/403)
4. GET /api/v1/experiments?visitor_id=... is deterministic across repeated calls
5. Full App Store Guideline 5.1.1(v) lifecycle:
   POST /api/v1/auth/signup -> GET /api/v1/auth/me -> POST /api/v1/user/life-list
   -> DELETE /api/v1/user/life-list/{id} -> GET /api/v1/user/export
   -> DELETE /api/v1/user/account (must return 200, not 500!)
   -> GET /api/v1/auth/me (must return 401 after deletion)
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import urllib.error
import urllib.request
import uuid


def http_req(
    base_url: str,
    method: str,
    path: str,
    body: dict | None = None,
    headers: dict[str, str] | None = None,
) -> tuple[int, str]:
    url = base_url.rstrip("/") + path
    req_headers = {"Accept": "application/json"}
    data = None
    if body is not None:
        data = json.dumps(body).encode("utf-8")
        req_headers["Content-Type"] = "application/json"
    if headers:
        req_headers.update(headers)
    req = urllib.request.Request(url, data=data, headers=req_headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as resp:
            return resp.status, resp.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as err:
        return err.code, err.read().decode("utf-8", "replace")


def check(cond: bool, msg: str) -> None:
    if not cond:
        print(f"FAIL: {msg}", file=sys.stderr)
        sys.exit(1)
    print(f"PASS: {msg}")


def main() -> int:
    parser = argparse.ArgumentParser(description="AvianLens S3 backend smoke test")
    parser.add_argument(
        "--base-url",
        default="http://127.0.0.1:8000",
        help="Backend base URL (e.g. https://avianlens-prod.onrender.com)",
    )
    parser.add_argument(
        "--leaked-key-check",
        default="dev-feeder-key",
        help="Secret string that must NOT appear in /setup HTML",
    )
    args = parser.parse_args()
    base = args.base_url.rstrip("/")
    print(f"Running AvianLens S3 smoke test against {base} ...")

    # 1. Health
    code, text = http_req(base, "GET", "/health")
    check(code == 200, f"GET /health -> {code}")

    # 2. /setup must not leak API key (neither default nor any custom prod value="..." on id="key")
    code, html = http_req(base, "GET", "/setup")
    check(code == 200, f"GET /setup -> {code}")
    key_input_val = re.search(r'<input[^>]*id=["\']key["\'][^>]*value=["\']([^"\']+)["\']', html, re.I)
    check(
        key_input_val is None and args.leaked_key_check not in html,
        "GET /setup does not expose FEEDER_API_KEY in HTML",
    )

    # 3. Unauthenticated /api/v1/push/test must be rejected
    code, _ = http_req(base, "POST", "/api/v1/push/test", {"species": "Test Bird"})
    check(code in (401, 403), f"Unauthenticated POST /api/v1/push/test rejected -> {code}")

    # 4. Deterministic experiments via ?visitor_id=
    vid = f"smoke-{uuid.uuid4().hex[:10]}"
    c1, t1 = http_req(base, "GET", f"/api/v1/experiments?visitor_id={vid}")
    c2, t2 = http_req(base, "GET", f"/api/v1/experiments?visitor_id={vid}")
    check(c1 == 200 and c2 == 200, f"GET /api/v1/experiments -> {c1}, {c2}")
    d1, d2 = json.loads(t1), json.loads(t2)
    check(d1.get("visitor_id") == vid and d2.get("visitor_id") == vid, "experiments honors ?visitor_id=")
    check(d1.get("variants") == d2.get("variants"), "experiments variants deterministic for same visitor_id")

    # 5. Full App Store Account Signup -> Sync -> Export -> Permanent Delete lifecycle
    email = f"smoke-{uuid.uuid4().hex[:10]}@example.com"
    password = f"SmokeTest!{uuid.uuid4().hex[:8]}"
    code, text = http_req(
        base,
        "POST",
        "/api/v1/auth/signup",
        {"email": email, "password": password, "display_name": "Smoke Tester"},
    )
    check(code in (200, 201), f"POST /api/v1/auth/signup -> {code}: {text[:120]}")
    signup = json.loads(text)
    token = signup.get("token") or signup.get("access_token") or ""
    check(bool(token), "Signup returned auth token")
    auth_hdr = {"Authorization": f"Bearer {token}"}

    code, text = http_req(base, "GET", "/api/v1/auth/me", headers=auth_hdr)
    check(code == 200 and json.loads(text).get("authenticated") is True, f"GET /api/v1/auth/me authenticated -> {code}")

    entry_id = f"smoke-entry-{uuid.uuid4().hex[:8]}"
    code, text = http_req(
        base,
        "POST",
        "/api/v1/user/life-list",
        {
            "entries": [
                {
                    "id": entry_id,
                    "species": "Northern Cardinal",
                    "media_type": "audio",
                    "confidence": 0.71,
                    "favorite": True,
                }
            ]
        },
        headers=auth_hdr,
    )
    check(code == 200, f"POST /api/v1/user/life-list -> {code}: {text[:120]}")

    code, text = http_req(base, "DELETE", f"/api/v1/user/life-list/{entry_id}", headers=auth_hdr)
    check(code == 200, f"DELETE /api/v1/user/life-list/{entry_id} -> {code}")

    code, _ = http_req(base, "GET", "/api/v1/user/export", headers=auth_hdr)
    check(code == 200, f"GET /api/v1/user/export -> {code}")

    code, text = http_req(base, "DELETE", "/api/v1/user/account", headers=auth_hdr)
    check(code == 200, f"DELETE /api/v1/user/account (Guideline 5.1.1(v)) -> {code}: {text[:120]}")

    code, text = http_req(base, "GET", "/api/v1/auth/me", headers=auth_hdr)
    me_after = json.loads(text) if code == 200 else {}
    check(
        code == 401 or (code == 200 and me_after.get("authenticated") is False and me_after.get("user") is None),
        f"GET /api/v1/auth/me unauthenticated after account deletion -> {code} {text[:80]}",
    )
    code, _ = http_req(base, "GET", "/api/v1/user/export", headers=auth_hdr)
    check(code == 401, f"GET /api/v1/user/export rejected after account deletion -> {code}")

    print("\nALL SMOKE TESTS PASSED!")
    return 0


if __name__ == "__main__":
    sys.exit(main())
