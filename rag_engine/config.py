"""Configuration, prompts, dictionnaire de synonymes juridiques et résolution des chemins."""

import os
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent

CONFIG = {
    "EMBEDDING_MODEL": "BAAI/bge-m3",
    "CROSS_ENCODER_MODEL": "BAAI/bge-reranker-v2-m3",
    "CROSS_ENCODER_BASELINE": "antoinelouis/crossencoder-me5-small-mmarcoFR",
    "LLM_MODEL": os.getenv("GEMINI_MODEL", "gemini-3.1-flash-lite"),
    "LLM_FALLBACKS": [
        "gemini-3.5-flash-lite",
        "gemini-3.1-flash-lite",
        "gemini-3.5-flash",
        "gemma-4-26b-a4b-it",
    ],
    "RETRIEVAL_PROFILE": os.getenv("RETRIEVAL_PROFILE", "auto"),  # auto | full | light
    "OLLAMA_BASE_URL": os.getenv("OLLAMA_BASE_URL", "http://localhost:11434"),
    "OLLAMA_MODEL": os.getenv("OLLAMA_MODEL", ""),  # auto-détecté si vide
    "OLLAMA_PREFERRED_MODELS": [
        "qwen2.5:7b",
        "qwen2.5:3b",
        "gemma3:4b",
        "gemma2:2b",
        "llama3.2:3b",
        "mistral:7b",
        "phi3:mini",
    ],
    "GGUF_DIR": os.getenv("GGUF_DIR", str(BASE_DIR / "models")),
    "GGUF_N_CTX": 4096,
    "TEMPERATURE": 0.1,
    "MAX_OUTPUT_TOKENS": 2048,
    "DEFAULT_MODE": "hybrid_rerank",
    "PROVIDER_MODE": os.getenv("RAG_PROVIDER_MODE", "auto"),  # auto | online | offline
    "K_CANDIDATES": 24,
    "K_FINAL": 5,
    "MAX_CROSS_REFS": 2,
    "RERANK_THRESHOLD": 0.02,
    "RRF_K": 60,
    "N_QUERY_VARIANTS": 3,
    "CACHE_DIR": str(BASE_DIR / "llm_cache"),
}

SYSTEM_PROMPT = """Tu es CodeNum BJ, un assistant d'information juridique spécialisé dans le droit du numérique en République du Bénin (Code du numérique Loi n° 2017-20, Loi n° 2020-35 et Code pénal Loi n° 2018-16).

RÈGLES STRICTES :
1. Réponds UNIQUEMENT à partir des extraits de textes fournis dans le CONTEXTE. N'utilise aucune autre connaissance juridique ni aucune loi étrangère.
2. Explique de façon claire, précise, structurée et CONCISE (va droit au but, sans recopier intégralement les longs articles).
3. Cite la source exacte entre crochets pour chaque règle : [Loi, Article N].
4. Ne modifie JAMAIS les durées de peines ni les montants d'amendes : reproduis-les fidèlement.
5. Si le contexte ne contient pas la réponse, réponds exactement : « Je ne trouve pas de disposition correspondante dans les textes dont je dispose. »
6. Présente ta réponse de manière sobre et professionnelle, avec des titres courts :
   Ce que dit la loi
   (explication claire en 2 à 5 phrases précises)

   Sanctions ou recours
   (uniquement s'ils figurent dans le contexte, en puces brèves)

   Limites
   (1 à 2 phrases sur ce que les extraits ne couvrent pas)
7. Termine par une courte phrase discrète : « Information générale, qui ne remplace pas l'avis d'un professionnel du droit. »"""

REFUSAL = (
    "Je ne trouve pas de disposition correspondante dans les textes dont je dispose. "
    "Essayez de reformuler votre question avec plus de précisions sur le droit béninois "
    "ou consultez un professionnel du droit."
)

DISCLAIMER = (
    "Information générale fondée uniquement sur les textes indexés (Code du numérique et Code pénal du Bénin). "
    "Elle ne constitue pas un avis juridique personnalisé."
)

# Correspondances déterministes entre langage courant du citoyen et vocabulaire juridique béninois.
# Permet de combler l'écart lexical sans appel LLM ni risque d'hallucination.
LEGAL_SYNONYMS = {
    "photo": "image photographie representation personne lieu prive",
    "photos": "image photographie representation personne lieu prive",
    "video": "image enregistrement captation transmission lieu prive",
    "filmer": "fixer enregistrer transmettre image lieu prive consentement",
    "publier": "transmettre diffuser publier reseau communication electronique",
    "facebook": "reseau communication electronique systeme informatique internet public",
    "whatsapp": "communication electronique message systeme informatique",
    "instagram": "reseau communication electronique systeme informatique internet",
    "tiktok": "reseau communication electronique systeme informatique internet",
    "reseaux": "reseau communication electronique systeme informatique public",
    "internet": "reseau communication electronique systeme informatique",
    "pirater": "acces sans droit systeme informatique donnees maintien frauduleux",
    "piratage": "acces sans droit systeme informatique atteinte integrite donnees",
    "hacker": "acces sans droit systeme informatique atteinte integrite",
    "compte": "systeme informatique donnees identification acces",
    "email": "courrier electronique message donnees systeme informatique",
    "mail": "courrier electronique message donnees systeme informatique",
    "harcelement": "harceler communication electronique contraindre intimider detresse",
    "harceler": "harceler communication electronique contraindre intimider detresse",
    "menace": "menacer intimider communication electronique",
    "injure": "injure diffamation infraction presse moyen communication electronique",
    "diffamation": "diffamation injure infraction presse moyen communication electronique",
    "insulte": "injure outrage moyen communication electronique",
    "fake": "fausse information nouvelle initie relaie",
    "fausse": "fausse information nouvelle initie relaie",
    "rumeur": "fausse information nouvelle initie relaie",
    "intime": "intimite vie privee image pornographique lieu prive",
    "intimes": "intimite vie privee image pornographique lieu prive",
    "nude": "image caractere pornographique intimite vie privee",
    "sextape": "image enregistrement caractere pornographique vie privee",
    "usurpation": "usurper identite tiers donnees identification",
    "identite": "usurper identite donnees identification tiers",
    "arnaque": "escroquerie tromperie fraude systeme informatique",
    "escroquerie": "escroquerie fraude tromperie donnees identification",
    "supprimer": "effacement suppression rectification donnees caractere personnel",
    "effacer": "effacement suppression rectification donnees caractere personnel",
    "camera": "videoprotection videosurveillance captation image traitement donnees",
    "cameras": "videoprotection videosurveillance captation image traitement donnees",
    "surveillance": "videosurveillance traitement donnees controle employe",
    "employe": "travailleur salarie employe lieu travail traitement",
    "employeur": "employeur responsable traitement lieu travail",
    "mineur": "mineur enfant jeunesse pornographique age 16 ans",
    "enfant": "mineur enfant jeunesse pornographique responsabilite parentale",
    "signature": "signature electronique certificat qualifie ecrit",
    "donnees": "donnees caractere personnel traitement responsable consentement",
    "apdp": "autorite protection donnees caractere personnel apdp controle",
    "autorite": "autorite protection donnees apdp controle administrative",
    "operateur": "operateur fournisseur service communication electronique trafic",
    "connexion": "donnees trafic connexion conservation identification operateur",
}


def resolve_index_dir(folder: str | os.PathLike | None = None) -> Path:
    """Trouve le dossier contenant chunks.json et embeddings.npy (index/ ou racine du projet)."""
    candidates = []
    if folder:
        candidates.append(Path(folder))
    candidates.extend([BASE_DIR / "index", BASE_DIR, Path("index"), Path(".")])
    for cand in candidates:
        if (cand / "chunks.json").exists() and (cand / "embeddings.npy").exists():
            return cand
    return Path(folder) if folder else (BASE_DIR / "index")
