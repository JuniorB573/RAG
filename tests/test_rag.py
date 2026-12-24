"""Tests unitaires et d'intégration pour CodeNum BJ (RAG, Offline, Renvois, Auth, API)."""

import json
import sys
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from rag_engine import (  # noqa: E402
    Index,
    answer,
    chunk_by_article,
    contextualize_question,
    expand_legal_terms,
    extractive_answer,
    resolve_cross_references,
    retrieve,
    verify_citations,
)
from rag_engine.auth import login_user, register_user, update_user_profile, verify_token  # noqa: E402


@pytest.fixture(scope="module")
def real_index():
    return Index.load()


def test_chunk_by_article_extracts_heading_context():
    sample = (
        "Article 1er : Objet\nLa présente loi régit le numérique.\n"
        "CHAPITRE IV : ATTEINTES À LA VIE PRIVÉE\n"
        "Article 574 : Atteinte à la vie privée\nEst puni de 5 ans d'emprisonnement."
    )
    chunks = chunk_by_article("CODE-DU-NUMERIQUE", sample)
    assert len(chunks) == 2
    assert chunks[0]["meta"]["article"] == "1"
    assert chunks[1]["meta"]["article"] == "574"
    assert "CHAPITRE IV" in chunks[1]["ctx"]


def test_synonym_expansion_and_offline_retrieval(real_index):
    expanded = expand_legal_terms("Ma photo publiée sur Facebook sans accord")
    assert "image" in expanded
    assert "systeme informatique" in expanded

    hits, strat = retrieve(real_index, "Quelqu'un a publié ma photo sur Facebook sans mon accord", mode="bm25", offline=True)
    assert hits, f"Aucun résultat trouvé ({strat})"
    top_articles = {real_index.chunks[i]["meta"]["article"] for i, _ in hits}
    assert "574" in top_articles or "576" in top_articles or "610" in top_articles


def test_direct_article_lookup(real_index):
    hits, _ = retrieve(real_index, "Que dit l'article 550 du Code du numérique ?", mode="bm25", offline=True)
    assert hits
    assert real_index.chunks[hits[0][0]]["meta"]["article"] == "550"


def test_cross_reference_resolution(real_index):
    # Article 517 du Code du numérique renvoie à l'article 454 ; Article 610 du Code pénal renvoie à 608
    art_610_ids = real_index.article_map.get(("le-nouveau-code-penal-2018", "610"))
    assert art_610_ids
    refs = resolve_cross_references(real_index, [art_610_ids[0]], max_refs=2)
    ref_articles = {real_index.chunks[i]["meta"]["article"] for i in refs}
    assert "608" in ref_articles


def test_off_topic_guardrail_offline(real_index):
    for off_q in [
        "Quelle est la recette du riz au gras ?",
        "Qui a gagné la Coupe du monde de football 2022 ?",
        "Comment configurer un serveur DNS sous Ubuntu ?",
    ]:
        res = answer(real_index, off_q, mode="bm25", provider_mode="offline")
        assert res["refused"] is True, f"Aurait dû refuser : {off_q}"
        assert res["sources"] == []


def test_loi_2020_35_indexed_and_searchable(real_index):
    hits, _ = retrieve(
        real_index,
        "Combien de membres composent l'APDP selon l'article 464 nouveau de la loi 2020-35 ?",
        mode="bm25",
        offline=True,
    )
    assert hits
    lois_found = {real_index.chunks[i]["meta"]["loi"] for i, _ in hits}
    assert "LOI-2020-35-CODE-NUMERIQUE" in lois_found


def test_followup_contextualization():
    history = [{"role": "user", "content": "Quelqu'un a publié ma photo sur Facebook sans accord"}]
    q = contextualize_question("Et si la victime est mineure ?", history)
    assert "photo" in q and "mineure" in q
    unrelated = contextualize_question("je t'aime", history)
    assert unrelated == "je t'aime"


def test_citation_verification():
    sources = [{"loi": "CODE-DU-NUMERIQUE", "article": "574", "label": "CODE-DU-NUMERIQUE, Article 574", "text": "..."}]
    ok = verify_citations("Selon [CODE-DU-NUMERIQUE, Article 574], c'est interdit.", sources)
    bad = verify_citations("Selon [CODE-DU-NUMERIQUE, Article 999], c'est interdit.", sources)
    assert ok["all_verified"] is True
    assert bad["all_verified"] is False
    assert "999" in bad["ungrounded"]


def test_extractive_answer_formats_sanctions():
    sources = [
        {
            "label": "CODE-DU-NUMERIQUE, Article 574",
            "loi": "CODE-DU-NUMERIQUE",
            "article": "574",
            "text": "Est puni de cinq (5) ans d'emprisonnement et de vingt-cinq millions de francs CFA d'amende quiconque porte atteinte à la vie privée.",
            "is_cross_ref": False,
        }
    ]
    txt = extractive_answer("photo sans accord", sources)
    assert "Ce que dit la loi" in txt
    assert "Sanctions" in txt
    assert "574" in txt


def test_auth_register_login_and_profile(tmp_path):
    db = tmp_path / "test_users.db"
    reg = register_user(
        email="afi@example.bj",
        password="secret123",
        nom="KOUASSI",
        prenom="Afi",
        date_naissance="2001-05-14",
        db_path=db,
    )
    assert reg["user"]["profile_complete"] is True
    payload = verify_token(reg["token"])
    assert payload is not None and payload["email"] == "afi@example.bj"

    log = login_user("afi@example.bj", "secret123", db_path=db)
    assert log["user"]["nom"] == "KOUASSI"

    updated = update_user_profile(reg["user"]["id"], "KOUASSI-B", "Afi", "2001-05-14", lang="en", db_path=db)
    assert updated["nom"] == "KOUASSI-B"
    assert updated["lang"] == "en"


def test_english_offline_retrieval_and_extractive_answer(real_index):
    res = answer(
        real_index,
        "What is the penalty for cyber harassment by electronic message?",
        mode="bm25",
        provider_mode="offline",
        lang="en",
    )
    assert res["refused"] is False
    assert res["sources"]
    assert "What Benin law says" in res["answer"] or "Penalties" in res["answer"]


def test_eval_retrieval_offline_quality(real_index):
    eval_data = json.loads((ROOT / "eval_questions.json").read_text(encoding="utf-8"))["questions"]
    in_scope = [q for q in eval_data if q["type"] == "in_scope"]
    hits_at_5 = 0
    for q in in_scope:
        hits, _ = retrieve(real_index, q["question"], mode="bm25", k=5, offline=True)
        found = {f"{real_index.chunks[i]['meta']['loi']}::{real_index.chunks[i]['meta']['article']}" for i, _ in hits}
        if found & set(q["expected"]):
            hits_at_5 += 1
    rate = hits_at_5 / len(in_scope)
    assert rate >= 0.70, f"Hit@5 offline trop faible : {rate:.2f}"


def test_fastapi_endpoints(tmp_path, monkeypatch):
    import rag_engine.auth as auth_mod

    monkeypatch.setattr(auth_mod, "DB_PATH", tmp_path / "api_users.db")
    import api as api_mod

    with TestClient(api_mod.app) as client:
        h = client.get("/api/health")
        assert h.status_code == 200
        assert h.json()["chunks_count"] >= 1705

        reg = client.post(
            "/api/auth/register",
            json={
                "email": "test@codenum.bj",
                "password": "password123",
                "nom": "GNONHOSSOU",
                "prenom": "Gildas",
                "date_naissance": "2000-01-15",
                "lang": "en",
            },
        )
        assert reg.status_code == 200
        assert reg.json()["user"]["lang"] == "en"
        token = reg.json()["token"]

        me = client.get("/api/auth/me", headers={"Authorization": f"Bearer {token}"})
        assert me.status_code == 200
        assert me.json()["user"]["prenom"] == "Gildas"
        assert me.json()["user"]["lang"] == "en"

        # Simulate container DB reset while keeping same JWT token
        monkeypatch.setattr(auth_mod, "DB_PATH", tmp_path / "fresh_after_deploy.db")
        upd = client.put(
            "/api/auth/profile",
            headers={"Authorization": f"Bearer {token}"},
            json={
                "nom": "GNONHOSSOU",
                "prenom": "Gildas",
                "date_naissance": "2000-01-15",
                "lang": "fr",
            },
        )
        assert upd.status_code == 200
        assert upd.json()["user"]["lang"] == "fr"

        art = client.get("/api/articles/CODE-DU-NUMERIQUE/550")
        assert art.status_code == 200
        assert "550" in art.json()["text"]

        chat = client.post(
            "/api/chat",
            json={
                "question": "Quelle est la sanction du harcèlement par message électronique ?",
                "provider_mode": "offline",
                "lang": "fr",
                "history": [],
            },
        )
        assert chat.status_code == 200
        body = chat.json()
        assert body["refused"] is False
        assert any(s["article"] == "550" for s in body["sources"])

        chat_en = client.post(
            "/api/chat",
            json={
                "question": "Someone published my photo on Facebook without consent",
                "provider_mode": "offline",
                "lang": "en",
                "history": [],
            },
        )
        assert chat_en.status_code == 200
        body_en = chat_en.json()
        assert body_en["refused"] is False
        assert body_en["sources"]

        bad_empty = client.post(
            "/api/chat",
            json={"question": "   ", "provider_mode": "offline", "lang": "fr", "history": []},
        )
        assert bad_empty.status_code == 422

        created_share = client.post(
            "/api/share",
            json={
                "title": "Harcèlement en ligne",
                "lang": "fr",
                "author_name": "Junior BIAHOU",
                "messages": [
                    {"id": "u1", "role": "user", "content": "Quelle sanction ?"},
                    {
                        "id": "a1",
                        "role": "assistant",
                        "content": "Article 550 du Code du numérique.",
                        "sources": [
                            {
                                "label": "CODE-DU-NUMERIQUE, Article 550",
                                "loi": "CODE-DU-NUMERIQUE",
                                "article": "550",
                                "text": "Texte officiel...",
                            }
                        ],
                    },
                ],
            },
        )
        assert created_share.status_code == 200
        sid = created_share.json()["share_id"]
        assert len(sid) <= 10
        fetched_share = client.get(f"/api/share/{sid}")
        assert fetched_share.status_code == 200
        assert fetched_share.json()["title"] == "Harcèlement en ligne"
        assert len(fetched_share.json()["messages"]) == 2


def test_photo_ocr_and_analysis_fallback(monkeypatch):
    import rag_engine.llm_router as router_mod

    monkeypatch.setattr(
        router_mod,
        "_orient_and_ocr",
        lambda b, m="image/jpeg": (b, m, "Article 550 harcelement electronique"),
    )
    monkeypatch.setattr(router_mod, "_has_internet", lambda: False)
    q, vis, imgs = router_mod._analyze_photo_for_rag(
        (b"fakeimg", "image/jpeg"),
        "Analyse cette photo selon le droit du numérique et le Code pénal du Bénin.",
    )
    assert "Article 550" in q
    assert "Texte OCR extrait" in vis
    assert len(imgs) == 1

    monkeypatch.setattr(
        router_mod,
        "_orient_and_ocr",
        lambda b, m="image/jpeg": (b, m, ""),
    )
    monkeypatch.setattr(router_mod, "_ocr_image_bytes", lambda _b: "")
    q2, vis2, imgs2 = router_mod._analyze_photo_for_rag(
        (b"portrait", "image/jpeg"),
        "Analyse cette photo selon le droit du numérique et le Code pénal du Bénin.",
    )
    assert q2 == ""
    assert "aucun texte" in vis2.lower()
    assert len(imgs2) == 1

    assert router_mod.is_followup_question("Je n'ai pas bien compris\nFaut m'expliquer ça de manière simple")
    ctx_q = router_mod.contextualize_question(
        "Je n'ai pas bien compris\nFaut m'expliquer ça de manière simple",
        [{"role": "user", "content": "Publication diffamatoire sur Facebook sans accord"}],
    )
    assert "Facebook" in ctx_q
