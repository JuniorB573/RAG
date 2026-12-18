import { AppLang, SourceItem } from "./types";

interface RawChunk {
  text: string;
  ctx?: string;
  meta: {
    loi: string;
    article?: string | null;
    strategy?: string;
  };
}

const STOPWORDS = new Set([
  "le", "la", "les", "de", "du", "des", "un", "une", "et", "en", "a", "au", "aux", "ce", "ces",
  "que", "qui", "quoi", "dans", "par", "pour", "sur", "avec", "est", "sont", "il", "elle", "ils",
  "elles", "on", "se", "sa", "son", "ses", "ou", "ne", "pas", "plus", "comment", "quel", "quelle",
  "the", "is", "are", "what", "how", "can", "my", "someone", "for", "with", "about", "and", "or",
]);

const LEGAL_SYNONYMS: Record<string, string> = {
  photo: "image photographie representation personne lieu prive",
  picture: "image photographie representation personne lieu prive consentement",
  video: "image enregistrement captation transmission lieu prive",
  filmer: "fixer enregistrer transmettre image lieu prive consentement",
  film: "fixer enregistrer transmettre image lieu prive consentement",
  publish: "transmettre diffuser publier reseau communication electronique",
  posted: "transmettre diffuser publier reseau communication electronique",
  consent: "consentement accord autorisation vie privee",
  facebook: "reseau communication electronique systeme informatique internet",
  whatsapp: "communication electronique message systeme informatique",
  reseaux: "reseau communication electronique systeme informatique",
  pirater: "acces sans droit systeme informatique donnees",
  hack: "acces sans droit systeme informatique donnees",
  hacking: "acces sans droit systeme informatique donnees",
  compte: "systeme informatique donnees identification acces",
  account: "systeme informatique donnees identification acces",
  harcelement: "harceler communication electronique contraindre intimider",
  harassment: "harceler communication electronique contraindre intimider",
  injure: "injure diffamation infraction presse communication electronique",
  diffamation: "diffamation injure infraction presse communication electronique",
  defamation: "diffamation injure infraction presse communication electronique",
  fausse: "fausse information nouvelle initie relaie",
  usurpation: "usurper identite tiers donnees identification",
  identity: "usurper identite tiers donnees identification",
  supprimer: "effacement suppression rectification donnees personnel",
  delete: "effacement suppression rectification donnees personnel",
  signature: "signature electronique certificat qualifie",
  mineur: "mineur enfant jeunesse pornographique",
  minor: "mineur enfant jeunesse pornographique",
  privacy: "intimite vie privee image donnees personnel",
  data: "donnees caractere personnel traitement responsable",
  camera: "videoprotection videosurveillance captation image donnees",
  apdp: "autorite protection donnees caractere personnel apdp",
  arcep: "autorite regulation communications electroniques arcep",
};

let _cachedChunks: RawChunk[] | null = null;

async function loadLocalChunks(): Promise<RawChunk[]> {
  if (_cachedChunks) return _cachedChunks;
  const resp = await fetch("/data/chunks.json");
  if (!resp.ok) throw new Error("Corpus hors ligne indisponible.");
  _cachedChunks = (await resp.json()) as RawChunk[];
  return _cachedChunks;
}

function stripAccents(s: string): string {
  return s
    .toLowerCase()
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "");
}

function tokenize(s: string): string[] {
  return stripAccents(s)
    .split(/[^a-z0-9]+/)
    .filter((t) => t.length > 1 && !STOPWORDS.has(t));
}

function expandQuery(q: string): string {
  const toks = tokenize(q);
  const extras = toks.map((t) => LEGAL_SYNONYMS[t]).filter(Boolean);
  return extras.length ? `${q} ${extras.join(" ")}` : q;
}

export async function runClientOfflineSearch(
  question: string,
  lawFilter?: string | null,
  lang: AppLang = "fr"
) {
  const isEn = lang === "en";
  const t0 = performance.now();
  const chunks = await loadLocalChunks();
  const expanded = expandQuery(question);
  const qTokens = Array.from(new Set(tokenize(expanded)));

  const directMatch = question.match(/\b(?:article|art\.?)\s+(premier|1er|\d+(?:\s*(?:bis|ter|quater))?)/i);
  const directArt = directMatch
    ? directMatch[1].toLowerCase().replace(/premier|1er/, "1").replace(/\s+/g, "")
    : null;

  const scored = chunks
    .map((c, idx) => {
      if (lawFilter && c.meta.loi !== lawFilter) return { idx, score: 0 };
      const fullText = `${c.ctx || ""} ${c.text}`;
      const docTokens = new Set(tokenize(fullText));
      let score = 0;
      for (const t of qTokens) {
        if (docTokens.has(t)) score += 1;
      }
      if (directArt && c.meta.article?.toLowerCase() === directArt) {
        score += 20;
      }
      return { idx, score };
    })
    .filter((x) => x.score > 0)
    .sort((a, b) => b.score - a.score);

  const top = scored.slice(0, 4);
  if (top.length === 0 || (!directArt && top[0].score < 2)) {
    return {
      answer: isEn
        ? "I cannot find any corresponding provision in the legal texts available to me. Please rephrase your question."
        : "Je ne trouve pas de disposition correspondante dans les textes dont je dispose. Essayez de reformuler votre question avec des termes plus précis.",
      sources: [] as SourceItem[],
      refused: true,
      provider: "browser_offline_bm25",
      model: "client-extractif",
      retrieval_strategy: "browser_lexical",
      latency_s: (performance.now() - t0) / 1000,
    };
  }

  const sources: SourceItem[] = top.map((h) => {
    const c = chunks[h.idx];
    const art = c.meta.article;
    return {
      label: art ? `${c.meta.loi}, Article ${art}` : `${c.meta.loi}, extrait`,
      loi: c.meta.loi,
      article: art,
      ctx: c.ctx,
      score: Math.min(0.99, h.score / Math.max(4, qTokens.length)),
      text: c.text,
      is_cross_ref: false,
    };
  });

  const bullets = sources.slice(0, 3).map((s) => {
    const clean = s.text.replace(/\s+/g, " ").trim();
    const firstSent = clean.split(/(?<=[.!?])\s+/).slice(0, 2).join(" ");
    const preview = firstSent.length > 240 ? `${firstSent.slice(0, 240)}…` : firstSent;
    return `- **[${s.label}]** : ${preview}`;
  });

  const answer = isEn
    ? [
        "### What the law says (official Beninese excerpts)",
        bullets.join("\n\n"),
        "### Note\nOpen the Sources below or the Law Library for the full statutory text.",
        "*General information only, not a substitute for advice from a legal professional.*",
      ].join("\n\n")
    : [
        "### Ce que dit la loi",
        bullets.join("\n\n"),
        "### À noter\nOuvrez les articles ci-dessous ou consultez l'espace Bibliothèque des lois pour le texte intégral.",
        "*Information générale, qui ne remplace pas l'avis d'un professionnel du droit.*",
      ].join("\n\n");

  return {
    answer,
    sources,
    refused: false,
    provider: "browser_offline_bm25",
    model: "client-extractif",
    retrieval_strategy: "browser_lexical",
    latency_s: (performance.now() - t0) / 1000,
    citation_check: {
      cited: sources.map((s) => String(s.article || "")).filter(Boolean),
      provided: sources.map((s) => String(s.article || "")).filter(Boolean),
      ungrounded: [],
      all_verified: true,
    },
  };
}
