export interface LawArticle {
  loi: string;
  article: string;
  ctx: string;
  text: string;
}

export interface LawMetaInfo {
  id: string;
  title: string;
  subtitle: string;
  year: string;
  badge: string;
}

export const LAW_CATALOG: LawMetaInfo[] = [
  {
    id: "CODE-DU-NUMERIQUE",
    title: "Code du numérique en République du Bénin",
    subtitle: "Loi n° 2017-20 du 20 avril 2018 — Réseaux, données personnelles, cybercriminalité, écrits électroniques",
    year: "2018",
    badge: "Loi 2017-20",
  },
  {
    id: "LOI-2020-35-CODE-NUMERIQUE",
    title: "Loi modifiant le Code du numérique",
    subtitle: "Loi n° 2020-35 du 06 janvier 2021 — Réforme de l'ARCEP, de l'APDP et dispositions transitoires",
    year: "2021",
    badge: "Loi 2020-35",
  },
  {
    id: "le-nouveau-code-penal-2018",
    title: "Code pénal en République du Bénin",
    subtitle: "Loi n° 2018-16 — Infractions générales, atteintes à la vie privée et infractions informatiques",
    year: "2018",
    badge: "Loi 2018-16",
  },
];

export function formatLawDisplayName(loiId: string): string {
  const found = LAW_CATALOG.find((l) => l.id === loiId);
  return found ? `${found.badge} · ${found.title}` : loiId;
}

interface RawChunk {
  text: string;
  ctx?: string;
  meta: {
    loi: string;
    article?: string | null;
  };
}

let _cachedArticles: Record<string, LawArticle[]> | null = null;

export async function loadAllLawArticles(): Promise<Record<string, LawArticle[]>> {
  if (_cachedArticles) return _cachedArticles;
  const resp = await fetch("/data/chunks.json");
  if (!resp.ok) throw new Error("Impossible de charger les textes de loi.");
  const chunks = (await resp.json()) as RawChunk[];

  const grouped: Record<string, Map<string, LawArticle>> = {};
  for (const c of chunks) {
    const loi = c.meta?.loi || "AUTRE";
    const art = c.meta?.article || "Extrait";
    if (!grouped[loi]) grouped[loi] = new Map();
    const prev = grouped[loi].get(art);
    if (!prev) {
      grouped[loi].set(art, {
        loi,
        article: art,
        ctx: c.ctx || "",
        text: c.text,
      });
    } else {
      prev.text = `${prev.text}\n\n${c.text}`;
    }
  }

  const result: Record<string, LawArticle[]> = {};
  for (const [loi, map] of Object.entries(grouped)) {
    result[loi] = Array.from(map.values()).sort((a, b) => {
      const na = parseInt(a.article.replace(/\D/g, "") || "0", 10);
      const nb = parseInt(b.article.replace(/\D/g, "") || "0", 10);
      if (na !== nb) return na - nb;
      return a.article.localeCompare(b.article);
    });
  }
  _cachedArticles = result;
  return result;
}
