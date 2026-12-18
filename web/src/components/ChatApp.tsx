"use client";

import React, { useEffect, useRef, useState } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import {
  Send,
  LogOut,
  Plus,
  Download,
  BookOpen,
  ChevronDown,
  ChevronUp,
  User,
  Settings,
  X,
  Menu,
  Sun,
  Moon,
  MessageSquare,
  Trash2,
  PanelLeftClose,
  PanelLeftOpen,
} from "lucide-react";
import { fetchFullArticle, fetchHealth, streamChat, updateProfile } from "@/lib/api";
import { ConversationThread } from "@/lib/conversations";
import { LAW_CATALOG, LawArticle, LawMetaInfo, loadAllLawArticles } from "@/lib/laws";
import { saveSession, StoredSession } from "@/lib/offlineAuth";
import { ChatMessage, SourceItem } from "@/lib/types";
import BrandLogo from "./BrandLogo";
import LawLibraryView from "./LawLibraryView";

const SUGGESTED_QUESTIONS = [
  "Ma photo a été publiée sur Facebook sans mon accord",
  "Sanction du harcèlement par message électronique",
  "Piratage d'un compte email ou système informatique",
  "Que change la loi n° 2020-35 pour l'APDP et l'ARCEP ?",
];

interface ChatAppProps {
  session: StoredSession;
  onSessionUpdate: (s: StoredSession | null) => void;
}

export default function ChatApp({ session, onSessionUpdate }: ChatAppProps) {
  const threadsKey = `codenumbj_threads_${session.user.id}`;
  const [threads, setThreads] = useState<ConversationThread[]>([]);
  const [activeThreadId, setActiveThreadId] = useState<string | null>(null);
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [activeView, setActiveView] = useState<"chat" | "library">("chat");

  const [input, setInput] = useState("");
  const [loading, setLoading] = useState(false);
  const [statusMsg, setStatusMsg] = useState<string | null>(null);

  const [darkMode, setDarkMode] = useState(true);
  const [lawFilter, setLawFilter] = useState<string>("");
  const [isOnline, setIsOnline] = useState(true);
  const [sidebarOpen, setSidebarOpen] = useState(false);
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false);

  const [expandedSources, setExpandedSources] = useState<Record<string, boolean>>({});
  const [articleModal, setArticleModal] = useState<{ loi: string; article: string; ctx: string; text: string } | null>(
    null
  );

  const [articlesByLaw, setArticlesByLaw] = useState<Record<string, LawArticle[]>>({});
  const [lawsLoading, setLawsLoading] = useState(false);

  const [showSettings, setShowSettings] = useState(false);
  const [profileNom, setProfileNom] = useState(session.user.nom);
  const [profilePrenom, setProfilePrenom] = useState(session.user.prenom);
  const [profileDob, setProfileDob] = useState(session.user.date_naissance);

  const endRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    const savedTheme = localStorage.getItem("codenumbj_theme");
    if (savedTheme === "light") setDarkMode(false);
    try {
      const raw = localStorage.getItem(threadsKey);
      if (raw) {
        const parsed = JSON.parse(raw) as ConversationThread[];
        setThreads(parsed);
      }
    } catch {}
  }, [threadsKey]);

  useEffect(() => {
    localStorage.setItem("codenumbj_theme", darkMode ? "dark" : "light");
  }, [darkMode]);

  useEffect(() => {
    const checkOnline = async () => {
      const navOn = typeof navigator !== "undefined" ? navigator.onLine : true;
      const h = await fetchHealth();
      setIsOnline(Boolean(h) || navOn);
    };
    checkOnline();
    const id = setInterval(checkOnline, 25000);
    window.addEventListener("online", checkOnline);
    window.addEventListener("offline", checkOnline);
    return () => {
      clearInterval(id);
      window.removeEventListener("online", checkOnline);
      window.removeEventListener("offline", checkOnline);
    };
  }, []);

  useEffect(() => {
    if (activeView === "library" && Object.keys(articlesByLaw).length === 0) {
      setLawsLoading(true);
      loadAllLawArticles()
        .then((res) => setArticlesByLaw(res))
        .catch(() => {})
        .finally(() => setLawsLoading(false));
    }
  }, [activeView, articlesByLaw]);

  useEffect(() => {
    endRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages, statusMsg]);

  const persistThreads = (nextThreads: ConversationThread[]) => {
    setThreads(nextThreads);
    try {
      localStorage.setItem(threadsKey, JSON.stringify(nextThreads.slice(0, 30)));
    } catch {}
  };

  const syncMessagesToThread = (threadId: string, msgs: ChatMessage[], firstQuestion?: string) => {
    setThreads((prev) => {
      const exists = prev.find((t) => t.id === threadId);
      const compactMsgs = msgs.map((m) => ({
        id: m.id,
        role: m.role,
        content: m.content,
        sources: m.sources,
        refused: m.refused,
      }));
      let updated: ConversationThread[];
      if (exists) {
        updated = prev.map((t) =>
          t.id === threadId ? { ...t, updatedAt: Date.now(), messages: compactMsgs } : t
        );
      } else {
        const title = (firstQuestion || "Nouvelle discussion").slice(0, 48);
        updated = [{ id: threadId, title, updatedAt: Date.now(), messages: compactMsgs }, ...prev];
      }
      updated.sort((a, b) => b.updatedAt - a.updatedAt);
      try {
        localStorage.setItem(threadsKey, JSON.stringify(updated.slice(0, 30)));
      } catch {}
      return updated;
    });
  };

  const startNewChat = () => {
    setActiveView("chat");
    setActiveThreadId(null);
    setMessages([]);
    setSidebarOpen(false);
  };

  const openThread = (thread: ConversationThread) => {
    setActiveView("chat");
    setActiveThreadId(thread.id);
    setMessages(
      thread.messages.map((m) => ({
        id: m.id,
        role: m.role,
        content: m.content,
        sources: m.sources,
        refused: m.refused,
      }))
    );
    setSidebarOpen(false);
  };

  const deleteThread = (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    const next = threads.filter((t) => t.id !== id);
    persistThreads(next);
    if (activeThreadId === id) {
      setActiveThreadId(null);
      setMessages([]);
    }
  };

  const sendQuestion = async (rawQ?: string) => {
    const q = (rawQ ?? input).trim();
    if (!q || loading) return;
    if (!rawQ) setInput("");
    setActiveView("chat");

    const threadId = activeThreadId || `conv-${Date.now()}`;
    if (!activeThreadId) setActiveThreadId(threadId);

    const userMsg: ChatMessage = { id: `u-${Date.now()}`, role: "user", content: q };
    const assistantId = `a-${Date.now()}`;
    const placeholder: ChatMessage = { id: assistantId, role: "assistant", content: "" };

    const historyForApi = messages.slice(-8).map((m) => ({ role: m.role, content: m.content }));
    const initialList = [...messages, userMsg, placeholder];
    setMessages(initialList);
    syncMessagesToThread(threadId, initialList, q);
    setLoading(true);
    setStatusMsg("Analyse des textes juridiques…");

    let accText = "";
    let sourcesBuf: SourceItem[] = [];

    await streamChat(
      {
        question: q,
        provider_mode: "auto",
        law_filter: lawFilter || null,
        history: historyForApi,
      },
      {
        onStatus: () => setStatusMsg("Rédaction de l'explication…"),
        onSources: (srcs) => {
          sourcesBuf = srcs;
          setMessages((prev) =>
            prev.map((m) => (m.id === assistantId ? { ...m, sources: srcs } : m))
          );
        },
        onToken: (piece) => {
          accText += piece;
          setMessages((prev) =>
            prev.map((m) => (m.id === assistantId ? { ...m, content: accText } : m))
          );
        },
        onDone: (payload) => {
          setMessages((prev) => {
            const finalized = prev.map((m) =>
              m.id === assistantId
                ? {
                    ...m,
                    content: payload.answer || accText,
                    sources: sourcesBuf,
                    refused: payload.refused,
                  }
                : m
            );
            syncMessagesToThread(threadId, finalized, q);
            return finalized;
          });
          setStatusMsg(null);
          setLoading(false);
        },
        onError: (errMsg) => {
          setMessages((prev) => {
            const finalized = prev.map((m) =>
              m.id === assistantId ? { ...m, content: errMsg } : m
            );
            syncMessagesToThread(threadId, finalized, q);
            return finalized;
          });
          setStatusMsg(null);
          setLoading(false);
        },
      }
    );
  };

  const exportMarkdown = () => {
    const header = `# Conversation CodeNum BJ\nUtilisateur : ${session.user.prenom} ${session.user.nom}\nDate : ${new Date().toLocaleString("fr-FR")}\n\n---\n\n`;
    const body = messages
      .map((m) => `### ${m.role === "user" ? "Question" : "Réponse"}\n${m.content}`)
      .join("\n\n---\n\n");
    const blob = new Blob([header + body], { type: "text/markdown;charset=utf-8" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = `codenumbj-${new Date().toISOString().slice(0, 10)}.md`;
    a.click();
    URL.revokeObjectURL(url);
  };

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

  const handleSaveSettings = async (e: React.FormEvent) => {
    e.preventDefault();
    const updated = await updateProfile(session, {
      nom: profileNom,
      prenom: profilePrenom,
      date_naissance: profileDob,
    });
    onSessionUpdate(updated);
    setShowSettings(false);
  };

  // Palette inspirée de Claude AI (chaude, sobre, élégante) + identité émeraude/bleu
  const pageCls = darkMode ? "bg-[#21211E] text-[#ECECEC]" : "bg-[#FAF9F5] text-[#1F1E1B]";
  const sideCls = darkMode
    ? "bg-[#171715] border-[#2E2E2A]"
    : "bg-[#F2F0E8] border-[#E4E1D6]";
  const cardCls = darkMode
    ? "bg-[#2A2A26] border-[#383833] text-[#ECECEC]"
    : "bg-white border-[#E4E1D6] text-[#1F1E1B] shadow-xs";
  const inputBoxCls = darkMode
    ? "bg-[#2B2B27] border-[#3D3D37] text-[#ECECEC]"
    : "bg-white border-[#D9D6CA] text-[#1F1E1B] shadow-sm";

  const activeThreadTitle =
    activeView === "library"
      ? "Bibliothèque des lois"
      : threads.find((t) => t.id === activeThreadId)?.title || "Nouvelle discussion";

  return (
    <div className={`h-screen flex overflow-hidden transition-colors ${pageCls}`}>
      {/* Sidebar style Claude */}
      <aside
        className={`${sidebarOpen ? "translate-x-0" : "-translate-x-full"} ${
          sidebarCollapsed ? "md:w-0 md:overflow-hidden md:border-r-0" : "md:w-68"
        } md:translate-x-0 fixed md:static inset-y-0 left-0 z-30 w-72 border-r flex flex-col transition-all duration-200 ${sideCls}`}
      >
        <div className="p-3.5 flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <BrandLogo className="w-8 h-8 rounded-lg shadow-xs" />
            <span className="font-semibold text-sm tracking-tight">CodeNum BJ</span>
          </div>
          <div className="flex items-center gap-1">
            <button
              onClick={() => setSidebarCollapsed(true)}
              title="Réduire le menu"
              className="hidden md:inline-flex p-1.5 rounded-lg opacity-60 hover:opacity-100 hover:bg-current/10"
            >
              <PanelLeftClose className="w-4 h-4" />
            </button>
            <button onClick={() => setSidebarOpen(false)} className="md:hidden p-1.5 opacity-70">
              <X className="w-5 h-5" />
            </button>
          </div>
        </div>

        {/* Actions principales Claude-like */}
        <div className="px-3 space-y-1">
          <button
            onClick={startNewChat}
            className={`w-full py-2 px-3 rounded-xl text-xs font-medium flex items-center gap-2.5 transition ${
              activeView === "chat" && messages.length === 0
                ? "bg-[#0B6E4F] text-white"
                : "hover:bg-current/5"
            }`}
          >
            <Plus className="w-4 h-4" /> Nouvelle discussion
          </button>

          <button
            onClick={() => {
              setActiveView("library");
              setSidebarOpen(false);
            }}
            className={`w-full py-2 px-3 rounded-xl text-xs font-medium flex items-center gap-2.5 transition ${
              activeView === "library"
                ? "bg-[#0B6E4F] text-white"
                : "hover:bg-current/5"
            }`}
          >
            <BookOpen className="w-4 h-4" /> Bibliothèque des lois
          </button>
        </div>

        {/* Historique des conversations ("Récents" façon Claude) */}
        <div className="mt-5 px-3 flex-1 overflow-y-auto">
          <div className="px-2 mb-2 text-[11px] font-medium uppercase tracking-wider opacity-50">
            Récents
          </div>
          {threads.length === 0 ? (
            <p className="px-2 text-xs opacity-45">Aucune conversation enregistrée</p>
          ) : (
            <div className="space-y-0.5">
              {threads.map((t) => {
                const selected = activeView === "chat" && t.id === activeThreadId;
                return (
                  <div
                    key={t.id}
                    onClick={() => openThread(t)}
                    role="button"
                    tabIndex={0}
                    className={`group flex items-center justify-between gap-2 px-2.5 py-2 rounded-xl text-xs cursor-pointer transition ${
                      selected ? "bg-current/10 font-medium" : "opacity-80 hover:bg-current/5 hover:opacity-100"
                    }`}
                  >
                    <div className="flex items-center gap-2 min-w-0">
                      <MessageSquare className="w-3.5 h-3.5 shrink-0 opacity-50" />
                      <span className="truncate">{t.title}</span>
                    </div>
                    <button
                      onClick={(e) => deleteThread(e, t.id)}
                      title="Supprimer"
                      className="opacity-0 group-hover:opacity-70 hover:!opacity-100 p-1 rounded hover:text-rose-400"
                    >
                      <Trash2 className="w-3.5 h-3.5" />
                    </button>
                  </div>
                );
              })}
            </div>
          )}
        </div>

        {/* Export + Profil utilisateur */}
        <div className="p-3 border-t border-current/10 space-y-2">
          {messages.length > 0 && activeView === "chat" && (
            <button
              onClick={exportMarkdown}
              className="w-full py-1.5 px-3 rounded-xl border border-current/15 hover:bg-current/5 text-xs flex items-center justify-center gap-2 transition"
            >
              <Download className="w-3.5 h-3.5" /> Exporter la discussion
            </button>
          )}

          <div className="flex items-center gap-2.5 pt-1">
            <div className="w-8 h-8 rounded-full bg-[#0B6E4F]/20 border border-[#0B6E4F]/40 flex items-center justify-center text-[#10B981] shrink-0">
              <User className="w-4 h-4" />
            </div>
            <div className="min-w-0 flex-1">
              <div className="text-xs font-semibold truncate">
                {session.user.prenom} {session.user.nom}
              </div>
              <div className="text-[11px] opacity-55 truncate">{session.user.email}</div>
            </div>
            <button
              onClick={() => setShowSettings(true)}
              title="Mon profil"
              className="p-1.5 rounded-lg opacity-65 hover:opacity-100 hover:bg-current/10"
            >
              <Settings className="w-4 h-4" />
            </button>
            <button
              onClick={() => {
                saveSession(null);
                onSessionUpdate(null);
              }}
              title="Se déconnecter"
              className="p-1.5 rounded-lg text-rose-400 opacity-80 hover:opacity-100 hover:bg-rose-500/10"
            >
              <LogOut className="w-4 h-4" />
            </button>
          </div>
        </div>
      </aside>

      {/* Main workspace */}
      <main className="flex-1 flex flex-col min-w-0">
        <header className="h-13 border-b border-current/10 px-4 flex items-center justify-between">
          <div className="flex items-center gap-2.5 min-w-0">
            <button onClick={() => setSidebarOpen(true)} className="md:hidden p-1.5">
              <Menu className="w-5 h-5" />
            </button>
            {sidebarCollapsed && (
              <button
                onClick={() => setSidebarCollapsed(false)}
                title="Ouvrir le menu"
                className="hidden md:inline-flex p-1.5 rounded-lg opacity-70 hover:opacity-100 hover:bg-current/10"
              >
                <PanelLeftOpen className="w-4 h-4" />
              </button>
            )}
            <span className="text-sm font-medium truncate">{activeThreadTitle}</span>
          </div>

          <div className="flex items-center gap-2 shrink-0">
            <button
              onClick={() => setDarkMode(!darkMode)}
              title={darkMode ? "Mode clair" : "Mode sombre"}
              className="p-2 rounded-xl border border-current/15 opacity-75 hover:opacity-100 transition"
            >
              {darkMode ? <Sun className="w-4 h-4" /> : <Moon className="w-4 h-4" />}
            </button>
            {/* Pastille passive En ligne / Hors ligne (non cliquable, sans détails techniques) */}
            <span
              className={`inline-flex items-center gap-1.5 text-xs px-2.5 py-1 rounded-full border select-none ${
                isOnline
                  ? "bg-emerald-500/10 text-emerald-400 border-emerald-500/30"
                  : "bg-amber-500/10 text-amber-400 border-amber-500/30"
              }`}
            >
              <span className={`w-2 h-2 rounded-full ${isOnline ? "bg-emerald-400" : "bg-amber-400"}`} />
              {isOnline ? "En ligne" : "Hors ligne"}
            </span>
          </div>
        </header>

        {activeView === "library" ? (
          <LawLibraryView
            articlesByLaw={articlesByLaw}
            loading={lawsLoading}
            darkMode={darkMode}
            onAskAboutArticle={(law: LawMetaInfo, art: LawArticle) => {
              setLawFilter(law.id);
              sendQuestion(`Explique-moi simplement l'article ${art.article} de la ${law.badge} (${law.title}).`);
            }}
          />
        ) : (
          <>
            {messages.length === 0 ? (
              /* Écran d'accueil centré façon Claude AI */
              <div className="flex-1 flex flex-col items-center justify-center px-4 py-8 overflow-y-auto">
                <div className="w-full max-w-2xl space-y-6">
                  <div className="text-center space-y-3">
                    <BrandLogo className="w-14 h-14 mx-auto rounded-2xl shadow-md" />
                    <h2 className="text-2xl sm:text-3xl font-serif font-medium tracking-tight">
                      Bonjour {session.user.prenom}, comment puis-je vous aider ?
                    </h2>
                    <p className="text-sm opacity-65 max-w-md mx-auto">
                      Posez votre question sur le droit du numérique ou le Code pénal du Bénin.
                    </p>
                  </div>

                  {/* Boîte de saisie centrée style Claude */}
                  <form
                    onSubmit={(e) => {
                      e.preventDefault();
                      sendQuestion();
                    }}
                    className={`border rounded-3xl p-3 space-y-3 ${inputBoxCls}`}
                  >
                    <textarea
                      rows={2}
                      value={input}
                      onChange={(e) => setInput(e.target.value)}
                      onKeyDown={(e) => {
                        if (e.key === "Enter" && !e.shiftKey) {
                          e.preventDefault();
                          sendQuestion();
                        }
                      }}
                      placeholder="Décrivez votre situation ou posez une question juridique…"
                      className="w-full bg-transparent px-2 py-1 text-sm sm:text-base resize-none focus:outline-none"
                    />
                    <div className="flex items-center justify-between gap-2 pt-1">
                      <select
                        value={lawFilter}
                        onChange={(e) => setLawFilter(e.target.value)}
                        className="text-xs bg-transparent border border-current/15 rounded-xl px-2.5 py-1.5 opacity-80 focus:outline-none"
                      >
                        <option value="" className="text-black">Toutes les lois du corpus</option>
                        {LAW_CATALOG.map((l) => (
                          <option key={l.id} value={l.id} className="text-black">
                            {l.badge} · {l.title}
                          </option>
                        ))}
                      </select>

                      <button
                        type="submit"
                        disabled={loading || !input.trim()}
                        className="w-9 h-9 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 disabled:opacity-40 text-white flex items-center justify-center transition"
                      >
                        <Send className="w-4 h-4" />
                      </button>
                    </div>
                  </form>

                  <div className="flex flex-wrap justify-center gap-2">
                    {SUGGESTED_QUESTIONS.map((q) => (
                      <button
                        key={q}
                        onClick={() => sendQuestion(q)}
                        className={`px-3.5 py-2 rounded-full border text-xs hover:border-[#0B6E4F] transition ${cardCls}`}
                      >
                        {q}
                      </button>
                    ))}
                  </div>
                </div>
              </div>
            ) : (
              /* Fil de discussion style Claude AI */
              <>
                <div className="flex-1 overflow-y-auto px-4 py-6">
                  <div className="max-w-3xl mx-auto space-y-6">
                    {messages.map((m) => (
                      <div key={m.id} className={`flex ${m.role === "user" ? "justify-end" : "justify-start"}`}>
                        {m.role === "user" ? (
                          <div className={`max-w-[85%] rounded-2xl px-4 py-3 text-sm whitespace-pre-wrap ${cardCls}`}>
                            {m.content}
                          </div>
                        ) : (
                          <div className="w-full flex gap-3.5 items-start">
                            <BrandLogo className="w-7 h-7 rounded-lg shrink-0 mt-0.5 shadow-xs" />
                            <div className="min-w-0 flex-1 space-y-3">
                              <div className={`prose prose-sm sm:prose-base max-w-none leading-relaxed ${darkMode ? "prose-invert" : ""}`}>
                                <ReactMarkdown remarkPlugins={[remarkGfm]}>
                                  {m.content || (loading ? "…" : "")}
                                </ReactMarkdown>
                              </div>

                              {m.sources && m.sources.length > 0 && (
                                <div className="pt-1 space-y-2">
                                  <button
                                    type="button"
                                    onClick={() =>
                                      setExpandedSources((prev) => ({ ...prev, [m.id]: !prev[m.id] }))
                                    }
                                    className="inline-flex items-center gap-1.5 text-xs font-medium text-[#10B981] hover:underline"
                                  >
                                    <BookOpen className="w-3.5 h-3.5" />
                                    Sources juridiques ({m.sources.length})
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
                                            <span className="font-semibold text-[#10B981]">
                                              {src.label}
                                              {src.is_cross_ref && (
                                                <span className="ml-2 px-1.5 py-0.5 text-[10px] rounded bg-amber-500/15 text-amber-400">
                                                  Renvoi cité
                                                </span>
                                              )}
                                            </span>
                                            <button
                                              onClick={() => openArticle(src)}
                                              className="text-[11px] opacity-70 hover:opacity-100 underline"
                                            >
                                              Lire l&apos;article complet
                                            </button>
                                          </div>
                                          {src.ctx && <div className="text-[11px] opacity-55">{src.ctx}</div>}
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
                    {statusMsg && <div className="text-xs text-[#10B981] animate-pulse pl-10">{statusMsg}</div>}
                    <div ref={endRef} />
                  </div>
                </div>

                <footer className="px-4 pb-4 pt-2">
                  <div className="max-w-3xl mx-auto space-y-2">
                    <form
                      onSubmit={(e) => {
                        e.preventDefault();
                        sendQuestion();
                      }}
                      className={`border rounded-2xl p-2 flex items-end gap-2 ${inputBoxCls}`}
                    >
                      <input
                        type="text"
                        value={input}
                        onChange={(e) => setInput(e.target.value)}
                        placeholder="Répondre à CodeNum BJ…"
                        disabled={loading}
                        className="flex-1 bg-transparent px-3 py-2 text-sm focus:outline-none"
                      />
                      <select
                        value={lawFilter}
                        onChange={(e) => setLawFilter(e.target.value)}
                        className="hidden sm:block text-xs bg-transparent border border-current/15 rounded-xl px-2 py-2 opacity-75 focus:outline-none"
                      >
                        <option value="" className="text-black">Toutes les lois</option>
                        {LAW_CATALOG.map((l) => (
                          <option key={l.id} value={l.id} className="text-black">
                            {l.badge}
                          </option>
                        ))}
                      </select>
                      <button
                        type="submit"
                        disabled={loading || !input.trim()}
                        className="p-2.5 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 disabled:opacity-40 text-white transition"
                      >
                        <Send className="w-4 h-4" />
                      </button>
                    </form>
                    <p className="text-[11px] text-center opacity-50">
                      Information générale uniquement — ne remplace pas l&apos;avis d&apos;un professionnel du droit.
                    </p>
                  </div>
                </footer>
              </>
            )}
          </>
        )}
      </main>

      {/* Modale lecture complète d'article */}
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

      {/* Modale Profil uniquement (aucune URL ni paramètre technique) */}
      {showSettings && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <form
            onSubmit={handleSaveSettings}
            className={`border rounded-2xl max-w-md w-full p-6 space-y-4 ${cardCls}`}
          >
            <div className="flex items-center justify-between">
              <h3 className="font-bold">Mon profil</h3>
              <button type="button" onClick={() => setShowSettings(false)} className="opacity-65">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs opacity-70 mb-1">Nom</label>
                <input
                  value={profileNom}
                  onChange={(e) => setProfileNom(e.target.value)}
                  required
                  className={`w-full border rounded-xl px-3 py-2 text-sm ${inputBoxCls}`}
                />
              </div>
              <div>
                <label className="block text-xs opacity-70 mb-1">Prénom</label>
                <input
                  value={profilePrenom}
                  onChange={(e) => setProfilePrenom(e.target.value)}
                  required
                  className={`w-full border rounded-xl px-3 py-2 text-sm ${inputBoxCls}`}
                />
              </div>
            </div>
            <div>
              <label className="block text-xs opacity-70 mb-1">Date de naissance</label>
              <input
                type="date"
                value={profileDob}
                onChange={(e) => setProfileDob(e.target.value)}
                required
                className={`w-full border rounded-xl px-3 py-2 text-sm ${inputBoxCls}`}
              />
            </div>
            <button
              type="submit"
              className="w-full py-2.5 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 text-white font-semibold"
            >
              Enregistrer
            </button>
          </form>
        </div>
      )}
    </div>
  );
}
