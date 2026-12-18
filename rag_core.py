"""rag_core.py — Point d'entrée unique du pipeline RAG « Lois numériques du Bénin ».

Réexporte l'ensemble des composants de `rag_engine` pour préserver la compatibilité avec le
notebook, le CLI et l'API FastAPI.
"""

import argparse
import json

from rag_engine import *  # noqa: F401, F403
from rag_engine import CONFIG, Index, answer, get_runtime_status


def main():
    parser = argparse.ArgumentParser(description="Assistant RAG — Lois numériques du Bénin (Online & Offline)")
    parser.add_argument("question", nargs="*", help="Question juridique en français")
    parser.add_argument("--mode", choices=["auto", "online", "offline"], default="auto", help="Mode de génération")
    parser.add_argument("--law", default=None, help="Filtrer sur une loi (ex: CODE-DU-NUMERIQUE)")
    parser.add_argument("--status", action="store_true", help="Afficher l'état des moteurs disponibles")
    args = parser.parse_args()

    if args.status:
        print(json.dumps(get_runtime_status(), indent=2, ensure_ascii=False))
        return

    q = " ".join(args.question).strip() or input("Question : ").strip()
    idx = Index.load()
    result = answer(idx, q, provider_mode=args.mode, law_filter=args.law)
    print(f"\n[{result.get('provider')} | {result.get('model')} | retrieval={result.get('retrieval_strategy')}]\n")
    print(result["answer"])
    print("\nSources :")
    for s in result["sources"]:
        tag = " (renvoi)" if s.get("is_cross_ref") else ""
        sc = f"{s['score']:.3f}" if s.get("score") is not None else "-"
        print(f" - {s['label']}{tag} [score={sc}]")
    print(f"\nLatence : {result['latency_s']:.2f}s")


if __name__ == "__main__":
    main()
