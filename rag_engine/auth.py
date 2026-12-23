"""Authentification locale (SQLite + PBKDF2 + JWT HS256) et vérification Google Sign-In."""

import base64
import hashlib
import hmac
import json
import os
import re
import secrets
import sqlite3
import time
from datetime import date, datetime, timezone
from pathlib import Path

import httpx

from .config import BASE_DIR

DB_PATH = Path(os.getenv("AUTH_DB_PATH", str(BASE_DIR / "users.db")))
SECRET_PATH = BASE_DIR / ".auth_secret"
EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")


def _get_secret() -> bytes:
    env_secret = os.getenv("AUTH_SECRET")
    if env_secret:
        return env_secret.encode("utf-8")
    if SECRET_PATH.exists():
        return SECRET_PATH.read_text(encoding="utf-8").strip().encode("utf-8")
    secret = secrets.token_hex(32)
    SECRET_PATH.write_text(secret, encoding="utf-8")
    return secret.encode("utf-8")


def _b64url_encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _b64url_decode(data: str) -> bytes:
    pad = "=" * (-len(data) % 4)
    return base64.urlsafe_b64decode(data + pad)


def create_token(user_id: str, email: str, ttl_seconds: int = 60 * 60 * 24 * 30) -> str:
    header = _b64url_encode(json.dumps({"alg": "HS256", "typ": "JWT"}).encode("utf-8"))
    now = int(time.time())
    payload = _b64url_encode(
        json.dumps({"sub": user_id, "email": email, "iat": now, "exp": now + ttl_seconds}).encode("utf-8")
    )
    msg = f"{header}.{payload}".encode("ascii")
    sig = _b64url_encode(hmac.new(_get_secret(), msg, hashlib.sha256).digest())
    return f"{header}.{payload}.{sig}"


def verify_token(token: str) -> dict | None:
    try:
        parts = token.split(".")
        if len(parts) != 3:
            return None
        header, payload, sig = parts
        msg = f"{header}.{payload}".encode("ascii")
        expected = _b64url_encode(hmac.new(_get_secret(), msg, hashlib.sha256).digest())
        if not hmac.compare_digest(sig, expected):
            return None
        data = json.loads(_b64url_decode(payload).decode("utf-8"))
        if int(data.get("exp", 0)) < int(time.time()):
            return None
        return data
    except Exception:
        return None


def hash_password(password: str) -> str:
    salt = secrets.token_hex(16)
    dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), 120_000)
    return f"pbkdf2_sha256$120000${salt}${dk.hex()}"


def verify_password(password: str, stored: str) -> bool:
    try:
        alg, iters, salt, hex_hash = stored.split("$")
        if alg != "pbkdf2_sha256":
            return False
        dk = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("utf-8"), int(iters))
        return hmac.compare_digest(dk.hex(), hex_hash)
    except Exception:
        return False


def validate_birth_date(value: str) -> str:
    try:
        parsed = date.fromisoformat(value.strip())
    except ValueError as exc:
        raise ValueError("Date de naissance invalide (format attendu : AAAA-MM-JJ).") from exc
    today = date.today()
    if parsed > today:
        raise ValueError("La date de naissance ne peut pas être dans le futur.")
    if parsed.year < 1900:
        raise ValueError("Date de naissance trop ancienne.")
    return parsed.isoformat()


def _normalize_lang(lang: str | None) -> str:
    return "en" if (lang or "").strip().lower().startswith("en") else "fr"


def _conn(db_path: Path | None = None) -> sqlite3.Connection:
    path = db_path or DB_PATH
    path.parent.mkdir(parents=True, exist_ok=True)
    con = sqlite3.connect(str(path))
    con.row_factory = sqlite3.Row
    con.execute(
        """
        CREATE TABLE IF NOT EXISTS users (
            id TEXT PRIMARY KEY,
            email TEXT UNIQUE NOT NULL,
            password_hash TEXT,
            nom TEXT NOT NULL DEFAULT '',
            prenom TEXT NOT NULL DEFAULT '',
            date_naissance TEXT NOT NULL DEFAULT '',
            lang TEXT NOT NULL DEFAULT 'fr',
            auth_provider TEXT NOT NULL DEFAULT 'local',
            google_sub TEXT UNIQUE,
            created_at TEXT NOT NULL
        )
        """
    )
    cols = {r["name"] for r in con.execute("PRAGMA table_info(users)").fetchall()}
    if "lang" not in cols:
        con.execute("ALTER TABLE users ADD COLUMN lang TEXT NOT NULL DEFAULT 'fr'")
    con.execute(
        """
        CREATE TABLE IF NOT EXISTS shared_conversations (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            lang TEXT NOT NULL DEFAULT 'fr',
            author_name TEXT NOT NULL DEFAULT '',
            messages_json TEXT NOT NULL,
            created_at TEXT NOT NULL
        )
        """
    )
    return con


def _row_to_user(row: sqlite3.Row) -> dict:
    return {
        "id": row["id"],
        "email": row["email"],
        "nom": row["nom"],
        "prenom": row["prenom"],
        "date_naissance": row["date_naissance"],
        "lang": _normalize_lang(row["lang"] if "lang" in row.keys() else "fr"),
        "auth_provider": row["auth_provider"],
        "profile_complete": bool(row["nom"] and row["prenom"] and row["date_naissance"]),
        "created_at": row["created_at"],
    }


def register_user(
    email: str,
    password: str,
    nom: str,
    prenom: str,
    date_naissance: str,
    lang: str = "fr",
    db_path: Path | None = None,
) -> dict:
    email_clean = email.strip().lower()
    if not EMAIL_RE.match(email_clean):
        raise ValueError("Adresse email invalide.")
    if len(password) < 6:
        raise ValueError("Le mot de passe doit contenir au moins 6 caractères.")
    nom_clean = nom.strip()
    prenom_clean = prenom.strip()
    if not nom_clean or not prenom_clean:
        raise ValueError("Le nom et le prénom sont obligatoires.")
    dob = validate_birth_date(date_naissance)
    lang_clean = _normalize_lang(lang)

    user_id = secrets.token_hex(16)
    now = datetime.now(timezone.utc).isoformat()
    pw_hash = hash_password(password)

    with _conn(db_path) as con:
        existing = con.execute("SELECT id FROM users WHERE email = ?", (email_clean,)).fetchone()
        if existing:
            raise ValueError("Un compte existe déjà avec cet email.")
        con.execute(
            """
            INSERT INTO users (id, email, password_hash, nom, prenom, date_naissance, lang, auth_provider, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, 'local', ?)
            """,
            (user_id, email_clean, pw_hash, nom_clean, prenom_clean, dob, lang_clean, now),
        )
        row = con.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    user = _row_to_user(row)
    return {"token": create_token(user["id"], user["email"]), "user": user}


def login_user(email: str, password: str, db_path: Path | None = None) -> dict:
    email_clean = email.strip().lower()
    with _conn(db_path) as con:
        row = con.execute("SELECT * FROM users WHERE email = ?", (email_clean,)).fetchone()
    if not row:
        raise ValueError("Email ou mot de passe incorrect.")
    if not row["password_hash"]:
        raise ValueError("Ce compte utilise la connexion Google. Connectez-vous avec Google.")
    if not verify_password(password, row["password_hash"]):
        raise ValueError("Email ou mot de passe incorrect.")
    user = _row_to_user(row)
    return {"token": create_token(user["id"], user["email"]), "user": user}


def verify_google_id_token(id_token: str) -> dict:
    """Vérifie un ID Token Google via l'endpoint officiel oauth2.googleapis.com/tokeninfo."""
    resp = httpx.get(
        "https://oauth2.googleapis.com/tokeninfo",
        params={"id_token": id_token},
        timeout=8.0,
    )
    if resp.status_code != 200:
        raise ValueError("Jeton Google invalide ou expiré.")
    info = resp.json()
    expected_aud = os.getenv("GOOGLE_CLIENT_ID", "").strip()
    if expected_aud:
        allowed_auds = {a.strip() for a in expected_aud.split(",") if a.strip()}
        if info.get("aud") not in allowed_auds:
            raise ValueError("Client ID Google non autorisé.")
    if info.get("email_verified") not in ("true", True):
        raise ValueError("Adresse email Google non vérifiée.")
    return info


def login_or_register_google(
    id_token: str,
    nom: str | None = None,
    prenom: str | None = None,
    date_naissance: str | None = None,
    lang: str = "fr",
    db_path: Path | None = None,
) -> dict:
    info = verify_google_id_token(id_token)
    email_clean = info["email"].strip().lower()
    google_sub = info["sub"]
    g_nom = (nom or info.get("family_name") or "").strip()
    g_prenom = (prenom or info.get("given_name") or "").strip()
    dob = validate_birth_date(date_naissance) if date_naissance else ""
    lang_clean = _normalize_lang(lang)

    with _conn(db_path) as con:
        row = con.execute(
            "SELECT * FROM users WHERE google_sub = ? OR email = ?",
            (google_sub, email_clean),
        ).fetchone()
        if row:
            new_nom = row["nom"] or g_nom
            new_prenom = row["prenom"] or g_prenom
            new_dob = row["date_naissance"] or dob
            con.execute(
                "UPDATE users SET google_sub = ?, nom = ?, prenom = ?, date_naissance = ? WHERE id = ?",
                (google_sub, new_nom, new_prenom, new_dob, row["id"]),
            )
            row = con.execute("SELECT * FROM users WHERE id = ?", (row["id"],)).fetchone()
        else:
            user_id = secrets.token_hex(16)
            now = datetime.now(timezone.utc).isoformat()
            con.execute(
                """
                INSERT INTO users (id, email, password_hash, nom, prenom, date_naissance, lang, auth_provider, google_sub, created_at)
                VALUES (?, ?, NULL, ?, ?, ?, ?, 'google', ?, ?)
                """,
                (user_id, email_clean, g_nom, g_prenom, dob, lang_clean, google_sub, now),
            )
            row = con.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    user = _row_to_user(row)
    return {
        "token": create_token(user["id"], user["email"]),
        "user": user,
        "needs_profile": not user["profile_complete"],
    }


def get_user_by_id(user_id: str, db_path: Path | None = None) -> dict | None:
    with _conn(db_path) as con:
        row = con.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    return _row_to_user(row) if row else None


def ensure_user_from_token(payload: dict, db_path: Path | None = None) -> dict | None:
    """Retourne l'utilisateur depuis SQLite, ou le réhydrate si la base éphémère a redémarré."""
    user_id = (payload.get("sub") or "").strip()
    email_clean = (payload.get("email") or "").strip().lower()
    if not user_id:
        return None
    with _conn(db_path) as con:
        row = con.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
        if not row and email_clean:
            row = con.execute("SELECT * FROM users WHERE email = ?", (email_clean,)).fetchone()
        if not row and email_clean:
            now = datetime.now(timezone.utc).isoformat()
            con.execute(
                """
                INSERT OR IGNORE INTO users (id, email, password_hash, nom, prenom, date_naissance, lang, auth_provider, created_at)
                VALUES (?, ?, NULL, '', '', '', 'fr', 'session', ?)
                """,
                (user_id, email_clean, now),
            )
            row = con.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    return _row_to_user(row) if row else None


def update_user_profile(
    user_id: str,
    nom: str,
    prenom: str,
    date_naissance: str,
    lang: str | None = None,
    db_path: Path | None = None,
) -> dict:
    nom_clean = nom.strip()
    prenom_clean = prenom.strip()
    if not nom_clean or not prenom_clean:
        raise ValueError("Le nom et le prénom sont obligatoires.")
    dob = validate_birth_date(date_naissance)
    with _conn(db_path) as con:
        if lang is not None:
            con.execute(
                "UPDATE users SET nom = ?, prenom = ?, date_naissance = ?, lang = ? WHERE id = ?",
                (nom_clean, prenom_clean, dob, _normalize_lang(lang), user_id),
            )
        else:
            con.execute(
                "UPDATE users SET nom = ?, prenom = ?, date_naissance = ? WHERE id = ?",
                (nom_clean, prenom_clean, dob, user_id),
            )
        row = con.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
    if not row:
        raise ValueError("Utilisateur introuvable.")
    return _row_to_user(row)


def create_shared_conversation(
    title: str,
    messages: list[dict],
    lang: str = "fr",
    author_name: str = "",
    db_path: Path | None = None,
) -> dict:
    clean_msgs = []
    for m in messages[:80]:
        role = m.get("role")
        if role not in ("user", "assistant"):
            continue
        content = str(m.get("content") or "").strip()
        if not content and not m.get("imageDataUrl"):
            continue
        item: dict = {
            "id": str(m.get("id") or secrets.token_hex(6)),
            "role": role,
            "content": content[:20_000],
        }
        img = m.get("imageDataUrl")
        if isinstance(img, str) and img.startswith("data:image/") and len(img) <= 600_000:
            item["imageDataUrl"] = img
        sources = m.get("sources")
        if isinstance(sources, list) and sources:
            item["sources"] = sources[:12]
        if m.get("refused") is True:
            item["refused"] = True
        clean_msgs.append(item)
    if not clean_msgs:
        raise ValueError("La discussion ne contient aucun message à partager.")

    for _ in range(5):
        share_id = secrets.token_urlsafe(5)
        with _conn(db_path) as con_chk:
            exists = con_chk.execute(
                "SELECT 1 FROM shared_conversations WHERE id = ?",
                (share_id,),
            ).fetchone()
        if not exists:
            break
    else:
        share_id = secrets.token_urlsafe(7)
    clean_title = (title or "CodeNum BJ").strip()[:120] or "CodeNum BJ"
    lang_clean = _normalize_lang(lang)
    author_clean = (author_name or "").strip()[:80]
    created_at = datetime.now(timezone.utc).isoformat()
    payload_json = json.dumps(clean_msgs, ensure_ascii=False)

    with _conn(db_path) as con:
        con.execute(
            """
            INSERT INTO shared_conversations (id, title, lang, author_name, messages_json, created_at)
            VALUES (?, ?, ?, ?, ?, ?)
            """,
            (share_id, clean_title, lang_clean, author_clean, payload_json, created_at),
        )
    return {
        "share_id": share_id,
        "title": clean_title,
        "lang": lang_clean,
        "author_name": author_clean,
        "messages": clean_msgs,
        "created_at": created_at,
    }


def get_shared_conversation(share_id: str, db_path: Path | None = None) -> dict | None:
    clean_id = (share_id or "").strip()
    if not clean_id:
        return None
    with _conn(db_path) as con:
        row = con.execute(
            "SELECT * FROM shared_conversations WHERE id = ?",
            (clean_id,),
        ).fetchone()
    if not row:
        return None
    try:
        messages = json.loads(row["messages_json"])
    except Exception:
        messages = []
    return {
        "share_id": row["id"],
        "title": row["title"],
        "lang": _normalize_lang(row["lang"]),
        "author_name": row["author_name"],
        "messages": messages,
        "created_at": row["created_at"],
    }
