"""Chargement du corpus juridique, nettoyage PDF et découpage par article."""

import re
from collections import Counter
from pathlib import Path

CORPUS_REPORT: dict[str, dict] = {}

_COMMON = frozenset(
    "de la le les des du et en un une que qui est dans pour par sur au aux ou ne pas plus se sa son ses "
    "ce cette il elle a à l d".split()
)

ARTICLE_RE = re.compile(
    r"(?m)^[ \t]*(?:Article|ARTICLE|Art\.)[ \t]+(?P<num>premier|1er|\d+)(?P<suf>[ \t]*(?:bis|ter|quater))?\b[^\n]*"
)

HEADING_RE = re.compile(r"(?m)^[ \t]*(?:LIVRE|TITRE|CHAPITRE|SECTION|SOUS-SECTION|PARTIE)\b.*$")


def text_quality(text: str) -> dict:
    """Indicateurs d'une extraction saine : part de mots français courants (~0,3 attendu) et caractères de contrôle."""
    words = re.findall(r"[A-Za-zÀ-ÿ]+", text)
    ctrl = sum(1 for ch in text if ord(ch) < 32 and ch not in "\n\r\t")
    common = sum(w.lower() in _COMMON for w in words) / len(words) if words else 0.0
    return {"mots_courants": round(common, 3), "car_controle": ctrl}


def _decode_segment(seg: str) -> str:
    """Décode un segment dont les glyphes sont décalés (police sans table Unicode)."""
    if seg.isdigit():
        return seg
    if not any(ch.isalpha() for ch in seg) and all(ord(ch) >= 32 for ch in seg):
        return seg
    lower = sum(ch.islower() and ch.isascii() for ch in seg)
    if lower and lower / len(seg) >= 0.4:
        return seg
    out = []
    for ch in seg:
        o = ord(ch)
        if ch.islower() and ch.isascii():
            out.append(ch)
        elif o == 0x335:
            out.append("’")
        elif 3 <= o <= 97:
            out.append(chr(o + 29))
        elif 160 <= o <= 200:
            out.append(chr(o + 62))
        else:
            out.append(ch)
    return "".join(out)


def repair_shifted_text(text: str) -> tuple[str, int]:
    """Répare les lignes corrompues repérées par le glyphe \\x03."""
    out, n = [], 0
    for line in text.split("\n"):
        if "\x03" not in line:
            out.append(line)
            continue
        n += 1
        pieces = re.split(r"([ \x03]+)", line)
        out.append(
            "".join(
                " " if ("\x03" in pc) else (pc if re.fullmatch(r"[ \t]+", pc) else _decode_segment(pc))
                for pc in pieces
            )
        )
    return "\n".join(out), n


def _drop_running_lines(text: str, min_count: int = 30, min_len: int = 25) -> tuple[str, int]:
    """Supprime les en-têtes / pieds de page répétés."""
    norm = lambda l: re.sub(r"\d+", "#", re.sub(r"\s+", " ", l.strip()))
    lines = text.split("\n")
    cnt = Counter(norm(l) for l in lines if l.strip())
    bad = {k for k, v in cnt.items() if v >= min_count and len(k) >= min_len and not k.lower().startswith("article")}
    kept = [l for l in lines if norm(l) not in bad]
    return "\n".join(kept), len(lines) - len(kept)


def _clean(text: str) -> str:
    """Nettoyage léger du texte extrait des PDF."""
    text = text.replace("\r", "")
    text = re.sub(r"-\n(?=[a-zà-ÿ])", "", text)
    text = re.sub(r"[ \t]+", " ", text)
    text = re.sub(r"\n{3,}", "\n\n", text)
    return text.strip()


def load_corpus(folder: str = "corpus") -> dict[str, str]:
    """Charge tous les .pdf / .txt / .md d'un dossier et remplit CORPUS_REPORT."""
    laws = {}
    for p in sorted(Path(folder).iterdir()):
        suffix = p.suffix.lower()
        if suffix == ".pdf":
            from pypdf import PdfReader

            reader = PdfReader(str(p))
            text = "\n".join((pg.extract_text() or "") for pg in reader.pages)
        elif suffix in (".txt", ".md"):
            text = p.read_text(encoding="utf-8")
        else:
            continue
        text, n_rep = repair_shifted_text(text)
        text, n_drop = _drop_running_lines(text)
        text = _clean(text)
        laws[p.stem] = text
        CORPUS_REPORT[p.stem] = {
            "caracteres": len(text),
            "lignes_reparees": n_rep,
            "lignes_repetitives_supprimees": n_drop,
            **text_quality(text),
        }
    return laws


def normalize_article_num(num: str, suf: str | None = None) -> str:
    """Normalise un numéro d'article ('premier'/'1er' -> '1', '5 bis' -> '5bis')."""
    n = "1" if num.lower() in ("premier", "1er") else num
    return n + (re.sub(r"\s+", "", suf).lower() if suf else "")


def _split_long(text: str, size: int, overlap: int) -> list[str]:
    if len(text) <= size:
        return [text]
    parts, start = [], 0
    while start < len(text):
        end = min(start + size, len(text))
        if end < len(text):
            cut = text.rfind("\n", start + size // 2, end)
            if cut == -1:
                cut = text.rfind(" ", start + size // 2, end)
            if cut != -1:
                end = cut
        parts.append(text[start:end].strip())
        if end >= len(text):
            break
        start = max(end - overlap, start + 1)
    return parts


def chunk_by_article(law: str, text: str, max_chars: int = 2500, overlap: int = 250) -> list[dict]:
    """Découpe un texte de loi par article avec contexte hiérarchique (Livre/Titre/Chapitre)."""
    matches = list(ARTICLE_RE.finditer(text))
    chunks, ctx = [], ""
    for i, m in enumerate(matches):
        end = matches[i + 1].start() if i + 1 < len(matches) else len(text)
        body = text[m.start() : end].strip()
        h = HEADING_RE.search(body)
        next_ctx = ctx
        if h:
            next_ctx = re.sub(r"\s+", " ", body[h.start() :]).strip()[:300]
            body = body[: h.start()].rstrip()
        art = normalize_article_num(m.group("num"), m.group("suf"))
        meta = {"loi": law, "article": art, "strategy": "article"}
        for j, part in enumerate(_split_long(body, max_chars, overlap)):
            txt = part if j == 0 else f"Article {art} (suite)\n{part}"
            chunks.append({"text": txt, "meta": dict(meta), "ctx": ctx})
        ctx = next_ctx
    return chunks


def chunk_fixed(law: str, text: str, size: int = 1500, overlap: int = 300) -> list[dict]:
    """Baseline : découpage en fenêtres de taille fixe."""
    return [
        {"text": p, "meta": {"loi": law, "article": None, "strategy": "fixed"}, "ctx": ""}
        for p in _split_long(text, size, overlap)
    ]


def build_chunks(laws: dict[str, str], strategy: str = "article") -> list[dict]:
    fn = chunk_by_article if strategy == "article" else chunk_fixed
    out = []
    for law, text in laws.items():
        out.extend(fn(law, text))
    return out
