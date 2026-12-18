# ⚖️ CodeNum BJ — Assistant RAG « Lois numériques du Bénin »

**CodeNum BJ** est un assistant conversationnel d'information juridique sur le droit du numérique en République du Bénin, conçu selon une architecture **RAG stricte (Retrieval-Augmented Generation)** et **Hybride En ligne & 100 % Hors ligne**.

> ⚠️ Information générale fondée uniquement sur les textes officiels indexés. Elle ne remplace pas l'avis d'un avocat ou d'un professionnel du droit.

---

## 📚 Corpus juridique inclus (`1 709` extraits indexés)
1. **Loi n° 2017-20 du 20 avril 2018** portant Code du numérique en République du Bénin (`CODE-DU-NUMERIQUE`, 693 chunks).
2. **Loi n° 2018-16** portant Code pénal en République du Bénin (`le-nouveau-code-penal-2018`, 1 012 chunks).
3. **Loi n° 2020-35 du 06 janvier 2021** modifiant la loi n° 2017-20 (`LOI-2020-35-CODE-NUMERIQUE`, 4 chunks : réforme ARCEP et APDP).

---

## 🏗️ Architecture & Fonctionnalités

```text
Questions (Web Next.js PWA / APK Android Flutter / CLI)
   │
   ├──► En ligne (avec connexion + serveur FastAPI) :
   │       └─► Recherche Hybride (FAISS + BM25 lemmatisé + N-grammes + Synonymes juridiques)
   │       └─► Re-ranking Cross-Encoder (BAAI/bge-reranker-v2-m3) + Seuil hors-sujet
   │       └─► Résolution automatique des renvois d'articles (ex: Art. 610 -> Art. 608)
   │       └─► Génération streaming : Google Gemini (Online) ↔ Ollama / GGUF / Extractif (Offline)
   │       └─► Vérification des citations (anti-hallucination)
   │
   └──► 100 % Hors ligne (sans Internet ni serveur sur Mobile / Navigateur PWA) :
           └─► Base juridique embarquée (chunks.json) + BM25 local + synonymes + renvois + extractif
```

### Fonctionnalités clés
- **Authentification & Profil** : Inscription et connexion (Email/Mot de passe + **Google Sign-In**) avec collecte du **Nom**, **Prénom** et **Date de naissance** (fonctionne aussi en cache local hors ligne).
- **Mémoire conversationnelle** : prise en compte du contexte des questions de suivi.
- **Thème « Émeraude Souveraine & Or »** avec bascule **Mode Sombre / Mode Clair** sur Web et Android.

---

## 📁 Structure du dépôt

| Dossier / Fichier | Rôle |
|---|---|
| `rag_engine/` | Cœur RAG modulaire (`config.py`, `corpus.py`, `retrieval.py`, `llm_router.py`, `auth.py`) |
| `rag_core.py` | Point d'entrée compatible notebook et CLI (`python rag_core.py "..."`) |
| `api.py` | Backend **FastAPI** (Auth + Google Sign-In + RAG Streaming SSE + Consultation d'articles) |
| `web/` | Application Web **Next.js + Tailwind PWA** prête pour **Vercel** (avec mode hors ligne) |
| `mobile/` | Application Android **Flutter** (MVVM) pour générer l'**APK** (Online + 100 % Offline) |
| `corpus/` | Textes ajoutés (dont `LOI-2020-35-CODE-NUMERIQUE.pdf` et `.txt`) |
| `chunks.json`, `embeddings.npy` | Index vectoriel et textuel complet (`1 709` extraits) |
| `eval_questions.json` | Jeu de test annoté (questions couvertes + hors sujet) |
| `tests/test_rag.py` | Suite de tests `pytest` (RAG, hors ligne, renvois, auth, API FastAPI) |
| `scripts/prepare_offline.py` | Pré-télécharge les modèles HuggingFace / GGUF pour un serveur 100 % hors ligne |
| `Dockerfile` | Déploiement du backend FastAPI (Hugging Face Spaces, Render, Railway) |

---

## 🚀 Installation & Lancement

### 1. Backend API FastAPI (Python)
```bash
python -m venv .venv
# Windows : .venv\Scripts\activate | Linux/Mac : source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env   # Ajoutez GEMINI_API_KEY et GOOGLE_CLIENT_ID
uvicorn api:app --host 0.0.0.0 --port 8000
```
- **Préparer un serveur IA 100 % hors ligne** : installez [Ollama](https://ollama.com) (`ollama pull qwen2.5:3b`) ou exécutez `python scripts/prepare_offline.py --with-gguf`.
- **Lancer les tests** : `python -m pytest -v tests/test_rag.py`

### 2. Application Web Next.js PWA (Vercel & Hors ligne)
```bash
cd web
npm install
cp .env.example .env.local   # NEXT_PUBLIC_API_URL=http://localhost:8000 (ou URL API en ligne)
npm run dev
```
Pour déployer sur **Vercel** : sélectionnez le dossier racine `web/` et définissez `NEXT_PUBLIC_API_URL` (et optionnellement `NEXT_PUBLIC_GOOGLE_CLIENT_ID`).

### 3. Application Android Flutter (APK)
```bash
cd mobile
flutter pub get
flutter build apk --release
```
L'APK est généré dans `mobile/build/app/outputs/flutter-apk/app-release.apk`.

---

## 👥 Équipe
- **ADOGOUN Déo Gracias Mahugnon**
- **BIAHOU Ahossou Junior Marie-Clémenceau**
- **GNONHOSSOU Gildas Mahugnon**
- **QUENUM Mahulahen Eustache Ornel**
- *Encadrant* : Ing. LANMAYIKPOHOUE Sèdofi Hope
