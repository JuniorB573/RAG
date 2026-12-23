"use client";

import React, { useEffect, useState } from "react";
import Link from "next/link";
import { useParams, useRouter } from "next/navigation";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import {
  ArrowRight,
  BookOpen,
  ChevronDown,
  ChevronUp,
  Lock,
  Moon,
  Sun,
  X,
} from "lucide-react";
import BrandLogo from "@/components/BrandLogo";
import { fetchFullArticle, fetchSharedConversation, SharedConversationData } from "@/lib/api";
import { getT } from "@/lib/i18n";
import { decodeSharePayload, PENDING_FORK_KEY } from "@/lib/share";
import { AppLang, SourceItem } from "@/lib/types";

export default function SharedConversationPage() {
  const params = useParams<{ id: string }>();
  const router = useRouter();
  const shareId = typeof params?.id === "string" ? params.id : "";

  const [shared, setShared] = useState<SharedConversationData | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [darkMode, setDarkMode] = useState(true);
  const [lang, setLang] = useState<AppLang>("fr");
  const [expandedSources, setExpandedSources] = useState<Record<string, boolean>>({});
  const [articleModal, setArticleModal] = useState<{
    loi: string;
    article: string;
    ctx: string;
    text: string;
  } | null>(null);

  useEffect(() => {
    try {
      const savedTheme = localStorage.getItem("codenumbj_theme");
      if (savedTheme === "light") setDarkMode(false);
    } catch {}
  }, []);

  useEffect(() => {
    let active = true;
    const load = async () => {
      setLoading(true);
      setError(null);
      try {
        const qs = typeof window !== "undefined" ? new URLSearchParams(window.location.search) : null;
        const encoded = qs?.get("d");
        if (encoded) {
          const decoded = decodeSharePayload(encoded);
          if (!decoded) throw new Error("invalid");
          if (active) {
            setShared(decoded);
            setLang(decoded.lang);
          }
          return;
        }
        if (!shareId || shareId === "local") throw new Error("invalid");
        const remote = await fetchSharedConversation(shareId);
        if (active) {
          setShared(remote);
          setLang(remote.lang === "en" ? "en" : "fr");
        }
      } catch {
        if (active) {
          setError("not_found");
        }
      } finally {
        if (active) setLoading(false);
      }
    };
    load();
    return () => {
      active = false;
    };
  }, [shareId]);

  const t = getT(lang);
  const pageCls = darkMode ? "bg-[#21211E] text-[#ECECEC]" : "bg-[#FAF9F5] text-[#1F1E1B]";
  const cardCls = darkMode
    ? "bg-[#2A2A26] border-[#383833] text-[#ECECEC]"
    : "bg-white border-[#E4E1D6] text-[#1F1E1B] shadow-xs";

  const openArticle = async (src: SourceItem) => {
    if (!src.article) {
      setArticleModal({ loi: src.loi, article: "Extrait", ctx: src.ctx || "", text: src.text });
      return;
    }
    try {
      const full = await fetchFullArticle(src.loi, src.article);
      setArticleModal(full);
    } catch {
      setArticleModal({ loi: src.loi, article: src.article, ctx: src.ctx || "", text: src.text });
    }
  };

  const handleContinueChat = () => {
    if (!shared) return;
    try {
      localStorage.setItem(
        PENDING_FORK_KEY,
        JSON.stringify({
          title: shared.title,
          messages: shared.messages,
        })
      );
    } catch {}
    router.push("/");
  };

  return (
    <div className={`min-h-dvh flex flex-col transition-colors ${pageCls}`}>
      <header className="h-14 border-b border-current/10 px-4 sm:px-6 flex items-center justify-between gap-3 sticky top-0 backdrop-blur-md bg-inherit/90 z-20">
        <Link href="/" className="flex items-center gap-2.5 min-w-0">
          <BrandLogo className="w-8 h-8 rounded-lg shadow-xs shrink-0" />
          <span className="font-semibold text-sm tracking-tight truncate">CodeNum BJ</span>
        </Link>

        <div className="flex items-center gap-2 shrink-0">
          <span className="hidden sm:inline-flex items-center gap-1.5 text-xs px-2.5 py-1 rounded-full border border-[#0B6E4F]/35 bg-[#0B6E4F]/10 text-[#10B981]">
            <Lock className="w-3 h-3" />
            {t.shareReadOnlyBadge}
          </span>
          <button
            type="button"
            onClick={() => setLang(lang === "fr" ? "en" : "fr")}
            className="text-xs px-2.5 py-1.5 rounded-xl border border-current/15 opacity-80 hover:opacity-100"
          >
            {lang === "fr" ? "EN" : "FR"}
          </button>
          <button
            type="button"
            onClick={() => setDarkMode(!darkMode)}
            className="p-2 rounded-xl border border-current/15 opacity-75 hover:opacity-100"
          >
            {darkMode ? <Sun className="w-4 h-4" /> : <Moon className="w-4 h-4" />}
          </button>
          {shared && (
            <button
              type="button"
              onClick={handleContinueChat}
              className="px-3 py-1.5 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 text-white text-xs font-semibold flex items-center gap-1.5 transition"
            >
              <span>{t.shareContinueBtn}</span>
              <ArrowRight className="w-3.5 h-3.5" />
            </button>
          )}
        </div>
      </header>

      <main className="flex-1 px-4 py-6 sm:py-8">
        <div className="max-w-3xl mx-auto">
          {loading ? (
            <div className="py-20 text-center text-sm opacity-70">{t.shareLoading}</div>
          ) : error || !shared ? (
            <div className={`rounded-2xl border p-8 text-center space-y-4 ${cardCls}`}>
              <p className="text-sm opacity-80">{t.shareNotFound}</p>
              <Link
                href="/"
                className="inline-flex items-center gap-2 px-4 py-2 rounded-xl bg-[#0B6E4F] text-white text-xs font-semibold"
              >
                CodeNum BJ <ArrowRight className="w-3.5 h-3.5" />
              </Link>
            </div>
          ) : (
            <div className="space-y-6">
              <div className={`rounded-2xl border p-4 sm:p-5 space-y-2 ${cardCls}`}>
                <div className="inline-flex sm:hidden items-center gap-1.5 text-[11px] px-2.5 py-0.5 rounded-full border border-[#0B6E4F]/35 bg-[#0B6E4F]/10 text-[#10B981]">
                  <Lock className="w-3 h-3" />
                  {t.shareReadOnlyBadge}
                </div>
                <h1 className="text-lg sm:text-xl font-semibold">{shared.title}</h1>
                <div className="text-xs opacity-65 flex flex-wrap gap-x-3 gap-y-1">
                  {shared.author_name && (
                    <span>
                      {t.sharedBy} {shared.author_name}
                    </span>
                  )}
                  <span>{new Date(shared.created_at).toLocaleDateString(lang === "en" ? "en-US" : "fr-FR")}</span>
                </div>
              </div>

              <div className="space-y-6">
                {shared.messages.map((m) => (
                  <div key={m.id} className={`flex ${m.role === "user" ? "justify-end" : "justify-start"}`}>
                    {m.role === "user" ? (
                      <div className={`max-w-[85%] rounded-2xl px-4 py-3 text-sm whitespace-pre-wrap break-words space-y-2 ${cardCls}`}>
                        {((m.images && m.images.length > 0) ? m.images : m.imageDataUrl ? [m.imageDataUrl] : []).map((imgUrl, idx) => (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img
                            key={`${m.id}-simg-${idx}`}
                            src={imgUrl}
                            alt={`Photo ${idx + 1}`}
                            className="max-h-52 rounded-xl object-contain"
                          />
                        ))}
                        <div>{m.content}</div>
                      </div>
                    ) : (
                      <div className="w-full min-w-0 flex gap-3 items-start">
                        <BrandLogo className="w-7 h-7 rounded-lg shrink-0 mt-0.5 shadow-xs" />
                        <div className="min-w-0 flex-1 space-y-3">
                          <div className={`prose prose-sm sm:prose-base max-w-none leading-relaxed break-words ${darkMode ? "prose-invert" : ""}`}>
                            <ReactMarkdown remarkPlugins={[remarkGfm]}>{m.content}</ReactMarkdown>
                          </div>

                          {m.sources && m.sources.length > 0 && (
                            <div className="space-y-2">
                              <button
                                type="button"
                                onClick={() =>
                                  setExpandedSources((prev) => ({ ...prev, [m.id]: !prev[m.id] }))
                                }
                                className="inline-flex items-center gap-1.5 text-xs font-medium text-[#10B981] hover:underline"
                              >
                                <BookOpen className="w-3.5 h-3.5" />
                                {t.sourcesTitle} ({m.sources.length})
                                {expandedSources[m.id] ? (
                                  <ChevronUp className="w-3.5 h-3.5" />
                                ) : (
                                  <ChevronDown className="w-3.5 h-3.5" />
                                )}
                              </button>

                              {expandedSources[m.id] && (
                                <div className="space-y-2">
                                  {m.sources.map((src, i) => (
                                    <div
                                      key={`${src.label}-${i}`}
                                      className={`p-3.5 rounded-2xl border text-xs space-y-1.5 ${cardCls}`}
                                    >
                                      <div className="flex items-center justify-between gap-2">
                                        <span className="font-semibold text-[#10B981]">{src.label}</span>
                                        <button
                                          type="button"
                                          onClick={() => openArticle(src)}
                                          className="text-[11px] opacity-70 hover:opacity-100 underline"
                                        >
                                          {t.readFullArticle}
                                        </button>
                                      </div>
                                      <p className="opacity-85 whitespace-pre-wrap leading-relaxed line-clamp-4">
                                        {src.text}
                                      </p>
                                    </div>
                                  ))}
                                </div>
                              )}
                            </div>
                          )}
                        </div>
                      </div>
                    )}
                  </div>
                ))}
              </div>

              <div className={`rounded-2xl border p-4 flex flex-col sm:flex-row items-center justify-between gap-3 ${cardCls}`}>
                <p className="text-xs opacity-75 text-center sm:text-left">{t.shareModalDesc}</p>
                <button
                  type="button"
                  onClick={handleContinueChat}
                  className="shrink-0 px-4 py-2 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 text-white text-xs font-semibold flex items-center gap-2 transition"
                >
                  <span>{t.shareContinueBtn}</span>
                  <ArrowRight className="w-3.5 h-3.5" />
                </button>
              </div>
            </div>
          )}
        </div>
      </main>

      {articleModal && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <div className={`border rounded-2xl max-w-2xl w-full max-h-[80vh] flex flex-col ${cardCls}`}>
            <div className="p-4 border-b border-current/10 flex items-center justify-between">
              <div>
                <h3 className="font-bold text-[#10B981]">
                  {articleModal.loi} — Article {articleModal.article}
                </h3>
                {articleModal.ctx && <p className="text-xs opacity-60">{articleModal.ctx}</p>}
              </div>
              <button onClick={() => setArticleModal(null)} className="opacity-70 hover:opacity-100">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="p-5 overflow-y-auto text-sm whitespace-pre-wrap leading-relaxed">
              {articleModal.text}
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
