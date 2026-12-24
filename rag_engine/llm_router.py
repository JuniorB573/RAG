"""Routeur LLM hybride (Online Gemini <-> Offline Ollama / GGUF / Extractif) + streaming + mémoire."""

import base64
import hashlib
import io
import json
import os
import re
import socket
import time
from pathlib import Path
from typing import Iterator

import httpx

from .config import (
    CONFIG,
    DISCLAIMER,
    REFUSAL,
    REFUSAL_EN,
    SYSTEM_PROMPT,
    SYSTEM_PROMPT_EN,
)
from .retrieval import (
    Index,
    model_cache_status,
    resolve_cross_references,
    retrieve,
)

LLM_LOG: list[dict] = []
USE_CACHE = True
_CLIENT = None
_DEAD_MODELS: dict[str, str] = {}
_GGUF_CACHE: dict[str, object] = {}


class QuotaExceeded(RuntimeError):
    """Plus aucun modèle Gemini utilisable (quota journalier épuisé ou indisponible)."""


def reset_dead_models():
    _DEAD_MODELS.clear()


def _label(meta: dict) -> str:
    return f"{meta['loi']}, Article {meta['article']}" if meta.get("article") else f"{meta['loi']}, extrait"


def _has_internet(host: str = "generativelanguage.googleapis.com", port: int = 443, timeout: float = 0.8) -> bool:
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def _detect_ollama() -> dict:
    base = CONFIG["OLLAMA_BASE_URL"].rstrip("/")
    try:
        resp = httpx.get(f"{base}/api/tags", timeout=0.6)
        if resp.status_code != 200:
            return {"available": False, "models": [], "selected": None}
        models = [m["name"] for m in resp.json().get("models", []) if m.get("name")]
        if not models:
            return {"available": False, "models": [], "selected": None}
        selected = CONFIG.get("OLLAMA_MODEL") or None
        if selected and selected not in models:
            selected = next((m for m in models if m.startswith(selected)), None)
        if not selected:
            for pref in CONFIG.get("OLLAMA_PREFERRED_MODELS", []):
                match = next((m for m in models if m == pref or m.startswith(pref.split(":")[0])), None)
                if match:
                    selected = match
                    break
        if not selected:
            selected = models[0]
        return {"available": True, "models": models, "selected": selected, "url": base}
    except Exception:
        return {"available": False, "models": [], "selected": None}


def _detect_gguf() -> dict:
    gguf_dir = Path(CONFIG["GGUF_DIR"])
    files = sorted(str(p) for p in gguf_dir.glob("*.gguf")) if gguf_dir.exists() else []
    try:
        import llama_cpp  # noqa: F401

        lib_ok = True
    except Exception:
        lib_ok = False
    return {
        "available": bool(files and lib_ok),
        "library_installed": lib_ok,
        "files": files,
        "selected": files[0] if files else None,
    }


def get_runtime_status() -> dict:
    """Inspecte l'état complet Online/Offline : Gemini, Ollama, GGUF, cache HF."""
    api_key = bool(os.getenv("GEMINI_API_KEY") or os.getenv("GOOGLE_API_KEY"))
    online_reachable = _has_internet() if api_key else False
    ollama = _detect_ollama()
    gguf = _detect_gguf()
    hf_cache = model_cache_status()
    return {
        "gemini": {
            "api_key_present": api_key,
            "online_reachable": online_reachable,
            "available": api_key and online_reachable,
            "model": CONFIG["LLM_MODEL"],
        },
        "ollama": ollama,
        "gguf": gguf,
        "extractive": {"available": True},
        "hf_cache": hf_cache,
    }


def get_client():
    global _CLIENT
    if _CLIENT is None:
        key = os.getenv("GEMINI_API_KEY") or os.getenv("GOOGLE_API_KEY")
        if not key:
            raise RuntimeError("Clé API absente : définissez GEMINI_API_KEY.")
        from google import genai

        _CLIENT = genai.Client(api_key=key)
    return _CLIENT


def list_models() -> list[str]:
    return [
        m.name.replace("models/", "")
        for m in get_client().models.list()
        if "generateContent" in (m.supported_actions or [])
    ]


def _retry_delay(msg: str) -> float | None:
    m = re.search(r"retry in ([\d.]+)s", msg) or re.search(r"retryDelay['\"]?: ?['\"]?(\d+)", msg)
    return float(m.group(1)) if m else None


def _cache_file(model_id: str, system: str | None, prompt: str, temp: float, mx: int) -> Path:
    ckey = hashlib.sha256(
        json.dumps([model_id, system, prompt, temp, mx], ensure_ascii=False).encode("utf-8")
    ).hexdigest()
    return Path(CONFIG["CACHE_DIR"]) / f"{ckey}.json"


def _call_gemini(prompt: str, system: str | None = None, kind: str = "generation", temperature: float | None = None, max_tokens: int | None = None, retries: int = 3) -> tuple[str, dict]:
    temp = CONFIG["TEMPERATURE"] if temperature is None else temperature
    mx = max_tokens or CONFIG["MAX_OUTPUT_TOKENS"]
    cfile = _cache_file(CONFIG["LLM_MODEL"], system, prompt, temp, mx)
    if USE_CACHE and cfile.exists():
        rec = json.loads(cfile.read_text(encoding="utf-8"))
        stats = {**rec["stats"], "kind": kind, "attempt": 0, "cached": True, "provider": "gemini"}
        LLM_LOG.append(stats)
        return rec["text"], stats

    from google.genai import types

    cfg = types.GenerateContentConfig(system_instruction=system, temperature=temp, max_output_tokens=mx)
    models = [CONFIG["LLM_MODEL"]] + [m for m in CONFIG.get("LLM_FALLBACKS", []) if m != CONFIG["LLM_MODEL"]]
    last_err = None
    for attempt in range(retries):
        alive = [m for m in models if m not in _DEAD_MODELS]
        if not alive:
            raise QuotaExceeded("Aucun modèle Gemini utilisable : " + " ; ".join(f"{m} ({r})" for m, r in _DEAD_MODELS.items()))
        wait = 0.0
        for model in alive:
            try:
                t0 = time.time()
                r = get_client().models.generate_content(model=model, contents=prompt, config=cfg)
                u = getattr(r, "usage_metadata", None)
                stats = {
                    "provider": "gemini",
                    "latency_s": round(time.time() - t0, 3),
                    "model": model,
                    "tokens_in": getattr(u, "prompt_token_count", 0) or 0,
                    "tokens_out": getattr(u, "candidates_token_count", 0) or 0,
                    "kind": kind,
                    "attempt": attempt + 1,
                    "cached": False,
                }
                LLM_LOG.append(stats)
                text = r.text or ""
                if USE_CACHE and text:
                    cfile.parent.mkdir(parents=True, exist_ok=True)
                    cfile.write_text(json.dumps({"text": text, "stats": stats}, ensure_ascii=False), encoding="utf-8")
                return text, stats
            except Exception as e:
                msg, code, last_err = str(e), getattr(e, "code", None), e
                if "PerDay" in msg:
                    _DEAD_MODELS[model] = "quota journalier épuisé"
                elif code == 404:
                    _DEAD_MODELS[model] = "modèle indisponible (404)"
                elif code in (400, 401, 403):
                    raise RuntimeError(f"Erreur configuration Gemini : {msg[:250]}") from e
                elif code == 429 or "RESOURCE_EXHAUSTED" in msg:
                    wait = max(wait, (_retry_delay(msg) or 6) + 1)
                else:
                    wait = max(wait, min(2 ** attempt * 1.5, 8))
        if wait and attempt + 1 < retries:
            time.sleep(min(wait, 20))
    raise RuntimeError(f"Échec Gemini après {retries} tentatives : {last_err}")


def _decode_image(image_base64: str | None, image_mime: str | None) -> tuple[bytes, str] | None:
    if not image_base64:
        return None
    raw_b64 = image_base64.strip()
    mime = (image_mime or "image/jpeg").strip().lower()
    if raw_b64.startswith("data:") and "," in raw_b64:
        header, raw_b64 = raw_b64.split(",", 1)
        if ";" in header:
            mime = header[5:].split(";", 1)[0].strip().lower() or mime
    if mime not in ("image/jpeg", "image/jpg", "image/png", "image/webp", "image/gif"):
        mime = "image/jpeg"
    if mime == "image/jpg":
        mime = "image/jpeg"
    try:
        data = base64.b64decode(raw_b64, validate=False)
        return (data, mime) if data else None
    except Exception:
        return None


def _decode_images(
    image_base64: str | None,
    image_mime: str | None,
    images: list[dict] | None = None,
) -> list[tuple[bytes, str]]:
    out: list[tuple[bytes, str]] = []
    if images:
        for item in images[:10]:
            if isinstance(item, dict):
                decoded = _decode_image(item.get("base64"), item.get("mime"))
                if decoded is not None:
                    out.append(decoded)
    if not out and image_base64:
        decoded = _decode_image(image_base64, image_mime)
        if decoded is not None:
            out.append(decoded)
    return out[:10]


def _stream_gemini(
    prompt: str,
    system: str | None = None,
    temperature: float | None = None,
    max_tokens: int | None = None,
    image_data: tuple[bytes, str] | None = None,
    images_data: list[tuple[bytes, str]] | None = None,
) -> Iterator[tuple[str, dict | None]]:
    """Streame les tokens Gemini. Utilise le cache si déjà présent (texte seul)."""
    all_images = list(images_data or [])
    if not all_images and image_data is not None:
        all_images = [image_data]

    temp = CONFIG["TEMPERATURE"] if temperature is None else temperature
    mx = max_tokens or CONFIG["MAX_OUTPUT_TOKENS"]
    cfile = _cache_file(CONFIG["LLM_MODEL"], system, prompt, temp, mx) if not all_images else None
    if USE_CACHE and cfile is not None and cfile.exists():
        rec = json.loads(cfile.read_text(encoding="utf-8"))
        stats = {**rec["stats"], "cached": True, "provider": "gemini"}
        yield rec["text"], stats
        return

    from google.genai import types

    cfg = types.GenerateContentConfig(system_instruction=system, temperature=temp, max_output_tokens=mx)
    contents: object = (
        [types.Part.from_bytes(data=b, mime_type=m) for b, m in all_images] + [prompt]
        if all_images
        else prompt
    )
    models = [CONFIG["LLM_MODEL"]] + [m for m in CONFIG.get("LLM_FALLBACKS", []) if m != CONFIG["LLM_MODEL"]]
    alive = [m for m in models if m not in _DEAD_MODELS]
    if not alive:
        raise QuotaExceeded("Aucun modèle Gemini disponible.")

    last_err = None
    for model in alive:
        try:
            t0 = time.time()
            acc = []
            for chunk in get_client().models.generate_content_stream(model=model, contents=contents, config=cfg):
                piece = getattr(chunk, "text", None) or ""
                if piece:
                    acc.append(piece)
                    yield piece, None
            full_text = "".join(acc)
            stats = {
                "provider": "gemini",
                "model": model,
                "latency_s": round(time.time() - t0, 3),
                "cached": False,
            }
            if USE_CACHE and cfile is not None and full_text:
                cfile.parent.mkdir(parents=True, exist_ok=True)
                cfile.write_text(json.dumps({"text": full_text, "stats": stats}, ensure_ascii=False), encoding="utf-8")
            yield "", stats
            return
        except Exception as e:
            msg, code, last_err = str(e), getattr(e, "code", None), e
            if "PerDay" in msg:
                _DEAD_MODELS[model] = "quota journalier épuisé"
            elif code == 404:
                _DEAD_MODELS[model] = "modèle indisponible (404)"
            elif code in (400, 401, 403):
                raise RuntimeError(f"Erreur configuration Gemini : {msg[:250]}") from e
    raise RuntimeError(f"Échec streaming Gemini : {last_err}")


def _stream_ollama(prompt: str, system: str, model: str, temperature: float, max_tokens: int) -> Iterator[tuple[str, dict | None]]:
    base = CONFIG["OLLAMA_BASE_URL"].rstrip("/")
    payload = {
        "model": model,
        "messages": [
            {"role": "system", "content": system},
            {"role": "user", "content": prompt},
        ],
        "stream": True,
        "options": {"temperature": temperature, "num_predict": max_tokens},
    }
    t0 = time.time()
    with httpx.stream("POST", f"{base}/api/chat", json=payload, timeout=120.0) as resp:
        resp.raise_for_status()
        for line in resp.iter_lines():
            if not line:
                continue
            data = json.loads(line)
            content = data.get("message", {}).get("content", "")
            if content:
                yield content, None
            if data.get("done"):
                yield "", {
                    "provider": "ollama",
                    "model": model,
                    "latency_s": round(time.time() - t0, 3),
                    "cached": False,
                }
                return


def _get_gguf_llm(model_path: str):
    if model_path not in _GGUF_CACHE:
        from llama_cpp import Llama

        n_threads = max(2, (os.cpu_count() or 4) - 1)
        _GGUF_CACHE[model_path] = Llama(
            model_path=model_path,
            n_ctx=CONFIG["GGUF_N_CTX"],
            n_threads=n_threads,
            verbose=False,
        )
    return _GGUF_CACHE[model_path]


def _stream_gguf(prompt: str, system: str, model_path: str, temperature: float, max_tokens: int) -> Iterator[tuple[str, dict | None]]:
    llm = _get_gguf_llm(model_path)
    t0 = time.time()
    stream = llm.create_chat_completion(
        messages=[{"role": "system", "content": system}, {"role": "user", "content": prompt}],
        temperature=temperature,
        max_tokens=max_tokens,
        stream=True,
    )
    for part in stream:
        delta = part["choices"][0].get("delta", {}).get("content", "")
        if delta:
            yield delta, None
    yield "", {
        "provider": "gguf",
        "model": Path(model_path).name,
        "latency_s": round(time.time() - t0, 3),
        "cached": False,
    }


def _extract_sentences(text: str, max_sentences: int = 2, max_chars: int = 260) -> list[str]:
    clean = re.sub(r"\s+", " ", text).strip()
    sents = [s.strip() for s in re.split(r"(?<=[.!?])\s+", clean) if len(s.strip()) > 20]
    out = []
    for s in sents[:max_sentences]:
        out.append(s if len(s) <= max_chars else s[: max_chars - 1].rstrip() + "…")
    return out


def extractive_answer(question: str, sources: list[dict], lang: str = "fr") -> str:
    """Synthèse précise et concise lorsque le mode hors ligne autonome est actif."""
    is_en = (lang or "fr").lower().startswith("en")
    if not sources:
        return REFUSAL_EN if is_en else REFUSAL

    law_lines = []
    sanction_lines = []
    sanction_re = re.compile(
        r"(emprisonnement|r[eé]clusion|amende|francs?\s*cfa|puni|peine|d[eé]lai|jours?|mois|ans?)",
        re.IGNORECASE,
    )

    for src in sources[:3]:
        sents = _extract_sentences(src["text"], max_sentences=2, max_chars=240)
        if not sents:
            continue
        snippet = " ".join(sents[:1])
        tag = " (cross-ref)" if (is_en and src.get("is_cross_ref")) else (" (renvoi)" if src.get("is_cross_ref") else "")
        law_lines.append(f"- **[{src['label']}]**{tag} : {snippet}")
        for sent in re.split(r"(?<=[.!?;])\s+", re.sub(r"\s+", " ", src["text"])):
            s_clean = sent.strip()
            if sanction_re.search(s_clean) and 20 < len(s_clean) <= 260:
                sanction_lines.append(f"- **[{src['label']}]** : {s_clean}")

    if is_en:
        parts = [
            "### What the law says (official French excerpts)",
            "\n".join(law_lines) if law_lines else "- Consult the source articles below.",
        ]
        if sanction_lines:
            unique_sanctions = list(dict.fromkeys(sanction_lines))[:4]
            parts.append("### Penalties or deadlines stated\n" + "\n".join(unique_sanctions))
        parts.append(
            "### Note\n"
            "Offline mode displays the official Beninese statutory text directly. "
            "Open the Sources below or the Law Library for the full articles.\n\n"
            "*General information only, not a substitute for advice from a legal professional.*"
        )
        return "\n\n".join(parts)

    parts = [
        "### Ce que dit la loi",
        "\n".join(law_lines) if law_lines else "- Consultez les articles ci-dessous.",
    ]
    if sanction_lines:
        unique_sanctions = list(dict.fromkeys(sanction_lines))[:4]
        parts.append("### Sanctions ou délais prévus\n" + "\n".join(unique_sanctions))
    parts.append(
        "### À noter\n"
        "Consultez le texte intégral des articles dans la section Sources ou l'espace Bibliothèque des lois.\n\n"
        "*Information générale, qui ne remplace pas l'avis d'un professionnel du droit.*"
    )
    return "\n\n".join(parts)


def call_llm(prompt: str, system: str | None = None, kind: str = "generation", temperature: float | None = None, max_tokens: int | None = None, retries: int = 3) -> str:
    """Compatibilité ascendante : appelle Gemini avec cache et fallback."""
    text, _ = _call_gemini(prompt, system=system, kind=kind, temperature=temperature, max_tokens=max_tokens, retries=retries)
    return text


def expand_query(question: str, n: int | None = None) -> list[str]:
    n = n or CONFIG["N_QUERY_VARIANTS"]
    prompt = (
        f"Un citoyen pose cette question sur le droit du numérique au Bénin :\n« {question} »\n\n"
        f"Écris {n} requêtes de recherche, une par ligne, sans numérotation ni commentaire, en vocabulaire juridique "
        "francophone exact (Code du numérique / Code pénal)."
    )
    try:
        text, _ = _call_gemini(prompt, kind="query_expansion", temperature=0.3, max_tokens=300)
    except RuntimeError:
        return []
    lines = [re.sub(r"^[\s\-\*\d\.\)]+", "", ln).strip() for ln in text.splitlines()]
    return [ln for ln in lines if ln][:n]


_FOLLOWUP_CUES = re.compile(
    r"^(et\b|et si\b|dans ce cas\b|qu['’]?en est[- ]il\b|quels?\b|quelles?\b|combien\b|pourquoi\b|comment\b|"
    r"quel d[eé]lai\b|et la peine\b|et les sanctions\b|explique|reformule|r[eé]sume|simplifie|pr[eé]cise|"
    r"what if\b|what about\b|and if\b|in this case\b|how long\b|what penalty\b|explain|simplify|clarify)",
    re.IGNORECASE,
)


def is_followup_question(question: str) -> bool:
    q = question.strip()
    words = q.split()
    if _FOLLOWUP_CUES.match(q) and len(words) <= 22:
        return True
    if re.search(
        r"\b(pas\s+bien\s+compris|pas\s+compris|m['’]?expliquer|expliquer\s+ça|de\s+mani[eè]re\s+simple|"
        r"plus\s+simplement|en\s+termes\s+simples|autrement|did\s+not\s+understand|didn['’]t\s+understand|"
        r"explain\s+simply|simpler\s+terms|in\s+plain)\b",
        q,
        re.I,
    ) and len(words) <= 24:
        return True
    return bool(
        re.search(
            r"\b(cela|ça|ce cas|cette situation|cet article|ces articles|cette infraction|cette loi|ce d[eé]lit|"
            r"mineure?|sanctions?|peines?|amendes?|recours|d[eé]lais?|this case|that law|penalt(?:y|ies)|minor)\b",
            q,
            re.I,
        )
        and len(words) <= 16
    )


def contextualize_question(question: str, history: list[dict] | None) -> str:
    """Enrichit une question de suivi avec le sujet des échanges précédents pour le retrieval."""
    if not history or not is_followup_question(question):
        return question
    prev_users = [m["content"].strip() for m in history if m.get("role") == "user" and m.get("content")]
    if not prev_users:
        return question
    last_topic = prev_users[-1]
    return f"{last_topic} — {question}"


def _format_history_block(history: list[dict] | None, max_turns: int = 4) -> str:
    if not history:
        return ""
    recent = history[-(max_turns * 2) :]
    lines = []
    for m in recent:
        role = "Utilisateur" if m.get("role") == "user" else "Assistant"
        content = (m.get("content") or "").strip()
        if content:
            lines.append(f"{role} : {content[:600]}")
    if not lines:
        return ""
    return "HISTORIQUE RÉCENT :\n" + "\n".join(lines) + "\n\n"


def select_sources(
    idx: Index,
    question: str,
    mode: str | None = None,
    multiquery: bool = False,
    reranker: str | None = None,
    offline: bool = False,
    law_filter: str | None = None,
    history: list[dict] | None = None,
) -> tuple[list[str], list[dict], str]:
    """Sélection des sources + résolution automatique des renvois d'articles."""
    mode = mode or CONFIG["DEFAULT_MODE"]
    retrieval_query = contextualize_question(question, history)
    variants = expand_query(retrieval_query) if (multiquery and not offline) else []

    hits, retrieval_strategy = retrieve(
        idx,
        retrieval_query,
        mode=mode,
        variants=variants,
        reranker=reranker,
        offline=offline,
        law_filter=law_filter,
    )

    thr = CONFIG["RERANK_THRESHOLD"]
    if hits and hits[0][1] is not None and thr is not None:
        hits = [(i, s) for i, s in hits if s is None or s >= thr]

    if not hits:
        return variants, [], retrieval_strategy

    primary_ids = [i for i, _ in hits]
    score_map = {i: s for i, s in hits}
    cross_ids = resolve_cross_references(idx, primary_ids, max_refs=CONFIG["MAX_CROSS_REFS"])

    sources = []
    for doc_id in primary_ids:
        c = idx.chunks[doc_id]
        sources.append(
            {
                "label": _label(c["meta"]),
                "loi": c["meta"]["loi"],
                "article": c["meta"].get("article"),
                "ctx": c.get("ctx", ""),
                "score": score_map.get(doc_id),
                "text": c["text"],
                "is_cross_ref": False,
            }
        )
    for doc_id in cross_ids:
        c = idx.chunks[doc_id]
        sources.append(
            {
                "label": _label(c["meta"]),
                "loi": c["meta"]["loi"],
                "article": c["meta"].get("article"),
                "ctx": c.get("ctx", ""),
                "score": None,
                "text": c["text"],
                "is_cross_ref": True,
            }
        )
    return variants, sources, retrieval_strategy


def verify_citations(answer_text: str, sources: list[dict]) -> dict:
    """Vérifie que tous les numéros d'articles cités dans la réponse appartiennent aux sources fournies."""
    cited = sorted(set(re.findall(r"Article\s+(\d+(?:bis|ter|quater)?)", answer_text, re.IGNORECASE)))
    provided = {str(s["article"]).lower() for s in sources if s.get("article")}
    ungrounded = [art for art in cited if art.lower() not in provided]
    return {
        "cited": cited,
        "provided": sorted(provided),
        "ungrounded": ungrounded,
        "all_verified": len(ungrounded) == 0,
    }


def _build_prompt(question: str, sources: list[dict], history: list[dict] | None = None) -> str:
    blocks = []
    for s in sources:
        prefix = "[RENVOI CITÉ — " if s.get("is_cross_ref") else "["
        ctx_line = f"Contexte : {s['ctx']}\n" if s.get("ctx") else ""
        blocks.append(f"{prefix}{s['label']}]\n{ctx_line}{s['text']}")
    context = "\n\n---\n\n".join(blocks)
    hist_block = _format_history_block(history)
    return f"{hist_block}CONTEXTE :\n{context}\n\nQUESTION : {question}\n\nRÉPONSE :"


_OFFTOPIC_SYSTEM_FR = """Tu es CodeNum BJ, l'assistant IA chaleureux et professionnel spécialisé dans le droit du numérique en République du Bénin (Code du numérique Loi n° 2017-20, Loi n° 2020-35 et Code pénal Loi n° 2018-16).
L'utilisateur vient d'envoyer un message conversationnel, hors sujet, ou une photo qui n'a pas de rapport avec le droit du numérique ou le Code pénal béninois.
RÈGLES STRICTES :
1. N'ÉCRIS JAMAIS les titres "Ce que dit la loi", "Sanctions ou recours" ni "Limites" : réponds uniquement en texte simple (2 à 3 phrases claires, sans rubriques ni fausses sanctions).
2. Si des images sont jointes : indique brièvement ce que montre l'image et dis clairement qu'elle n'a pas de rapport avec le droit du numérique ou le Code pénal béninois (sauf si l'utilisateur précise un contexte juridique comme une publication sans accord, du harcèlement ou une preuve numérique).
3. Sinon (message texte hors sujet) : réceptionne avec bienveillance ce que l'utilisateur vient de dire (ou réponds en termes simples si c'est une demande de clarification liée à l'historique), puis invite-le à poser une question sur le Code du numérique, la protection des données, la cybercriminalité ou la Loi n° 2020-35."""

_OFFTOPIC_SYSTEM_EN = """You are CodeNum BJ, a warm and professional AI assistant specialized in digital law in the Republic of Benin (Digital Code Law No. 2017-20, Law No. 2020-35, and Penal Code Law No. 2018-16).
The user just sent a conversational/off-topic message or a photo unrelated to Benin digital or penal law.
STRICT RULES:
1. NEVER write the headings "What the law says", "Penalties or remedies", or "Limits": reply only in plain sentences (2 to 3 clear sentences, no headings or invented penalties).
2. If images are attached: briefly state what the image shows and clearly explain that it is not related to Benin's Digital Code or Penal Code (unless the user specifies a legal issue such as unauthorized sharing, harassment, or digital evidence).
3. Otherwise (text off-topic): acknowledge warmly (or clarify simply based on recent history) and invite the user to ask a concrete question about Benin digital law or Law No. 2020-35."""


def _is_generic_photo_prompt(question: str) -> bool:
    low = (question or "").strip().lower()
    return low.startswith((
        "analyse cette photo",
        "analyse ces photos",
        "analyze this photo",
        "analyze these photos",
    ))


def _ocr_score(text: str) -> float:
    words = re.findall(r"[A-Za-zÀ-ÿ]{2,}", text or "")
    digits = re.findall(r"\d+", text or "")
    return float(len(words)) + 0.5 * float(len(digits))


def _ocr_pass(gray_img, pytesseract_mod) -> str:
    try:
        text = pytesseract_mod.image_to_string(gray_img, lang="fra+eng", config="--psm 6")
    except Exception:
        text = pytesseract_mod.image_to_string(gray_img, config="--psm 6")
    cleaned = re.sub(r"[ \t]+", " ", text or "")
    cleaned = re.sub(r"\n{3,}", "\n\n", cleaned).strip()
    if len(cleaned) < 12:
        try:
            alt = pytesseract_mod.image_to_string(gray_img, lang="fra+eng", config="--psm 3")
        except Exception:
            alt = pytesseract_mod.image_to_string(gray_img, config="--psm 3")
        alt_clean = re.sub(r"\n{3,}", "\n\n", re.sub(r"[ \t]+", " ", alt or "")).strip()
        if len(alt_clean) > len(cleaned):
            cleaned = alt_clean
    return cleaned


def _orient_and_ocr(image_bytes: bytes, mime: str = "image/jpeg") -> tuple[bytes, str, str]:
    """Détecte l'orientation (EXIF + Tesseract OSD + multi-angles 90/180/270) et extrait le texte OCR."""
    if not image_bytes:
        return image_bytes, mime, ""
    try:
        from PIL import Image, ImageOps
        import pytesseract

        raw_img = Image.open(io.BytesIO(image_bytes))
        orig_orientation = raw_img.getexif().get(274, 1)
        img = ImageOps.exif_transpose(raw_img)
        if img.mode not in ("RGB", "L"):
            img = img.convert("RGB")
        exif_changed = orig_orientation not in (1, None)

        def _prep_gray(pil_img):
            w, h = pil_img.size
            work = pil_img
            if max(w, h) < 1400 and max(w, h) > 0:
                scale = min(3.0, 1400.0 / float(max(w, h)))
                work = work.resize((max(1, int(w * scale)), max(1, int(h * scale))), Image.Resampling.LANCZOS)
            return ImageOps.autocontrast(work.convert("L"))

        gray_0 = _prep_gray(img)
        detected_angle = 0
        try:
            osd = pytesseract.image_to_osd(gray_0, output_type=pytesseract.Output.DICT)
            rot = int(osd.get("rotate", 0) or 0)
            conf = float(osd.get("orientation_conf", 0.0) or 0.0)
            if rot in (90, 180, 270) and conf >= 1.5:
                detected_angle = rot
        except Exception:
            pass

        if detected_angle:
            oriented_img = img.rotate(-detected_angle, expand=True)
            best_text = _ocr_pass(_prep_gray(oriented_img), pytesseract)
        else:
            best_text = _ocr_pass(gray_0, pytesseract)
            oriented_img = img
            base_score = _ocr_score(best_text)
            if len(best_text) < 28 or base_score < 6.0:
                best_score = base_score
                for angle in (90, 180, 270):
                    cand_img = img.rotate(-angle, expand=True)
                    cand_text = _ocr_pass(_prep_gray(cand_img), pytesseract)
                    cand_score = _ocr_score(cand_text)
                    if cand_score >= max(6.0, base_score * 1.4) and cand_score > best_score:
                        best_score = cand_score
                        best_text = cand_text
                        oriented_img = cand_img
                        detected_angle = angle

        out_bytes = image_bytes
        out_mime = mime or "image/jpeg"
        if exif_changed or detected_angle != 0:
            buf = io.BytesIO()
            oriented_img.convert("RGB").save(buf, format="JPEG", quality=88)
            out_bytes = buf.getvalue()
            out_mime = "image/jpeg"
        return out_bytes, out_mime, best_text[:3500]
    except Exception:
        return image_bytes, mime, ""


def _ocr_image_bytes(image_bytes: bytes) -> str:
    """Extrait le texte visible d'une photo via OCR local avec redressement automatique."""
    _, _, txt = _orient_and_ocr(image_bytes, "image/jpeg")
    return txt


def _analyze_photo_for_rag(
    image_data: tuple[bytes, str] | list[tuple[bytes, str]],
    user_question: str,
    is_en: bool = False,
) -> tuple[str, str, list[tuple[bytes, str]]]:
    """Redresse automatiquement les images (0/90/180/270°), extrait l'OCR et analyse en Vision sur 1 à 10 photos."""
    all_images = [image_data] if isinstance(image_data, tuple) else list(image_data)
    if not all_images:
        return user_question, "", []

    oriented_images: list[tuple[bytes, str]] = []
    ocr_chunks: list[str] = []
    for idx_img, (raw_bytes, mime) in enumerate(all_images[:10], start=1):
        norm_bytes, norm_mime, txt_ocr = _orient_and_ocr(raw_bytes, mime)
        if norm_bytes == raw_bytes and not txt_ocr:
            txt_ocr = _ocr_image_bytes(raw_bytes)
        oriented_images.append((norm_bytes, norm_mime))
        if txt_ocr:
            prefix = f"[Photo {idx_img}] " if len(all_images) > 1 else ""
            ocr_chunks.append(f"{prefix}{txt_ocr[:1200]}")
    ocr_text = "\n".join(ocr_chunks).strip()

    visual_parts: list[str] = []
    if ocr_text:
        visual_parts.append(f"Texte OCR extrait : {ocr_text[:2200]}")
    else:
        visual_parts.append("OCR local : aucun texte lisible détecté dans l'image.")

    generic_prompt = _is_generic_photo_prompt(user_question)

    try:
        from google.genai import types

        ocr_hint = f"\nTexte déjà détecté par OCR local :\n{ocr_text[:2200]}\n" if ocr_text else "\nOCR local : aucun texte lisible.\n"
        prompt = (
            f"Tu analyses {len(oriented_images)} image(s) envoyée(s) à un assistant juridique spécialisé en droit béninois (Code du numérique Loi 2017-20, Loi 2020-35, Code pénal 2018-16).\n"
            f"Question de l'utilisateur : {user_question}\n"
            f"{ocr_hint}\n"
            "TÂCHE :\n"
            "1) Résume fidèlement ce que montrent la ou les images (et complète/corrige tout texte visible).\n"
            "2) Sur la dernière ligne commençant EXACTEMENT par REQUETE:\n"
            "- Si l'image montre clairement une infraction numérique/pénale, un litige contractuel/numérique, un document juridique/officiel béninois, des données personnelles exposées, du harcèlement, de la diffamation ou une escroquerie en ligne (ou si l'utilisateur décrit un fait juridique précis), écris 10 à 25 mots-clés juridiques en français pour rechercher les articles applicables.\n"
            "- Sinon (affiche publicitaire, nourriture, objet ordinaire, portrait, paysage, capture sans lien réel avec le droit du numérique ou le Code pénal), écris EXACTEMENT : REQUETE: HORS_SUJET"
        )
        cfg = types.GenerateContentConfig(temperature=0.0, max_output_tokens=420)
        models = [CONFIG["LLM_MODEL"]] + [m for m in CONFIG.get("LLM_FALLBACKS", []) if m != CONFIG["LLM_MODEL"]]
        parts = [types.Part.from_bytes(data=b, mime_type=m) for b, m in oriented_images[:10]]
        for model in models:
            if model in _DEAD_MODELS:
                continue
            try:
                r = get_client().models.generate_content(
                    model=model,
                    contents=parts + [prompt],
                    config=cfg,
                )
                txt = (r.text or "").strip()
                if not txt:
                    continue
                vision_lines: list[str] = []
                query_part = ""
                for line in txt.splitlines():
                    if line.strip().upper().startswith("REQUETE:"):
                        query_part = line.split(":", 1)[1].strip()
                    else:
                        vision_lines.append(line.strip())
                vision_summary = " ".join(l for l in vision_lines if l).strip()
                if vision_summary:
                    visual_parts.append(f"Analyse visuelle : {vision_summary}")
                combined_visual = " | ".join(visual_parts)
                if query_part and "HORS_SUJET" not in query_part.upper():
                    combined_q = (
                        f"{query_part} {ocr_text[:500]}".strip()
                        if generic_prompt
                        else f"{user_question} {query_part} {ocr_text[:500]}".strip()
                    )
                    return combined_q, combined_visual, oriented_images
                if generic_prompt and not ocr_text:
                    return "", combined_visual, oriented_images
                if "HORS_SUJET" in query_part.upper():
                    return "", combined_visual, oriented_images
                return f"{user_question} {ocr_text[:500]}".strip(), combined_visual, oriented_images
            except Exception:
                continue
    except Exception:
        pass

    if generic_prompt and not ocr_text:
        return "", " | ".join(visual_parts), oriented_images
    fallback_q = f"{ocr_text[:700]}".strip() if (generic_prompt and ocr_text) else (
        f"{user_question} {ocr_text[:700]}".strip() if ocr_text else user_question
    )
    return fallback_q, " | ".join(visual_parts), oriented_images


def _extract_photo_legal_query(image_data: tuple[bytes, str], user_question: str) -> str:
    combined, _, _ = _analyze_photo_for_rag(image_data, user_question)
    return combined


def stream_answer(
    idx: Index,
    question: str,
    mode: str | None = None,
    multiquery: bool = False,
    reranker: str | None = None,
    provider_mode: str | None = None,
    law_filter: str | None = None,
    history: list[dict] | None = None,
    ollama_model: str | None = None,
    lang: str = "fr",
    image_base64: str | None = None,
    image_mime: str | None = None,
    images: list[dict] | None = None,
) -> Iterator[dict]:
    """Générateur d'événements pour streaming SSE : status, sources, token, done."""
    t0 = time.time()
    is_en = (lang or "fr").lower().startswith("en")
    sys_prompt = SYSTEM_PROMPT_EN if is_en else SYSTEM_PROMPT
    refusal_msg = REFUSAL_EN if is_en else REFUSAL
    pmode = (provider_mode or CONFIG["PROVIDER_MODE"]).lower()
    offline_flag = pmode == "offline"
    images_data = _decode_images(image_base64, image_mime, images)
    clean_question = (question or "").strip() or (
        "Analyze these photos under Benin digital law and the Penal Code."
        if is_en
        else "Analyse ces photos selon le droit du numérique et le Code pénal du Bénin."
    )

    yield {
        "type": "status",
        "stage": "retrieval",
        "message": "Searching Beninese legal texts…" if is_en else "Recherche dans les lois béninoises…",
    }

    search_question = clean_question
    visual_summary = ""
    if images_data:
        if pmode in ("auto", "online") and _has_internet():
            search_question, visual_summary, oriented_imgs = _analyze_photo_for_rag(
                images_data,
                clean_question,
                is_en=is_en,
            )
            if oriented_imgs:
                images_data = oriented_imgs
        else:
            oriented_imgs: list[tuple[bytes, str]] = []
            ocr_parts: list[str] = []
            for b, m in images_data:
                ob, om, ot = _orient_and_ocr(b, m)
                oriented_imgs.append((ob, om))
                if ot:
                    ocr_parts.append(ot)
            if oriented_imgs:
                images_data = oriented_imgs
            ocr_only = "\n".join(ocr_parts).strip()
            if ocr_only:
                search_question = (
                    ocr_only[:700].strip()
                    if _is_generic_photo_prompt(clean_question)
                    else f"{clean_question} {ocr_only[:700]}".strip()
                )
                visual_summary = f"Texte OCR extrait : {ocr_only[:1800]}"
            elif _is_generic_photo_prompt(clean_question):
                search_question = ""
                visual_summary = "OCR local : aucun texte lisible détecté dans l'image."

    if search_question.strip():
        variants, sources, retrieval_strategy = select_sources(
            idx,
            search_question,
            mode=mode,
            multiquery=multiquery,
            reranker=reranker,
            offline=offline_flag,
            law_filter=law_filter,
            history=history,
        )
    else:
        variants, sources, retrieval_strategy = [], [], "visual_clarification"

    yield {
        "type": "sources",
        "sources": sources,
        "variants": variants,
        "retrieval_strategy": retrieval_strategy,
    }

    if not sources:
        if pmode in ("auto", "online"):
            has_key = bool(os.getenv("GEMINI_API_KEY") or os.getenv("GOOGLE_API_KEY"))
            if has_key and _has_internet():
                try:
                    off_sys = _OFFTOPIC_SYSTEM_EN if is_en else _OFFTOPIC_SYSTEM_FR
                    photo_ctx = (
                        f"\nPHOTO(S) DÉTECTÉE(S) : {visual_summary or 'Des images sont jointes : commente-les brièvement avant de recentrer sur le droit béninois.'}\n"
                        if images_data
                        else ""
                    )
                    off_prompt = f"{_format_history_block(history)}{photo_ctx}MESSAGE UTILISATEUR : {clean_question}"
                    acc = []
                    meta = {}
                    for piece, stats in _stream_gemini(
                        off_prompt,
                        system=off_sys,
                        temperature=0.5,
                        max_tokens=340,
                        images_data=images_data,
                    ):
                        if piece:
                            acc.append(piece)
                            yield {"type": "token", "text": piece}
                        if stats:
                            meta = stats
                    full_text = "".join(acc).strip()
                    if full_text:
                        yield {
                            "type": "done",
                            "answer": full_text,
                            "refused": True,
                            "provider": meta.get("provider", "gemini"),
                            "model": meta.get("model", CONFIG["LLM_MODEL"]),
                            "cached": meta.get("cached", False),
                            "latency_s": round(time.time() - t0, 3),
                            "citation_check": {
                                "cited": [],
                                "provided": [],
                                "ungrounded": [],
                                "all_verified": True,
                            },
                        }
                        return
                except Exception:
                    pass
        fallback_refusal = refusal_msg
        if images_data and _is_generic_photo_prompt(clean_question):
            fallback_refusal = (
                "No readable legal text was detected in the attached image. Please describe your situation (e.g., photo published without consent, online harassment, or digital document)."
                if is_en
                else "Aucun texte juridique lisible n'a été détecté sur cette image. Précisez votre situation (ex. photo publiée sans accord, usurpation d'identité, harcèlement ou document numérique) pour que je cite les articles applicables."
            )
        yield {
            "type": "done",
            "answer": fallback_refusal,
            "refused": True,
            "provider": "guardrail",
            "model": "threshold",
            "latency_s": round(time.time() - t0, 3),
            "citation_check": {"cited": [], "provided": [], "ungrounded": [], "all_verified": True},
        }
        return

    prompt_question = clean_question
    if images_data:
        photo_note = (
            f"Note visuelle & OCR extraite des photos jointes : {visual_summary}\n"
            if visual_summary
            else ""
        )
        if is_en:
            prompt_question = (
                f"{clean_question}\n\n"
                f"[INSTRUCTION FOR {len(images_data)} ATTACHED PHOTO(S)]: Examine every attached image carefully "
                "(read any visible text, message, document, or scene), briefly state what you observe, "
                "and answer using ONLY the Benin legal texts in CONTEXT.\n"
                f"{photo_note}"
            ).strip()
        else:
            prompt_question = (
                f"{clean_question}\n\n"
                f"[CONSIGNE POUR {len(images_data)} PHOTO(S) JOINTE(S)] : Examine attentivement chaque image jointe "
                "(lis tout texte, capture d'écran, document ou scène visible), résume brièvement ce que tu y observes, "
                "puis explique les règles applicables uniquement à partir des textes béninois du CONTEXTE.\n"
                f"{photo_note}"
            ).strip()

    prompt = _build_prompt(prompt_question, sources, history=history)
    temp = CONFIG["TEMPERATURE"]
    mx = CONFIG["MAX_OUTPUT_TOKENS"]

    def _finish(text: str, meta: dict):
        return {
            "type": "done",
            "answer": text,
            "refused": False,
            "provider": meta.get("provider"),
            "model": meta.get("model"),
            "cached": meta.get("cached", False),
            "latency_s": round(time.time() - t0, 3),
            "citation_check": verify_citations(text, sources),
        }

    # 1. Online (Gemini) si autorisé
    if pmode in ("auto", "online"):
        has_key = bool(os.getenv("GEMINI_API_KEY") or os.getenv("GOOGLE_API_KEY"))
        if has_key and _has_internet():
            try:
                acc = []
                meta = {}
                for piece, stats in _stream_gemini(
                    prompt,
                    system=sys_prompt,
                    temperature=temp,
                    max_tokens=mx,
                    images_data=images_data,
                ):
                    if piece:
                        acc.append(piece)
                        yield {"type": "token", "text": piece}
                    if stats:
                        meta = stats
                full_text = "".join(acc)
                if full_text.strip():
                    yield _finish(full_text, meta)
                    return
            except Exception as exc:
                if pmode == "online":
                    yield {
                        "type": "error",
                        "message": f"Online mode unavailable: {exc}" if is_en else f"Mode En ligne indisponible : {exc}",
                    }
                    return
        elif pmode == "online":
            yield {
                "type": "error",
                "message": (
                    "Online mode unavailable: missing API key or no internet."
                    if is_en
                    else "Mode En ligne impossible : clé GEMINI_API_KEY absente ou connexion Internet indisponible."
                ),
            }
            return

    # 2. Offline LLM : Ollama local
    ollama_info = _detect_ollama()
    chosen_ollama = ollama_model or ollama_info.get("selected")
    if ollama_info["available"] and chosen_ollama:
        try:
            yield {"type": "status", "stage": "generation", "message": f"Local generation via Ollama ({chosen_ollama})…"}
            acc = []
            meta = {}
            for piece, stats in _stream_ollama(prompt, sys_prompt, chosen_ollama, temp, mx):
                if piece:
                    acc.append(piece)
                    yield {"type": "token", "text": piece}
                if stats:
                    meta = stats
            full_text = "".join(acc)
            if full_text.strip():
                yield _finish(full_text, meta)
                return
        except Exception:
            pass

    # 3. Offline LLM : GGUF embarqué (llama-cpp-python)
    gguf_info = _detect_gguf()
    if gguf_info["available"] and gguf_info["selected"]:
        try:
            model_name = Path(gguf_info["selected"]).name
            yield {"type": "status", "stage": "generation", "message": f"Local embedded generation ({model_name})…"}
            acc = []
            meta = {}
            for piece, stats in _stream_gguf(prompt, sys_prompt, gguf_info["selected"], temp, mx):
                if piece:
                    acc.append(piece)
                    yield {"type": "token", "text": piece}
                if stats:
                    meta = stats
            full_text = "".join(acc)
            if full_text.strip():
                yield _finish(full_text, meta)
                return
        except Exception:
            pass

    # 4. Filet de sécurité ultime : synthèse extractive 100 % hors ligne sans LLM
    yield {
        "type": "status",
        "stage": "generation",
        "message": "Offline legal excerpt summary…" if is_en else "Synthèse locale par extraction directe…",
    }
    ext_text = extractive_answer(question, sources, lang=lang)
    yield {"type": "token", "text": ext_text}
    yield _finish(ext_text, {"provider": "extractive_offline", "model": "rule-based", "cached": False})


def answer(
    idx: Index,
    question: str,
    mode: str | None = None,
    multiquery: bool = False,
    reranker: str | None = None,
    provider_mode: str | None = None,
    law_filter: str | None = None,
    history: list[dict] | None = None,
    ollama_model: str | None = None,
    lang: str = "fr",
    image_base64: str | None = None,
    image_mime: str | None = None,
    images: list[dict] | None = None,
) -> dict:
    """Exécution synchrone complète du pipeline RAG hybride Online/Offline."""
    out = {
        "question": question,
        "variants": [],
        "sources": [],
        "refused": False,
        "error": None,
        "answer": "",
        "provider": None,
        "model": None,
        "retrieval_strategy": None,
        "citation_check": None,
        "latency_s": 0.0,
    }
    tokens = []
    for ev in stream_answer(
        idx,
        question,
        mode=mode,
        multiquery=multiquery,
        reranker=reranker,
        provider_mode=provider_mode,
        law_filter=law_filter,
        history=history,
        ollama_model=ollama_model,
        lang=lang,
        image_base64=image_base64,
        image_mime=image_mime,
        images=images,
    ):
        etype = ev["type"]
        if etype == "sources":
            out["sources"] = ev["sources"]
            out["variants"] = ev["variants"]
            out["retrieval_strategy"] = ev["retrieval_strategy"]
        elif etype == "token":
            tokens.append(ev["text"])
        elif etype == "done":
            out["answer"] = ev["answer"] or "".join(tokens)
            out["refused"] = ev["refused"]
            out["provider"] = ev["provider"]
            out["model"] = ev["model"]
            out["latency_s"] = ev["latency_s"]
            out["citation_check"] = ev["citation_check"]
        elif etype == "error":
            out["error"] = ev["message"]
            out["answer"] = ev["message"]
    return out
