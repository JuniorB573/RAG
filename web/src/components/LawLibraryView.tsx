"use client";

import React, { useMemo, useState } from "react";
import { BookOpen, ChevronRight, Search, ArrowLeft } from "lucide-react";
import { getT } from "@/lib/i18n";
import { LAW_CATALOG, LawArticle, LawMetaInfo } from "@/lib/laws";
import { AppLang } from "@/lib/types";

interface LawLibraryViewProps {
  articlesByLaw: Record<string, LawArticle[]>;
  loading: boolean;
  darkMode: boolean;
  lang: AppLang;
  onAskAboutArticle: (law: LawMetaInfo, article: LawArticle) => void;
}

const LAW_LABELS_EN: Record<string, { title: string; subtitle: string; badge: string }> = {
  "CODE-DU-NUMERIQUE": {
    title: "Digital Code of the Republic of Benin",
    subtitle: "Law No. 2017-20 of April 20, 2018 — Networks, personal data, cybercrime, electronic records",
    badge: "Law 2017-20",
  },
  "LOI-2020-35-CODE-NUMERIQUE": {
    title: "Law Amending the Digital Code",
    subtitle: "Law No. 2020-35 of January 6, 2021 — ARCEP, APDP reform and transitional provisions",
    badge: "Law 2020-35",
  },
  "le-nouveau-code-penal-2018": {
    title: "Penal Code of the Republic of Benin",
    subtitle: "Law No. 2018-16 — General offenses, privacy violations and cyber offenses",
    badge: "Law 2018-16",
  },
};

export default function LawLibraryView({
  articlesByLaw,
  loading,
  darkMode,
  lang,
  onAskAboutArticle,
}: LawLibraryViewProps) {
  const [selectedLawId, setSelectedLawId] = useState<string>(LAW_CATALOG[1].id);
  const [search, setSearch] = useState("");
  const [selectedArticle, setSelectedArticle] = useState<LawArticle | null>(null);

  const t = getT(lang);

  const getLawLabel = (law: LawMetaInfo) => {
    if (lang === "en" && LAW_LABELS_EN[law.id]) {
      return LAW_LABELS_EN[law.id];
    }
    return { title: law.title, subtitle: law.subtitle, badge: law.badge };
  };

  const selectedLaw = LAW_CATALOG.find((l) => l.id === selectedLawId) || LAW_CATALOG[0];
  const selectedLawDisplay = getLawLabel(selectedLaw);
  const rawList = articlesByLaw[selectedLawId] || [];

  const filtered = useMemo(() => {
    const q = search.trim().toLowerCase();
    if (!q) return rawList.slice(0, 120);
    return rawList
      .filter(
        (a) =>
          a.article.toLowerCase().includes(q) ||
          a.text.toLowerCase().includes(q) ||
          a.ctx.toLowerCase().includes(q)
      )
      .slice(0, 120);
  }, [rawList, search]);

  const cardCls = darkMode
    ? "bg-[#232321] border-[#343430] text-[#ECECEC]"
    : "bg-white border-[#E5E3DC] text-[#1F1E1B]";
  const subtleCls = darkMode
    ? "bg-[#1A1A18] border-[#343430] text-[#A8A69E]"
    : "bg-[#F5F4EF] border-[#E5E3DC] text-[#6B6A64]";

  if (loading) {
    return (
      <div className="flex-1 flex items-center justify-center text-sm opacity-70">
        {t.loadingLaws}
      </div>
    );
  }

  return (
    <div className="flex-1 overflow-y-auto px-4 sm:px-8 py-6">
      <div className="max-w-5xl mx-auto space-y-6">
        <div className="space-y-1">
          <h2 className="text-2xl font-serif font-semibold tracking-tight">{t.libraryHeading}</h2>
          <p className="text-sm opacity-70">{t.librarySubheading}</p>
        </div>

        <div className="grid md:grid-cols-3 gap-3">
          {LAW_CATALOG.map((law) => {
            const count = (articlesByLaw[law.id] || []).length;
            const active = law.id === selectedLawId;
            const label = getLawLabel(law);
            return (
              <button
                key={law.id}
                onClick={() => {
                  setSelectedLawId(law.id);
                  setSelectedArticle(null);
                  setSearch("");
                }}
                className={`text-left p-4 rounded-2xl border transition ${
                  active
                    ? "border-[#0B6E4F] ring-1 ring-[#0B6E4F] bg-[#0B6E4F]/10"
                    : `${cardCls} hover:border-[#0B6E4F]/50`
                }`}
              >
                <div className="flex items-center justify-between gap-2 mb-2">
                  <span className="text-[11px] font-semibold px-2.5 py-0.5 rounded-full bg-[#0B6E4F]/15 text-[#10B981]">
                    {label.badge}
                  </span>
                  <span className="text-xs opacity-60">
                    {count} {t.articlesCount}
                  </span>
                </div>
                <div className="font-semibold text-sm leading-snug mb-1">{label.title}</div>
                <p className="text-xs opacity-65 line-clamp-2">{label.subtitle}</p>
              </button>
            );
          })}
        </div>

        {selectedArticle ? (
          <div className={`border rounded-2xl p-6 space-y-4 ${cardCls}`}>
            <div className="flex flex-wrap items-center justify-between gap-3 pb-4 border-b border-current/10">
              <button
                onClick={() => setSelectedArticle(null)}
                className="inline-flex items-center gap-1.5 text-xs font-medium text-[#10B981] hover:underline"
              >
                <ArrowLeft className="w-4 h-4" /> {t.backToList} ({selectedLawDisplay.badge})
              </button>
              <button
                onClick={() => onAskAboutArticle(selectedLaw, selectedArticle)}
                className="px-3.5 py-1.5 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 text-white text-xs font-medium transition"
              >
                {t.explainInChat}
              </button>
            </div>
            <div>
              <div className="text-xs uppercase tracking-wider opacity-60 mb-1">
                {selectedLawDisplay.title}
              </div>
              <h3 className="text-xl font-bold text-[#10B981]">Article {selectedArticle.article}</h3>
              {selectedArticle.ctx && <p className="text-xs opacity-65 mt-1">{selectedArticle.ctx}</p>}
            </div>
            <div className="text-sm sm:text-base whitespace-pre-wrap leading-relaxed">
              {selectedArticle.text}
            </div>
          </div>
        ) : (
          <div className="space-y-4">
            <div className="relative">
              <Search className="w-4 h-4 opacity-50 absolute left-3.5 top-3.5" />
              <input
                type="text"
                value={search}
                onChange={(e) => setSearch(e.target.value)}
                placeholder={`${t.searchArticlePlaceholder} (${selectedLawDisplay.badge})…`}
                className={`w-full border rounded-2xl pl-10 pr-4 py-3 text-sm focus:outline-none focus:border-[#0B6E4F] ${subtleCls}`}
              />
            </div>

            <div className="text-xs opacity-60">
              {filtered.length} / {rawList.length} {t.displayedArticles}
              {!search && rawList.length > 120 ? t.searchHintLong : ""}
            </div>

            <div className="grid sm:grid-cols-2 gap-3">
              {filtered.map((art) => (
                <button
                  key={`${art.loi}-${art.article}`}
                  onClick={() => setSelectedArticle(art)}
                  className={`text-left p-4 rounded-2xl border hover:border-[#0B6E4F]/60 transition flex flex-col justify-between gap-2 ${cardCls}`}
                >
                  <div className="space-y-1">
                    <div className="flex items-center justify-between">
                      <span className="inline-flex items-center gap-1.5 text-xs font-bold text-[#10B981]">
                        <BookOpen className="w-3.5 h-3.5" />
                        Article {art.article}
                      </span>
                      <ChevronRight className="w-4 h-4 opacity-40" />
                    </div>
                    {art.ctx && <div className="text-[11px] opacity-55 line-clamp-1">{art.ctx}</div>}
                    <p className="text-xs opacity-80 line-clamp-3 leading-relaxed">{art.text}</p>
                  </div>
                </button>
              ))}
            </div>
          </div>
        )}
      </div>
    </div>
  );
}
