from __future__ import annotations

import base64
import hashlib
import hmac
import os
import secrets
import time
import urllib.parse
import uuid
from typing import Optional

import httpx
from fastapi import HTTPException, Request

from app.db import ensure_column, get_conn

SESSION_COOKIE_NAME = "avianlens_session"
SESSION_TTL_SEC = 60 * 60 * 24 * 30  # 30 days
ALLOWED_REDIRECT_SCHEMES = {"avianlens"}

# Short-lived in-memory OAuth CSRF state store: state -> {platform, redirect_scheme, created_at}
_OAUTH_STATES: dict[str, dict] = {}


def _is_claim_true(val: object) -> bool:
    if isinstance(val, bool):
        return val
    if isinstance(val, str):
        return val.strip().lower() in ("true", "1")
    return False


def _purge_expired_oauth_states(now: Optional[float] = None) -> None:
    ts = now if now is not None else time.time()
    for k in [k for k, v in _OAUTH_STATES.items() if ts - v.get("created_at", 0) > 600]:
        _OAUTH_STATES.pop(k, None)


def get_google_client_id() -> str:
    return os.getenv("GOOGLE_CLIENT_ID", "").strip()


def get_google_client_secret() -> str:
    return os.getenv("GOOGLE_CLIENT_SECRET", "").strip()


def get_apple_client_ids() -> list[str]:
    """Allowed Apple audience IDs (native iOS Bundle ID + optional Apple Web Service ID)."""
    ids = [
        os.getenv("APPLE_BUNDLE_ID", "com.nathangillespie.avianlens.s3").strip(),
        os.getenv("APPLE_WEB_SERVICE_ID", "").strip(),
    ]
    return [x for x in ids if x]


def is_apple_web_sso_configured() -> bool:
    return bool(os.getenv("APPLE_WEB_SERVICE_ID", "").strip())


def _resolve_auth_base_url(request: Request) -> str:
    for env_key in ("AUTH_REDIRECT_BASE_URL", "PUBLIC_BASE_URL", "RENDER_EXTERNAL_URL"):
        val = os.getenv(env_key, "").strip().rstrip("/")
        if val:
            return val
    base = str(request.base_url).rstrip("/")
    proto = (request.headers.get("x-forwarded-proto") or "").split(",")[0].strip().lower()
    if base.startswith("http://") and (proto == "https" or ".onrender.com" in base):
        base = "https://" + base[len("http://"):]
    return base


def init_auth_tables() -> None:
    with get_conn() as conn:
        conn.executescript(
            """
            CREATE TABLE IF NOT EXISTS users (
                id TEXT PRIMARY KEY,
                email TEXT UNIQUE NOT NULL,
                display_name TEXT NOT NULL DEFAULT '',
                avatar_url TEXT NOT NULL DEFAULT '',
                password_hash TEXT NOT NULL DEFAULT '',
                google_sub TEXT UNIQUE,
                apple_sub TEXT UNIQUE,
                auth_provider TEXT NOT NULL DEFAULT 'email',
                created_at INTEGER NOT NULL,
                last_login INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS user_sessions (
                token_hash TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                device_label TEXT NOT NULL DEFAULT 'web',
                created_at INTEGER NOT NULL,
                expires_at INTEGER NOT NULL,
                FOREIGN KEY(user_id) REFERENCES users(id) ON DELETE CASCADE
            );
            CREATE INDEX IF NOT EXISTS idx_sessions_user ON user_sessions(user_id);
            """
        )
        ensure_column(conn, "users", "apple_sub", "TEXT")


def hash_password(password: str) -> str:
    salt = secrets.token_bytes(16)
    dk = hashlib.scrypt(password.encode("utf-8"), salt=salt, n=16384, r=8, p=1, dklen=32)
    return base64.b64encode(salt).decode("ascii") + "$" + base64.b64encode(dk).decode("ascii")


def verify_password(password: str, stored_hash: str) -> bool:
    if "$" not in stored_hash:
        return False
    salt_b64, dk_b64 = stored_hash.split("$", 1)
    try:
        salt = base64.b64decode(salt_b64.encode("ascii"))
        expected = base64.b64decode(dk_b64.encode("ascii"))
    except Exception:
        return False
    actual = hashlib.scrypt(password.encode("utf-8"), salt=salt, n=16384, r=8, p=1, dklen=32)
    return hmac.compare_digest(actual, expected)


def _hash_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def create_session(user_id: str, device_label: str = "web") -> str:
    raw = secrets.token_urlsafe(32)
    now = int(time.time())
    with get_conn() as conn:
        conn.execute(
            "INSERT INTO user_sessions(token_hash, user_id, device_label, created_at, expires_at) VALUES (?, ?, ?, ?, ?)",
            (_hash_token(raw), user_id, device_label[:64], now, now + SESSION_TTL_SEC),
        )
    return raw


def revoke_session(raw_token: str) -> None:
    if not raw_token:
        return
    with get_conn() as conn:
        conn.execute("DELETE FROM user_sessions WHERE token_hash=?", (_hash_token(raw_token),))


def _serialize_user(row) -> dict:
    return {
        "id": row["id"],
        "email": row["email"],
        "display_name": row["display_name"] or row["email"].split("@")[0],
        "avatar_url": row["avatar_url"] or "",
        "auth_provider": row["auth_provider"] or "email",
        "created_at": row["created_at"],
        "last_login": row["last_login"],
    }


def extract_session_token(request: Request) -> str:
    auth_hdr = (request.headers.get("authorization") or "").strip()
    if auth_hdr.lower().startswith("bearer "):
        return auth_hdr[7:].strip()
    cookie_val = (request.cookies.get(SESSION_COOKIE_NAME) or "").strip()
    return cookie_val


def get_current_user(request: Request) -> Optional[dict]:
    token = extract_session_token(request)
    if not token:
        return None
    now = int(time.time())
    with get_conn() as conn:
        row = conn.execute(
            """
            SELECT u.* FROM user_sessions s
            JOIN users u ON u.id = s.user_id
            WHERE s.token_hash = ? AND s.expires_at > ?
            """,
            (_hash_token(token), now),
        ).fetchone()
    return _serialize_user(row) if row else None


def signup_with_email(email: str, password: str, display_name: str = "", device_label: str = "web") -> tuple[dict, str]:
    clean_email = email.strip().lower()
    if "@" not in clean_email or "." not in clean_email.split("@")[-1]:
        raise HTTPException(status_code=400, detail="Please enter a valid email address.")
    if len(password) < 8:
        raise HTTPException(status_code=400, detail="Password must be at least 8 characters.")

    now = int(time.time())
    uid = f"usr-{uuid.uuid4().hex[:12]}"
    name = display_name.strip() or clean_email.split("@")[0].title()
    pw_hash = hash_password(password)

    with get_conn() as conn:
        existing = conn.execute("SELECT id FROM users WHERE email=?", (clean_email,)).fetchone()
        if existing:
            raise HTTPException(status_code=409, detail="An account with this email already exists. Please sign in.")
        conn.execute(
            """
            INSERT INTO users(id, email, display_name, avatar_url, password_hash, google_sub, auth_provider, created_at, last_login)
            VALUES (?, ?, ?, '', ?, NULL, 'email', ?, ?)
            """,
            (uid, clean_email, name, pw_hash, now, now),
        )
        row = conn.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()

    token = create_session(uid, device_label=device_label)
    return _serialize_user(row), token


def login_with_email(email: str, password: str, device_label: str = "web") -> tuple[dict, str]:
    clean_email = email.strip().lower()
    now = int(time.time())
    with get_conn() as conn:
        row = conn.execute("SELECT * FROM users WHERE email=?", (clean_email,)).fetchone()
        if not row:
            raise HTTPException(status_code=401, detail="Invalid email or password.")
        if not row["password_hash"]:
            raise HTTPException(
                status_code=401,
                detail="This account uses Google Sign-In. Tap 'Continue with Google' instead.",
            )
        if not verify_password(password, row["password_hash"]):
            raise HTTPException(status_code=401, detail="Invalid email or password.")
        conn.execute("UPDATE users SET last_login=? WHERE id=?", (now, row["id"]))
        updated = conn.execute("SELECT * FROM users WHERE id=?", (row["id"],)).fetchone()

    token = create_session(updated["id"], device_label=device_label)
    return _serialize_user(updated), token


def upsert_google_user(
    google_sub: str,
    email: str,
    display_name: str,
    avatar_url: str = "",
    device_label: str = "google_sso",
    email_verified: bool = False,
) -> tuple[dict, str]:
    clean_email = email.strip().lower()
    now = int(time.time())
    with get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE google_sub=?",
            (google_sub,),
        ).fetchone()
        if not row:
            existing_by_email = conn.execute(
                "SELECT * FROM users WHERE email=?",
                (clean_email,),
            ).fetchone()
            if existing_by_email:
                if not email_verified:
                    raise HTTPException(
                        status_code=403,
                        detail="Cannot link an unverified Google email to an existing account.",
                    )
                row = existing_by_email

        if row:
            conn.execute(
                """
                UPDATE users
                SET google_sub=?, display_name=COALESCE(NULLIF(?, ''), display_name),
                    avatar_url=COALESCE(NULLIF(?, ''), avatar_url),
                    auth_provider='google', last_login=?
                WHERE id=?
                """,
                (google_sub, display_name.strip(), avatar_url.strip(), now, row["id"]),
            )
            uid = row["id"]
        else:
            uid = f"usr-{uuid.uuid4().hex[:12]}"
            conn.execute(
                """
                INSERT INTO users(id, email, display_name, avatar_url, password_hash, google_sub, auth_provider, created_at, last_login)
                VALUES (?, ?, ?, ?, '', ?, 'google', ?, ?)
                """,
                (uid, clean_email, display_name.strip() or clean_email.split("@")[0], avatar_url.strip(), google_sub, now, now),
            )
        final_row = conn.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()

    token = create_session(uid, device_label=device_label)
    return _serialize_user(final_row), token


def is_google_sso_configured() -> bool:
    return bool(get_google_client_id() and get_google_client_secret())


def build_google_authorize_url(request: Request, platform: str = "web", redirect_scheme: str = "avianlens") -> str:
    scheme = (redirect_scheme or "").strip().lower()
    if scheme not in ALLOWED_REDIRECT_SCHEMES:
        raise HTTPException(
            status_code=400,
            detail=f"Invalid redirect_scheme '{redirect_scheme}'. Allowed schemes: {sorted(ALLOWED_REDIRECT_SCHEMES)}.",
        )

    client_id = get_google_client_id()
    if not is_google_sso_configured():
        raise HTTPException(
            status_code=503,
            detail="Google SSO is not configured on this server yet. Set GOOGLE_CLIENT_ID and GOOGLE_CLIENT_SECRET in environment variables.",
        )

    # Purge expired states (>10 min)
    now = time.time()
    _purge_expired_oauth_states(now)

    state = secrets.token_urlsafe(24)
    base = _resolve_auth_base_url(request)
    callback_url = f"{base}/api/v1/auth/google/callback"
    _OAUTH_STATES[state] = {
        "provider": "google",
        "platform": platform,
        "redirect_scheme": scheme,
        "callback_url": callback_url,
        "created_at": now,
    }

    params = urllib.parse.urlencode(
        {
            "client_id": client_id,
            "redirect_uri": callback_url,
            "response_type": "code",
            "scope": "openid email profile",
            "state": state,
            "prompt": "select_account",
            "access_type": "online",
        }
    )
    return f"https://accounts.google.com/o/oauth2/v2/auth?{params}"


async def complete_google_oauth_callback(code: str, state: str) -> tuple[dict, str, dict]:
    meta = _OAUTH_STATES.pop(state, None)
    if not meta:
        raise HTTPException(status_code=400, detail="Invalid or expired Google sign-in state. Please try again.")

    async with httpx.AsyncClient(timeout=12.0) as client:
        token_resp = await client.post(
            "https://oauth2.googleapis.com/token",
            data={
                "code": code,
                "client_id": get_google_client_id(),
                "client_secret": get_google_client_secret(),
                "redirect_uri": meta["callback_url"],
                "grant_type": "authorization_code",
            },
        )
        if token_resp.status_code != 200:
            raise HTTPException(status_code=502, detail=f"Google token exchange failed ({token_resp.status_code}).")
        access_token = token_resp.json().get("access_token", "")
        if not access_token:
            raise HTTPException(status_code=502, detail="Google did not return an access token.")

        info_resp = await client.get(
            "https://openidconnect.googleapis.com/v1/userinfo",
            headers={"Authorization": f"Bearer {access_token}"},
        )
        if info_resp.status_code != 200:
            raise HTTPException(status_code=502, detail="Failed to fetch Google user profile.")
        info = info_resp.json()

    sub = str(info.get("sub", "")).strip()
    email = str(info.get("email", "")).strip()
    email_verified = _is_claim_true(info.get("email_verified"))
    name = str(info.get("name", "")).strip()
    picture = str(info.get("picture", "")).strip()
    if not sub or not email:
        raise HTTPException(status_code=400, detail="Google account did not share an email address.")

    user, session_token = upsert_google_user(
        google_sub=sub,
        email=email,
        display_name=name,
        avatar_url=picture,
        device_label=f"google_{meta['platform']}",
        email_verified=email_verified,
    )
    return user, session_token, meta


async def verify_google_id_token(id_token: str, device_label: str = "ios_google_sso") -> tuple[dict, str]:
    if not id_token.strip():
        raise HTTPException(status_code=400, detail="Missing Google ID token.")
    async with httpx.AsyncClient(timeout=10.0) as client:
        resp = await client.get("https://oauth2.googleapis.com/tokeninfo", params={"id_token": id_token.strip()})
        if resp.status_code != 200:
            raise HTTPException(status_code=401, detail="Invalid Google ID token.")
        info = resp.json()
    client_id = get_google_client_id()
    if client_id and info.get("aud") != client_id:
        raise HTTPException(status_code=401, detail="Google token audience mismatch.")
    sub = str(info.get("sub", "")).strip()
    email = str(info.get("email", "")).strip()
    email_verified = _is_claim_true(info.get("email_verified"))
    name = str(info.get("name", "")).strip()
    picture = str(info.get("picture", "")).strip()
    if not sub or not email:
        raise HTTPException(status_code=400, detail="Google ID token missing sub/email.")
    return upsert_google_user(
        sub,
        email,
        name,
        picture,
        device_label=device_label,
        email_verified=email_verified,
    )


def upsert_apple_user(
    apple_sub: str,
    email: str = "",
    display_name: str = "",
    device_label: str = "ios_apple_sso",
    email_verified: bool = False,
) -> tuple[dict, str]:
    clean_email = email.strip().lower() if email else f"apple-{apple_sub[:12]}@privaterelay.appleid.com"
    now = int(time.time())
    with get_conn() as conn:
        row = conn.execute(
            "SELECT * FROM users WHERE apple_sub=?",
            (apple_sub,),
        ).fetchone()
        if not row and email:
            existing_by_email = conn.execute(
                "SELECT * FROM users WHERE email=?",
                (clean_email,),
            ).fetchone()
            if existing_by_email:
                if not email_verified:
                    raise HTTPException(
                        status_code=403,
                        detail="Cannot link an unverified Apple email to an existing account.",
                    )
                row = existing_by_email

        if row:
            conn.execute(
                """
                UPDATE users
                SET apple_sub=?,
                    display_name=COALESCE(NULLIF(?, ''), display_name),
                    auth_provider='apple',
                    last_login=?
                WHERE id=?
                """,
                (apple_sub, display_name.strip(), now, row["id"]),
            )
            uid = row["id"]
        else:
            uid = f"usr-{uuid.uuid4().hex[:12]}"
            fallback_name = display_name.strip() or clean_email.split("@")[0].title()
            conn.execute(
                """
                INSERT INTO users(id, email, display_name, avatar_url, password_hash, google_sub, apple_sub, auth_provider, created_at, last_login)
                VALUES (?, ?, ?, '', '', NULL, ?, 'apple', ?, ?)
                """,
                (uid, clean_email, fallback_name, apple_sub, now, now),
            )
        final_row = conn.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()

    token = create_session(uid, device_label=device_label)
    return _serialize_user(final_row), token


async def verify_apple_identity_token(
    identity_token: str,
    full_name: str = "",
    email_hint: str = "",
    device_label: str = "ios_apple_sso",
) -> tuple[dict, str]:
    """Cryptographically verifies an Apple Sign-In identityToken JWT against Apple's public JWKS."""
    if not identity_token.strip():
        raise HTTPException(status_code=400, detail="Missing Apple identity token.")

    try:
        import jwt
        from jwt.algorithms import RSAAlgorithm

        header = jwt.get_unverified_header(identity_token)
        kid = header.get("kid")
        if not kid:
            raise HTTPException(status_code=401, detail="Apple identity token missing key ID.")

        async with httpx.AsyncClient(timeout=10.0) as client:
            jwks_resp = await client.get("https://appleid.apple.com/auth/keys")
            if jwks_resp.status_code != 200:
                raise HTTPException(status_code=502, detail="Unable to fetch Apple JWKS keys.")
            keys = jwks_resp.json().get("keys", [])

        jwk = next((k for k in keys if k.get("kid") == kid), None)
        if not jwk:
            raise HTTPException(status_code=401, detail="Matching Apple signing key not found.")

        public_key = RSAAlgorithm.from_jwk(jwk)
        allowed_auds = get_apple_client_ids()
        claims = jwt.decode(
            identity_token,
            key=public_key,
            algorithms=["RS256"],
            issuer="https://appleid.apple.com",
            audience=allowed_auds,
            options={"verify_aud": bool(allowed_auds)},
        )
    except HTTPException:
        raise
    except Exception as exc:
        raise HTTPException(status_code=401, detail=f"Apple token verification failed: {exc}")

    sub = str(claims.get("sub", "")).strip()
    # Never trust client-supplied email_hint for account lookup or linking; use only verified JWT claims.
    token_email = str(claims.get("email", "") or "").strip()
    token_email_verified = bool(token_email) and _is_claim_true(claims.get("email_verified"))
    if not sub:
        raise HTTPException(status_code=400, detail="Apple token missing subject identifier.")
    return upsert_apple_user(
        apple_sub=sub,
        email=token_email,
        display_name=full_name,
        device_label=device_label,
        email_verified=token_email_verified,
    )


def build_apple_web_authorize_url(request: Request) -> str:
    service_id = os.getenv("APPLE_WEB_SERVICE_ID", "").strip()
    if not service_id:
        raise HTTPException(
            status_code=503,
            detail="Sign in with Apple on Web requires APPLE_WEB_SERVICE_ID (native iPhone Sign in with Apple works immediately!).",
        )
    now = time.time()
    _purge_expired_oauth_states(now)
    state = secrets.token_urlsafe(24)
    base = _resolve_auth_base_url(request)
    callback_url = f"{base}/api/v1/auth/apple/callback"
    _OAUTH_STATES[state] = {
        "provider": "apple",
        "platform": "web",
        "callback_url": callback_url,
        "created_at": now,
    }
    params = urllib.parse.urlencode(
        {
            "client_id": service_id,
            "redirect_uri": callback_url,
            "response_type": "code id_token",
            "response_mode": "form_post",
            "scope": "name email",
            "state": state,
        }
    )
    return f"https://appleid.apple.com/auth/authorize?{params}"


def consume_apple_oauth_state(state: str) -> dict:
    """Validates and consumes a single-use OAuth CSRF state for Apple Web callback."""
    clean_state = (state or "").strip()
    _purge_expired_oauth_states()
    meta = _OAUTH_STATES.pop(clean_state, None) if clean_state else None
    if not meta or meta.get("provider") != "apple":
        raise HTTPException(
            status_code=400,
            detail="Invalid or expired Apple sign-in state. Please try again.",
        )
    return meta
