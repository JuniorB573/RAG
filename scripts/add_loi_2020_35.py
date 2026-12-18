"""Ajoute la Loi n° 2020-35 du 06 janvier 2021 à la base nettoyée existante (chunks.json + embeddings.npy)."""

import json
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from rag_engine import build_chunks, get_embedder, search_text  # noqa: E402

CORPUS_DIR = ROOT / "corpus"
LOI_NAME = "LOI-2020-35-CODE-NUMERIQUE"


def main():
    txt_path = CORPUS_DIR / f"{LOI_NAME}.txt"
    if not txt_path.exists():
        raise FileNotFoundError(f"Fichier introuvable : {txt_path}")
    text = txt_path.read_text(encoding="utf-8")

    new_chunks = build_chunks({LOI_NAME: text}, strategy="article")
    for c in new_chunks:
        if not c.get("ctx"):
            c["ctx"] = "Loi n° 2020-35 du 06 janvier 2021 modifiant la loi n° 2017-20 portant Code du numérique (ARCEP, APDP)"
    print(f"Chunks extraits pour {LOI_NAME} : {len(new_chunks)}")
    if not new_chunks:
        raise RuntimeError("Aucun article détecté pour la Loi 2020-35.")

    chunks_file = ROOT / "chunks.json"
    emb_file = ROOT / "embeddings.npy"

    existing_chunks = json.loads(chunks_file.read_text(encoding="utf-8"))
    existing_emb = np.load(emb_file)

    keep_idx = [i for i, c in enumerate(existing_chunks) if c.get("meta", {}).get("loi") != LOI_NAME]
    base_chunks = [existing_chunks[i] for i in keep_idx]
    base_emb = existing_emb[keep_idx]

    embedder = get_embedder(offline=False)
    if embedder is None:
        raise RuntimeError("Impossible de charger BAAI/bge-m3 pour vectoriser la Loi 2020-35.")

    print("Calcul des embeddings BAAI/bge-m3 pour les nouveaux chunks...")
    new_emb = embedder.encode(
        [search_text(c) for c in new_chunks],
        normalize_embeddings=True,
        batch_size=16,
        show_progress_bar=True,
    )
    new_emb = np.asarray(new_emb, dtype="float32")

    merged_chunks = base_chunks + new_chunks
    merged_emb = np.vstack([base_emb, new_emb]).astype("float32")

    chunks_file.write_text(json.dumps(merged_chunks, ensure_ascii=False), encoding="utf-8")
    np.save(emb_file, merged_emb)

    for target in [ROOT / "web" / "public" / "data" / "chunks.json", ROOT / "mobile" / "assets" / "chunks.json"]:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(json.dumps(merged_chunks, ensure_ascii=False), encoding="utf-8")

    print(f"Terminé : {len(merged_chunks)} chunks au total, embeddings shape={merged_emb.shape}")


if __name__ == "__main__":
    main()
