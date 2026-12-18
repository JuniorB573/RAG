import { SourceItem } from "./types";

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
]);

const LEGAL_SYNONYMS: Record<string, string> = {
  photo: "image photographie representation personne lieu prive",
  video: "image enregistrement captation transmission lieu prive",
  filmer: "fixer enregistrer transmettre image lieu prive consentement",
  facebook: "reseau communication electronique systeme informatique internet",
  whatsapp: "communication electronique message systeme informatique",
  reseaux: "reseau communication electronique systeme informatique",
  pirater: "acces sans droit systeme informatique donnees",
  compte: "systeme informatique donnees identification acces",
  harcelement: "harceler communication electronique contraindre intimider",
  injure: "injure diffamation infraction presse communication electronique",
  diffamation: "diffamation injure infraction presse communication electronique",
  fausse: "fausse information nouvelle initie relaie",
  usurpation: "usurper identite tiers donnees identification",
  supprimer: "effacement suppression rectification donnees personnel",
  signature: "signature electronique certificat qualifie",
  mineur: "mineur enfant jeunesse pornographique",
  camera: "videoprotection videosurveillance captation image donnees",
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

export async function runClientOfflineSearch(question: string, lawFilter?: string | null) {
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
  if (top.length === 0 || (!directArt && top[0].score < 3)) {
    return {
      answer:
        "Je ne trouve pas de disposition correspondante dans les textes dont je dispose. Essayez de reformuler votre question avec des termes plus précis.",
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

  const bullets = sources.map((s) => {
    const clean = s.text.replace(/\s+/g, " ").trim();
    const preview = clean.length > 360 ? `${clean.slice(0, 360)}…` : clean;
    return `- **[${s.label}]** : ${preview}`;
  });

  const answer = [
    "**Ce que dit la loi** *(mode PWA 100 % hors ligne sur l'appareil)*",
    bullets.join("\n\n"),
    "**Limites**\nAucun serveur ni modèle génératif n'étant joignable, l'application affiche les extraits officiels les plus pertinents directement depuis la base embarquée.",
    "Information générale, qui ne remplace pas l'avis d'un avocat ou d'un professionnel du droit.",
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
