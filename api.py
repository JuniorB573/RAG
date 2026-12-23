"""Backend API FastAPI pour l'Assistant RAG « Lois numériques du Bénin ».

Supporte :
- Authentification complète (Email/Mot de passe + Google Sign-In) avec nom, prénom, date de naissance
- Mode Hybride Auto / Online (Gemini) / Offline (Ollama, GGUF embarqué ou Extractif)
- Streaming SSE temps réel (/api/chat/stream)
- Consultation directe des articles de loi (/api/articles/{loi}/{article})
- CORS configurable pour un frontend déployé sur Vercel ou une app mobile Flutter
"""

import json
import os
from contextlib import asynccontextmanager

from dotenv import load_dotenv
from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field

load_dotenv()

from rag_engine import (  # noqa: E402
    CONFIG,
    DISCLAIMER,
    Index,
    answer,
    create_shared_conversation,
    ensure_user_from_token,
    get_cross_encoder,
    get_embedder,
    get_runtime_status,
    get_shared_conversation,
    login_or_register_google,
    login_user,
    register_user,
    stream_answer,
    update_user_profile,
    verify_token,
)

_STATE: dict = {"index": None}


@asynccontextmanager
async def lifespan(app: FastAPI):
    _STATE["index"] = Index.load()
    if os.getenv("WARMUP_MODELS", "false").lower() == "true":
        offline = CONFIG["PROVIDER_MODE"] == "offline"
        get_embedder(offline=offline)
        get_cross_encoder(offline=offline)
    yield
    _STATE.clear()


app = FastAPI(
    title="API Assistant RAG — Lois numériques du Bénin",
    version="2.1.0",
    lifespan=lifespan,
)

_origins_env = os.getenv("CORS_ORIGINS", "*").strip()
_allow_origins = ["*"] if _origins_env == "*" else [o.strip() for o in _origins_env.split(",") if o.strip()]

app.add_middleware(
    CORSMiddleware,
    allow_origins=_allow_origins,
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


class RegisterRequest(BaseModel):
    email: str
    password: str = Field(..., min_length=6)
    nom: str = Field(..., min_length=1)
    prenom: str = Field(..., min_length=1)
    date_naissance: str
    lang: str = Field(default="fr", pattern="^(fr|en)$")


class LoginRequest(BaseModel):
    email: str
    password: str


class GoogleAuthRequest(BaseModel):
    id_token: str
    nom: str | None = None
    prenom: str | None = None
    date_naissance: str | None = None
    lang: str = Field(default="fr", pattern="^(fr|en)$")


class ProfileUpdateRequest(BaseModel):
    nom: str = Field(..., min_length=1)
    prenom: str = Field(..., min_length=1)
    date_naissance: str
    lang: str | None = Field(default=None, pattern="^(fr|en)$")


class HistoryTurn(BaseModel):
    role: str = Field(..., pattern="^(user|assistant)$")
    content: str


class ImageAttachment(BaseModel):
    base64: str = Field(..., max_length=4_500_000)
    mime: str = Field(default="image/jpeg", max_length=64)


class ChatRequest(BaseModel):
    question: str = Field(default="", max_length=2000)
    provider_mode: str = Field(default="online", pattern="^(auto|online|offline)$")
    law_filter: str | None = None
    ollama_model: str | None = None
    lang: str = Field(default="fr", pattern="^(fr|en)$")
    image_base64: str | None = Field(default=None, max_length=4_500_000)
    image_mime: str | None = Field(default=None, max_length=64)
    images: list[ImageAttachment] = Field(default_factory=list, max_length=10)
    history: list[HistoryTurn] = Field(default_factory=list)


class ShareMessageInput(BaseModel):
    id: str | None = None
    role: str = Field(..., pattern="^(user|assistant)$")
    content: str = ""
    imageDataUrl: str | None = None
    sources: list[dict] = Field(default_factory=list)
    refused: bool | None = None


class ShareCreateRequest(BaseModel):
    title: str = Field(default="CodeNum BJ", max_length=160)
    lang: str = Field(default="fr", pattern="^(fr|en)$")
    author_name: str = Field(default="", max_length=100)
    messages: list[ShareMessageInput] = Field(..., min_length=1)


def _get_index() -> Index:
    idx = _STATE.get("index")
    if idx is None:
        idx = Index.load()
        _STATE["index"] = idx
    return idx


def _require_user(authorization: str | None = Header(default=None)) -> dict:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise HTTPException(status_code=401, detail="Authentification requise.")
    token = authorization.split(" ", 1)[1].strip()
    payload = verify_token(token)
    if not payload:
        raise HTTPException(status_code=401, detail="Session expirée ou invalide.")
    user = ensure_user_from_token(payload)
    if not user:
        raise HTTPException(status_code=401, detail="Utilisateur introuvable.")
    return user


@app.get("/")
def root():
    return {
        "service": "Assistant RAG — Lois numériques du Bénin",
        "docs": "/docs",
        "health": "/api/health",
        "disclaimer": DISCLAIMER,
    }


@app.get("/api/health")
def health():
    idx = _get_index()
    laws = {}
    for c in idx.chunks:
        loi = c["meta"]["loi"]
        laws[loi] = laws.get(loi, 0) + 1
    return {
        "status": "ok",
        "chunks_count": len(idx.chunks),
        "laws": laws,
        "google_client_id_configured": bool(os.getenv("GOOGLE_CLIENT_ID")),
        "runtime": get_runtime_status(),
        "disclaimer": DISCLAIMER,
    }


@app.post("/api/auth/register")
def auth_register(req: RegisterRequest):
    try:
        return register_user(
            email=req.email,
            password=req.password,
            nom=req.nom,
            prenom=req.prenom,
            date_naissance=req.date_naissance,
            lang=req.lang,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@app.post("/api/auth/login")
def auth_login(req: LoginRequest):
    try:
        return login_user(email=req.email, password=req.password)
    except ValueError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc


@app.post("/api/auth/google")
def auth_google(req: GoogleAuthRequest):
    try:
        return login_or_register_google(
            id_token=req.id_token,
            nom=req.nom,
            prenom=req.prenom,
            date_naissance=req.date_naissance,
            lang=req.lang,
        )
    except ValueError as exc:
        raise HTTPException(status_code=401, detail=str(exc)) from exc


@app.get("/api/auth/me")
def auth_me(user: dict = Depends(_require_user)):
    return {"user": user}


@app.put("/api/auth/profile")
def auth_update_profile(req: ProfileUpdateRequest, user: dict = Depends(_require_user)):
    try:
        updated = update_user_profile(
            user_id=user["id"],
            nom=req.nom,
            prenom=req.prenom,
            date_naissance=req.date_naissance,
            lang=req.lang,
        )
        return {"user": updated}
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@app.post("/api/share")
def share_create(req: ShareCreateRequest):
    try:
        return create_shared_conversation(
            title=req.title,
            messages=[m.model_dump(exclude_none=True) for m in req.messages],
            lang=req.lang,
            author_name=req.author_name,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@app.get("/api/share/{share_id}")
def share_get(share_id: str):
    shared = get_shared_conversation(share_id)
    if not shared:
        raise HTTPException(status_code=404, detail="Discussion partagée introuvable.")
    return shared


@app.get("/api/articles/{loi}/{article}")
def get_article(loi: str, article: str):
    idx = _get_index()
    ids = idx.article_map.get((loi, article.lower()), [])
    if not ids:
        raise HTTPException(status_code=404, detail=f"Article {article} introuvable dans {loi}.")
    parts = [idx.chunks[i] for i in ids]
    return {
        "loi": loi,
        "article": article,
        "ctx": parts[0].get("ctx", ""),
        "text": "\n\n".join(p["text"] for p in parts),
    }


@app.post("/api/chat")
def chat_sync(req: ChatRequest):
    if not req.question.strip() and not req.image_base64 and not req.images:
        raise HTTPException(status_code=422, detail="Question ou photo requise.")
    idx = _get_index()
    history_dicts = [m.model_dump() for m in req.history]
    images_dicts = [img.model_dump() for img in req.images]
    return answer(
        idx,
        req.question,
        provider_mode=req.provider_mode,
        law_filter=req.law_filter or None,
        history=history_dicts,
        ollama_model=req.ollama_model or None,
        lang=req.lang,
        image_base64=req.image_base64,
        image_mime=req.image_mime,
        images=images_dicts,
    )


@app.post("/api/chat/stream")
def chat_stream(req: ChatRequest):
    if not req.question.strip() and not req.image_base64 and not req.images:
        raise HTTPException(status_code=422, detail="Question ou photo requise.")
    idx = _get_index()
    history_dicts = [m.model_dump() for m in req.history]
    images_dicts = [img.model_dump() for img in req.images]

    def event_generator():
        try:
            for ev in stream_answer(
                idx,
                req.question,
                provider_mode=req.provider_mode,
                law_filter=req.law_filter or None,
                history=history_dicts,
                ollama_model=req.ollama_model or None,
                lang=req.lang,
                image_base64=req.image_base64,
                image_mime=req.image_mime,
                images=images_dicts,
            ):
                yield f"data: {json.dumps(ev, ensure_ascii=False)}\n\n"
        except Exception as exc:
            err = {"type": "error", "message": str(exc)}
            yield f"data: {json.dumps(err, ensure_ascii=False)}\n\n"

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )


if __name__ == "__main__":
    import uvicorn

    uvicorn.run("api:app", host="0.0.0.0", port=int(os.getenv("PORT", "8000")), reload=False)
