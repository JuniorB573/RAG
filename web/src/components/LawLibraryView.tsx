"use client";

import React, { useMemo, useState } from "react";
import { BookOpen, ChevronRight, Search, ArrowLeft } from "lucide-react";
import { LAW_CATALOG, LawArticle, LawMetaInfo } from "@/lib/laws";

interface LawLibraryViewProps {
  articlesByLaw: Record<string, LawArticle[]>;
  loading: boolean;
  darkMode: boolean;
  onAskAboutArticle: (law: LawMetaInfo, article: LawArticle) => void;
}

export default function LawLibraryView({
  articlesByLaw,
  loading,
  darkMode,
  onAskAboutArticle,
}: LawLibraryViewProps) {
  const [selectedLawId, setSelectedLawId] = useState<string>(LAW_CATALOG[1].id);
  const [search, setSearch] = useState("");
  const [selectedArticle, setSelectedArticle] = useState<LawArticle | null>(null);

  const selectedLaw = LAW_CATALOG.find((l) => l.id === selectedLawId) || LAW_CATALOG[0];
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
        Chargement de la bibliothèque juridique…
      </div>
    );
  }

  return (
    <div className="flex-1 overflow-y-auto px-4 sm:px-8 py-6">
      <div className="max-w-5xl mx-auto space-y-6">
        <div className="space-y-1">
          <h2 className="text-2xl font-serif font-semibold tracking-tight">
            Bibliothèque des lois du Bénin
          </h2>
          <p className="text-sm opacity-70">
            Consultez et lisez librement les textes officiels complets, y compris la Loi n° 2020-35, en ligne comme hors ligne.
          </p>
        </div>

        {/* Cartes des 3 lois */}
        <div className="grid md:grid-cols-3 gap-3">
          {LAW_CATALOG.map((law) => {
            const count = (articlesByLaw[law.id] || []).length;
            const active = law.id === selectedLawId;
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
                    {law.badge}
                  </span>
                  <span className="text-xs opacity-60">{count} articles</span>
                </div>
                <div className="font-semibold text-sm leading-snug mb-1">{law.title}</div>
                <p className="text-xs opacity-65 line-clamp-2">{law.subtitle}</p>
              </button>
            );
          })}
        </div>

        {/* Zone recherche + lecture */}
        {selectedArticle ? (
          <div className={`border rounded-2xl p-6 space-y-4 ${cardCls}`}>
            <div className="flex flex-wrap items-center justify-between gap-3 pb-4 border-b border-current/10">
              <button
                onClick={() => setSelectedArticle(null)}
                className="inline-flex items-center gap-1.5 text-xs font-medium text-[#10B981] hover:underline"
              >
                <ArrowLeft className="w-4 h-4" /> Retour à la liste ({selectedLaw.badge})
              </button>
              <button
                onClick={() => onAskAboutArticle(selectedLaw, selectedArticle)}
                className="px-3.5 py-1.5 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 text-white text-xs font-medium transition"
              >
                Expliquer cet article dans le chat
              </button>
            </div>
            <div>
              <div className="text-xs uppercase tracking-wider opacity-60 mb-1">
                {selectedLaw.title}
              </div>
              <h3 className="text-xl font-bold text-[#10B981]">
                Article {selectedArticle.article}
              </h3>
              {selectedArticle.ctx && (
                <p className="text-xs opacity-65 mt-1">{selectedArticle.ctx}</p>
              )}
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
                placeholder={`Rechercher un numéro d'article ou un mot-clé dans ${selectedLaw.badge}…`}
                className={`w-full border rounded-2xl pl-10 pr-4 py-3 text-sm focus:outline-none focus:border-[#0B6E4F] ${subtleCls}`}
              />
            </div>

            <div className="text-xs opacity-60">
              {filtered.length} article(s) affiché(s) sur {rawList.length}
              {!search && rawList.length > 120 ? " (utilisez la recherche pour accéder directement à un article précis)" : ""}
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
                    {art.ctx && (
                      <div className="text-[11px] opacity-55 line-clamp-1">{art.ctx}</div>
                    )}
                    <p className="text-xs opacity-80 line-clamp-3 leading-relaxed">
                      {art.text}
                    </p>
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
