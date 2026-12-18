"""Script de préparation du mode 100 % hors ligne.

Télécharge et met en cache localement :
1. Les modèles HuggingFace d'embedding (BAAI/bge-m3) et de re-ranking (BAAI/bge-reranker-v2-m3)
2. Optionnellement, vérifie Ollama ou indique comment télécharger un modèle GGUF léger dans models/.
"""

import argparse
from pathlib import Path

from huggingface_hub import snapshot_download

from rag_engine import CONFIG, get_runtime_status


def main():
    parser = argparse.ArgumentParser(description="Prépare les modèles locaux pour le mode 100 % hors ligne")
    parser.add_argument("--with-gguf", action="store_true", help="Télécharge aussi un GGUF Qwen2.5-1.5B léger (~1,1 Go)")
    args = parser.parse_args()

    for repo in [CONFIG["EMBEDDING_MODEL"], CONFIG["CROSS_ENCODER_MODEL"]]:
        print(f"Téléchargement / vérification du cache HuggingFace : {repo} ...")
        path = snapshot_download(repo_id=repo)
        print(f"  OK -> {path}")

    if args.with_gguf:
        models_dir = Path(CONFIG["GGUF_DIR"])
        models_dir.mkdir(parents=True, exist_ok=True)
        gguf_repo = "Qwen/Qwen2.5-1.5B-Instruct-GGUF"
        gguf_file = "qwen2.5-1.5b-instruct-q4_k_m.gguf"
        print(f"Téléchargement du modèle GGUF {gguf_repo}/{gguf_file} ...")
        from huggingface_hub import hf_hub_download

        downloaded = hf_hub_download(
            repo_id=gguf_repo,
            filename=gguf_file,
            local_dir=str(models_dir),
        )
        print(f"  GGUF prêt -> {downloaded}")

    print("\nÉtat actuel des moteurs :")
    print(get_runtime_status())


if __name__ == "__main__":
    main()
