"""Indexation hybride (FAISS + BM25 + N-grammes), re-ranking enrichi et résolution des renvois."""

import json
import os
import re
import sys
import unicodedata
from pathlib import Path

import numpy as np

from .config import CONFIG, LEGAL_SYNONYMS, resolve_index_dir
from .corpus import normalize_article_num

STOPWORDS = frozenset(
    "le la les de du des un une et en a au aux ce ces que qui quoi dans par pour sur avec est sont l d j n s c qu "
    "il elle ils elles on se sa son ses leur leurs ou ne pas plus ni mais donc car y etre avoir fait faire tout toute "
    "tous toutes peut peuvent puis quel quelle quels quelles comment pourquoi quand combien".split()
)

_FR_SUFFIXES = (
    "issements", "issement", "ations", "ation", "ements", "ement", "itions", "ition",
    "ieuses", "ieuse", "ieux", "euses", "euse", "ances", "ance", "ences", "ence",
    "iques", "ique", "ables", "able", "istes", "iste", "teurs", "teur", "trice",
    "ments", "ment", "ites", "ite", "ees", "ee", "ers", "er", "es", "e", "s",
)

_CROSS_REF_RE = re.compile(
    r"(?:aux|des|les|l'|à l'|de l'|du|par l'|selon l'|prévues? à l'|visées? à l')?"
    r"\barticles?\s+(\d+(?:\s*(?:bis|ter|quater))?(?:\s*(?:,|et|à|-)\s*\d+(?:\s*(?:bis|ter|quater))?)*)",
    re.IGNORECASE,
)

_DIRECT_ART_RE = re.compile(
    r"\b(?:article|art\.?)\s+(premier|1er|\d+)(?:\s*(bis|ter|quater))?\b",
    re.IGNORECASE,
)

_EMB_CACHE: dict[tuple[str, bool], object] = {}
_CE_CACHE: dict[tuple[str, bool], object] = {}
_UNAVAILABLE_MODELS: set[tuple[str, bool]] = set()


def _strip_accents(text: str) -> str:
    norm = unicodedata.normalize("NFD", text.lower())
    return "".join(c for c in norm if unicodedata.category(c) != "Mn")


def _stem_fr(token: str) -> str:
    """Racine française légère pour rapprocher pluriels, verbes et dérivés."""
    if len(token) <= 4 or token.isdigit():
        return token
    for suf in _FR_SUFFIXES:
        if token.endswith(suf) and len(token) - len(suf) >= 4:
            return token[: -len(suf)]
    return token


def tokenize(text: str, stem: bool = True) -> list[str]:
    """Tokenisation française sans accents ni mots vides, avec racinisation optionnelle."""
    clean = _strip_accents(text)
    tokens = [t for t in re.findall(r"[a-z0-9]+", clean) if t not in STOPWORDS and len(t) > 1]
    return [_stem_fr(t) for t in tokens] if stem else tokens


def expand_legal_terms(query: str) -> str:
    """Ajoute des termes juridiques équivalents sans appel LLM ni risque de dérive."""
    raw_tokens = re.findall(r"[a-z0-9]+", _strip_accents(query))
    extras = []
    for tok in raw_tokens:
        if tok in LEGAL_SYNONYMS:
            extras.append(LEGAL_SYNONYMS[tok])
    if not extras:
        return query
    return f"{query} {' '.join(extras)}"


def extract_direct_article_refs(query: str) -> list[str]:
    """Détecte si l'utilisateur demande explicitement un numéro d'article (ex. 'article 550')."""
    refs = []
    for m in _DIRECT_ART_RE.finditer(query):
        refs.append(normalize_article_num(m.group(1), m.group(2)))
    return list(dict.fromkeys(refs))


class BM25:
    """BM25 Okapi optimisé pour la recherche juridique par mots-clés."""

    def __init__(self, docs: list[list[str]], k1: float = 1.5, b: float = 0.75):
        self.k1, self.b, self.N = k1, b, len(docs)
        self.dl = np.array([len(d) for d in docs], dtype=np.float32)
        self.avgdl = float(self.dl.mean()) if self.N else 1.0
        self.inverted: dict[str, list[tuple[int, int]]] = {}
        df: dict[str, int] = {}
        for i, d in enumerate(docs):
            counts: dict[str, int] = {}
            for t in d:
                counts[t] = counts.get(t, 0) + 1
            for t, f in counts.items():
                self.inverted.setdefault(t, []).append((i, f))
                df[t] = df.get(t, 0) + 1
        self.idf = {t: float(np.log(1.0 + (self.N - n + 0.5) / (n + 0.5))) for t, n in df.items()}

    def scores(self, query_tokens: list[str]) -> np.ndarray:
        s = np.zeros(self.N, dtype=np.float32)
        if self.N == 0:
            return s
        for t in set(query_tokens):
            idf = self.idf.get(t)
            if idf is None:
                continue
            for i, f in self.inverted[t]:
                denom = f + self.k1 * (1.0 - self.b + self.b * self.dl[i] / self.avgdl)
                s[i] += idf * f * (self.k1 + 1.0) / denom
        return s


class CharNgramIndex:
    """Index TF-IDF sur n-grammes de caractères (hashé) : zéro dépendance, 100 % hors ligne."""

    def __init__(self, texts: list[str], dim: int = 2048):
        self.dim = dim
        self.N = len(texts)
        if self.N == 0:
            self.mat = np.zeros((0, dim), dtype=np.float32)
            self.idf = np.ones(dim, dtype=np.float32)
            return
        tf = np.zeros((self.N, dim), dtype=np.float32)
        df = np.zeros(dim, dtype=np.float32)
        for i, txt in enumerate(texts):
            buckets = self._hash_ngrams(txt)
            if not buckets:
                continue
            uniq, cnts = np.unique(buckets, return_counts=True)
            tf[i, uniq] = 1.0 + np.log1p(cnts)
            df[uniq] += 1.0
        self.idf = np.log((1.0 + self.N) / (1.0 + df)) + 1.0
        mat = tf * self.idf
        norms = np.linalg.norm(mat, axis=1, keepdims=True)
        norms[norms == 0] = 1.0
        self.mat = (mat / norms).astype(np.float32)

    def _hash_ngrams(self, text: str) -> list[int]:
        clean = re.sub(r"\s+", " ", _strip_accents(text)).strip()
        if len(clean) < 3:
            return []
        dim = self.dim
        # Hash déterministe FNV-1a léger (indépendant de PYTHONHASHSEED)
        out = []
        for n in (3, 4):
            for idx in range(len(clean) - n + 1):
                h = 2166136261
                for ch in clean[idx : idx + n]:
                    h ^= ord(ch)
                    h = (h * 16777619) & 0xFFFFFFFF
                out.append(h % dim)
        return out

    def scores(self, query: str) -> np.ndarray:
        if self.N == 0:
            return np.zeros(0, dtype=np.float32)
        buckets = self._hash_ngrams(query)
        if not buckets:
            return np.zeros(self.N, dtype=np.float32)
        uniq, cnts = np.unique(buckets, return_counts=True)
        qv = np.zeros(self.dim, dtype=np.float32)
        qv[uniq] = (1.0 + np.log1p(cnts)) * self.idf[uniq]
        norm = float(np.linalg.norm(qv))
        if norm == 0.0:
            return np.zeros(self.N, dtype=np.float32)
        qv /= norm
        return self.mat @ qv


def _container_ram_gb() -> float | None:
    """Détecte la limite RAM du conteneur Linux (cgroup v2 / v1) ou None si non borné."""
    for p in ("/sys/fs/cgroup/memory.max", "/sys/fs/cgroup/memory/memory.limit_in_bytes"):
        try:
            raw = Path(p).read_text(encoding="utf-8").strip()
            if raw.isdigit():
                val = int(raw)
                if val < 1 << 50:
                    return val / (1024 ** 3)
        except Exception:
            pass
    return None


def _allow_heavy_models() -> bool:
    profile = str(CONFIG.get("RETRIEVAL_PROFILE", "auto")).lower()
    if profile == "light":
        return False
    if profile == "full":
        return True
    ram_gb = _container_ram_gb()
    if ram_gb is not None and ram_gb < 3.0:
        return False
    return True


def get_embedder(offline: bool = False):
    """Charge BAAI/bge-m3 avec gestion hors ligne et protection mémoire ; retourne None si indisponible."""
    if not _allow_heavy_models():
        return None
    name = CONFIG["EMBEDDING_MODEL"]
    key = (name, bool(offline))
    if key in _EMB_CACHE:
        return _EMB_CACHE[key]
    if key in _UNAVAILABLE_MODELS:
        return None
    try:
        from sentence_transformers import SentenceTransformer

        try:
            model = SentenceTransformer(name, local_files_only=True)
        except Exception:
            if offline:
                _UNAVAILABLE_MODELS.add(key)
                return None
            model = SentenceTransformer(name)
        _EMB_CACHE[key] = model
        return model
    except Exception:
        if offline:
            _UNAVAILABLE_MODELS.add(key)
        return None


def get_cross_encoder(name: str | None = None, offline: bool = False):
    """Charge le CrossEncoder de re-ranking avec protection mémoire ; retourne None si indisponible."""
    if not _allow_heavy_models():
        return None
    name = name or CONFIG["CROSS_ENCODER_MODEL"]
    key = (name, bool(offline))
    if key in _CE_CACHE:
        return _CE_CACHE[key]
    if key in _UNAVAILABLE_MODELS:
        return None
    try:
        from sentence_transformers import CrossEncoder

        try:
            ce = CrossEncoder(name, max_length=512, local_files_only=True)
        except Exception:
            if offline:
                _UNAVAILABLE_MODELS.add(key)
                return None
            ce = CrossEncoder(name, max_length=512)
        _CE_CACHE[key] = ce
        return ce
    except Exception:
        if offline:
            _UNAVAILABLE_MODELS.add(key)
        return None


def model_cache_status() -> dict[str, bool]:
    """Vérifie sans télécharger si les modèles HuggingFace locaux sont déjà en cache."""
    status = {}
    for label, repo in [("embedder", CONFIG["EMBEDDING_MODEL"]), ("reranker", CONFIG["CROSS_ENCODER_MODEL"])]:
        try:
            from huggingface_hub import snapshot_download

            snapshot_download(repo_id=repo, local_files_only=True)
            status[label] = True
        except Exception:
            status[label] = False
    return status


def search_text(chunk: dict) -> str:
    """Texte indexé : contexte hiérarchique (livre/chapitre) + texte de l'article."""
    return (chunk.get("ctx", "") + "\n" + chunk["text"]).strip()


class _NumpyFlatIP:
    """Index produit scalaire exact en NumPy (fallback sans dépendance DLL C++)."""

    def __init__(self, emb: np.ndarray):
        self.emb = emb

    def search(self, qv: np.ndarray, k: int):
        if len(self.emb) == 0:
            return np.zeros((1, 0), dtype=np.float32), np.full((1, 0), -1, dtype=np.int64)
        scores = self.emb @ qv[0]
        k = min(k, len(scores))
        top_idx = np.argpartition(-scores, k - 1)[:k] if k < len(scores) else np.arange(len(scores))
        top_idx = top_idx[np.argsort(-scores[top_idx])]
        return scores[top_idx][None, :], top_idx[None, :].astype(np.int64)


def _build_flat_ip(emb: np.ndarray):
    use_faiss = os.getenv("USE_FAISS", "auto").lower()
    if use_faiss != "0" and (use_faiss == "1" or sys.platform != "win32"):
        try:
            import faiss

            idx = faiss.IndexFlatIP(emb.shape[1])
            idx.add(emb)
            return idx
        except Exception:
            pass
    return _NumpyFlatIP(emb)


class Index:
    """Index hybride FAISS/NumPy + BM25 + N-grammes + table d'accès rapide par numéro d'article."""

    def __init__(self, chunks: list[dict], embeddings: np.ndarray | None = None):
        self.chunks = chunks
        if embeddings is None:
            emb_model = get_embedder(offline=False)
            if emb_model is None:
                raise RuntimeError("Impossible de charger le modèle d'embedding pour construire l'index.")
            embeddings = emb_model.encode(
                [search_text(c) for c in chunks],
                normalize_embeddings=True,
                batch_size=16,
                show_progress_bar=True,
            )
        self.emb = np.asarray(embeddings, dtype="float32")
        self.faiss = _build_flat_ip(self.emb)
        texts = [search_text(c) for c in chunks]
        self.bm25 = BM25([tokenize(t, stem=True) for t in texts])
        self.ngram = CharNgramIndex(texts)

        self.article_map: dict[tuple[str, str], list[int]] = {}
        self.by_article_num: dict[str, list[int]] = {}
        for i, c in enumerate(chunks):
            meta = c.get("meta", {})
            loi = meta.get("loi")
            art = meta.get("article")
            if loi and art:
                self.article_map.setdefault((loi, str(art).lower()), []).append(i)
                self.by_article_num.setdefault(str(art).lower(), []).append(i)
            # Enregistre aussi les articles modifiés imbriqués (ex: "Article 121 nouveau", "Article 464 nouveau")
            for m in re.finditer(r"Article\s+(\d+(?:\s*(?:bis|ter|quater))?)\s+nouveau\b", c.get("text", ""), re.I):
                sub_art = normalize_article_num(m.group(1), None)
                if loi:
                    self.article_map.setdefault((loi, sub_art.lower()), []).append(i)
                self.by_article_num.setdefault(sub_art.lower(), []).append(i)

    def save(self, folder: str | os.PathLike = "index"):
        p = Path(folder)
        p.mkdir(parents=True, exist_ok=True)
        np.save(p / "embeddings.npy", self.emb)
        (p / "chunks.json").write_text(json.dumps(self.chunks, ensure_ascii=False), encoding="utf-8")

    @classmethod
    def load(cls, folder: str | os.PathLike | None = None) -> "Index":
        p = resolve_index_dir(folder)
        chunks_file = p / "chunks.json"
        emb_file = p / "embeddings.npy"
        if not chunks_file.exists() or not emb_file.exists():
            raise FileNotFoundError(
                f"Index introuvable dans '{p}'. Attendu : chunks.json et embeddings.npy."
            )
        chunks = json.loads(chunks_file.read_text(encoding="utf-8"))
        return cls(chunks, embeddings=np.load(emb_file))


def _allowed(idx: Index, chunk_id: int, law_filter: str | None) -> bool:
    if not law_filter:
        return True
    return idx.chunks[chunk_id].get("meta", {}).get("loi") == law_filter


def dense_search(idx: Index, query: str, k: int, offline: bool = False, law_filter: str | None = None) -> list[int]:
    emb = get_embedder(offline=offline)
    if emb is None:
        return []
    qv = emb.encode([query], normalize_embeddings=True).astype("float32")
    fetch_k = min(len(idx.chunks), k * 3 if law_filter else k)
    _, ids = idx.faiss.search(qv, fetch_k)
    res = [int(i) for i in ids[0] if i >= 0 and _allowed(idx, int(i), law_filter)]
    return res[:k]


def bm25_search(idx: Index, query: str, k: int, law_filter: str | None = None) -> list[int]:
    expanded = expand_legal_terms(query)
    s = idx.bm25.scores(tokenize(expanded, stem=True))
    order = np.argsort(-s)
    res = [int(i) for i in order if s[i] > 0 and _allowed(idx, int(i), law_filter)]
    return res[:k]


def ngram_search(idx: Index, query: str, k: int, law_filter: str | None = None) -> list[int]:
    expanded = expand_legal_terms(query)
    s = idx.ngram.scores(expanded)
    order = np.argsort(-s)
    res = [int(i) for i in order if s[i] > 0.05 and _allowed(idx, int(i), law_filter)]
    return res[:k]


def direct_article_search(idx: Index, query: str, law_filter: str | None = None) -> list[int]:
    """Renvoie en priorité les chunks correspondant à un numéro d'article cité dans la question."""
    refs = extract_direct_article_refs(query)
    hits = []
    for ref in refs:
        for i in idx.by_article_num.get(ref.lower(), []):
            if _allowed(idx, i, law_filter) and i not in hits:
                hits.append(i)
    return hits


def rrf(rankings: list[list[int]], top: int | None = None, k_const: int | None = None, weights: list[float] | None = None) -> list[int]:
    """Reciprocal Rank Fusion pondéré."""
    k_const = k_const or CONFIG["RRF_K"]
    scores: dict[int, float] = {}
    for idx_r, ranking in enumerate(rankings):
        w = weights[idx_r] if weights else 1.0
        for rank, doc_id in enumerate(ranking):
            scores[doc_id] = scores.get(doc_id, 0.0) + w / (k_const + rank + 1)
    order = sorted(scores, key=scores.get, reverse=True)
    return order[:top] if top else order


def _window_texts(chunk: dict, window_chars: int = 1200, stride: int = 800) -> list[str]:
    """Découpe un chunk long en fenêtres avec contexte hiérarchique pour le Cross-Encoder (max 512 tokens)."""
    ctx = chunk.get("ctx", "").strip()
    text = chunk["text"].strip()
    prefix = f"{ctx}\n" if ctx else ""
    if len(prefix) + len(text) <= window_chars:
        return [f"{prefix}{text}".strip()]
    windows = []
    start = 0
    while start < len(text):
        part = text[start : start + window_chars].strip()
        if part:
            windows.append(f"{prefix}{part}".strip())
        if start + window_chars >= len(text):
            break
        start += stride
    return windows


def rerank(
    idx: Index,
    query: str,
    ids: list[int],
    top: int,
    model: str | None = None,
    offline: bool = False,
) -> list[tuple[int, float | None]]:
    """Re-ranking contextuel (ctx + fenêtrage). Retourne [(id, score_ou_None)]."""
    if not ids:
        return []
    ce = get_cross_encoder(model, offline=offline)
    if ce is None:
        return [(i, None) for i in ids[:top]]
    pairs = []
    pair_owner = []
    for doc_id in ids:
        for win in _window_texts(idx.chunks[doc_id]):
            pairs.append((query, win))
            pair_owner.append(doc_id)
    scores = ce.predict(pairs)
    best_per_doc: dict[int, float] = {}
    for doc_id, sc in zip(pair_owner, scores):
        val = float(sc)
        if doc_id not in best_per_doc or val > best_per_doc[doc_id]:
            best_per_doc[doc_id] = val
    ranked = sorted(best_per_doc.items(), key=lambda x: -x[1])
    return ranked[:top]


def _lexical_relevance_ok(idx: Index, query: str, candidate_ids: list[int]) -> bool:
    """Garde-fou hors-sujet calibré lorsque le cross-encoder n'est pas disponible."""
    if not candidate_ids:
        return False
    if direct_article_search(idx, query):
        return True
    expanded = expand_legal_terms(query)
    q_tokens = set(tokenize(expanded, stem=True))
    if not q_tokens:
        return False
    bm25_scores = idx.bm25.scores(list(q_tokens))
    ng_scores = idx.ngram.scores(expanded)
    top_bm25 = max(float(bm25_scores[i]) for i in candidate_ids[:3])
    top_ng = max(float(ng_scores[i]) for i in candidate_ids[:3])
    max_overlap = max(
        sum(1 for t in q_tokens if any(doc_i == cid for doc_i, _ in idx.bm25.inverted.get(t, [])))
        for cid in candidate_ids[:3]
    )
    return (top_bm25 >= 12.5 and max_overlap >= 2) or (top_bm25 >= 14.0 and top_ng >= 0.26)


def retrieve(
    idx: Index,
    question: str,
    mode: str = "hybrid_rerank",
    k: int | None = None,
    variants: list[str] | None = None,
    reranker: str | None = None,
    offline: bool = False,
    law_filter: str | None = None,
) -> tuple[list[tuple[int, float | None]], str]:
    """Recherche hybride adaptative (online/offline). Retourne ([(id, score)], strategie_effective)."""
    k = k or CONFIG["K_FINAL"]
    kc = CONFIG["K_CANDIDATES"]
    queries = [question] + list(variants or [])
    expanded_query = expand_legal_terms(question)

    direct_ids = direct_article_search(idx, question, law_filter=law_filter)
    rankings: list[list[int]] = []
    weights: list[float] = []

    if direct_ids:
        rankings.append(direct_ids)
        weights.append(2.5)

    dense_used = False
    if mode in ("dense", "hybrid", "hybrid_rerank"):
        for q_idx, q in enumerate(queries):
            d_ids = dense_search(idx, q, kc, offline=offline, law_filter=law_filter)
            if d_ids:
                dense_used = True
                rankings.append(d_ids)
                weights.append(1.2 if q_idx == 0 else 0.5)

    if mode in ("bm25", "hybrid", "hybrid_rerank") or not dense_used:
        for q_idx, q in enumerate([expanded_query] + list(variants or [])):
            b_ids = bm25_search(idx, q, kc, law_filter=law_filter)
            if b_ids:
                rankings.append(b_ids)
                weights.append(1.1 if q_idx == 0 else 0.4)
        ng_ids = ngram_search(idx, expanded_query, kc, law_filter=law_filter)
        if ng_ids:
            rankings.append(ng_ids)
            weights.append(0.7)

    fused = rrf(rankings, top=kc, weights=weights)
    if not fused:
        return [], "empty"

    if mode == "hybrid_rerank":
        reranked = rerank(idx, question, fused, k, model=reranker, offline=offline)
        if reranked and reranked[0][1] is not None:
            # Préserve un match direct d'article demandé explicitement si le cross-encoder l'a gardé hors top
            present = {doc_id for doc_id, _ in reranked}
            for d_id in direct_ids[:2]:
                if d_id not in present:
                    reranked.insert(0, (d_id, 0.99))
            eff = "hybrid_rerank" if dense_used else "lexical_rerank"
            return reranked[:k], eff

    # Mode sans cross-encoder (ex. offline sans bge-reranker en cache)
    if not _lexical_relevance_ok(idx, question, fused):
        return [], "lexical_filtered_out"

    eff = "hybrid_fast" if dense_used else "lexical_offline"
    return [(i, None) for i in fused[:k]], eff


def _parse_referenced_articles(text: str) -> list[str]:
    """Extrait les numéros d'articles cités dans un texte de loi (ex: 'article 454', 'articles 608 et 609')."""
    refs = []
    for m in _CROSS_REF_RE.finditer(text):
        raw = m.group(1)
        # Gère les plages simples "34 à 37" -> 34, 35, 36, 37 (borné à 4 articles max)
        range_m = re.fullmatch(r"\s*(\d+)\s*à\s*(\d+)\s*", raw)
        if range_m:
            a, b = int(range_m.group(1)), int(range_m.group(2))
            if 0 < b - a <= 4:
                refs.extend(str(n) for n in range(a, b + 1))
                continue
        for part in re.split(r"\s*(?:,|et)\s*", raw):
            part = part.strip()
            art_m = re.fullmatch(r"(\d+)\s*(bis|ter|quater)?", part, re.IGNORECASE)
            if art_m:
                refs.append(normalize_article_num(art_m.group(1), art_m.group(2)))
    return list(dict.fromkeys(refs))


def resolve_cross_references(
    idx: Index,
    selected_ids: list[int],
    max_refs: int | None = None,
) -> list[int]:
    """Retourne les indices des articles cités par les extraits retenus (même loi) absents de la sélection."""
    max_refs = CONFIG["MAX_CROSS_REFS"] if max_refs is None else max_refs
    if max_refs <= 0:
        return []
    seen = set(selected_ids)
    added = []
    for doc_id in selected_ids:
        chunk = idx.chunks[doc_id]
        loi = chunk.get("meta", {}).get("loi")
        own_art = str(chunk.get("meta", {}).get("article") or "").lower()
        if not loi:
            continue
        for ref in _parse_referenced_articles(chunk["text"]):
            if ref.lower() == own_art:
                continue
            for target_id in idx.article_map.get((loi, ref.lower()), [])[:1]:
                if target_id not in seen:
                    seen.add(target_id)
                    added.append(target_id)
                    if len(added) >= max_refs:
                        return added
    return added
