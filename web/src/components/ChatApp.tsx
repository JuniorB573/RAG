"use client";

import React, { useEffect, useRef, useState } from "react";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import {
  Scale,
  Send,
  Wifi,
  WifiOff,
  LogOut,
  Plus,
  Download,
  BookOpen,
  ShieldCheck,
  AlertTriangle,
  ChevronDown,
  ChevronUp,
  Sparkles,
  User,
  Settings,
  X,
  Menu,
  Sun,
  Moon,
} from "lucide-react";
import {
  fetchFullArticle,
  fetchHealth,
  getApiUrl,
  setCustomApiUrl,
  streamChat,
  updateProfile,
} from "@/lib/api";
import { saveSession, StoredSession } from "@/lib/offlineAuth";
import { ChatMessage, HealthResponse, ProviderMode, SourceItem } from "@/lib/types";

const SUGGESTED_QUESTIONS = [
  "Quelqu'un a publié ma photo sur Facebook sans mon accord. Que dit la loi ?",
  "Quelle est la sanction du harcèlement par message électronique ou WhatsApp ?",
  "Est-ce puni de pirater le compte email de quelqu'un ?",
  "Que dit la loi sur l'usurpation d'identité en ligne ?",
  "Comment demander l'accès ou la suppression de mes données personnelles ?",
  "Quelle est la valeur juridique d'une signature électronique au Bénin ?",
];

interface ChatAppProps {
  session: StoredSession;
  onSessionUpdate: (s: StoredSession | null) => void;
}

export default function ChatApp({ session, onSessionUpdate }: ChatAppProps) {
  const storageKey = `codenumbj_chat_${session.user.id}`;
  const [messages, setMessages] = useState<ChatMessage[]>([]);
  const [input, setInput] = useState("");
  const [loading, setLoading] = useState(false);
  const [statusMsg, setStatusMsg] = useState<string | null>(null);

  const [darkMode, setDarkMode] = useState(true);
  const [providerMode, setProviderMode] = useState<ProviderMode>("auto");
  const [lawFilter, setLawFilter] = useState<string>("");
  const [health, setHealth] = useState<HealthResponse | null>(null);
  const [sidebarOpen, setSidebarOpen] = useState(false);

  const [expandedSources, setExpandedSources] = useState<Record<string, boolean>>({});
  const [articleModal, setArticleModal] = useState<{ loi: string; article: string; ctx: string; text: string } | null>(
    null
  );
  const [showSettings, setShowSettings] = useState(false);
  const [apiUrlInput, setApiUrlInput] = useState("");
  const [profileNom, setProfileNom] = useState(session.user.nom);
  const [profilePrenom, setProfilePrenom] = useState(session.user.prenom);
  const [profileDob, setProfileDob] = useState(session.user.date_naissance);

  const endRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    const savedTheme = localStorage.getItem("codenumbj_theme");
    if (savedTheme === "light") setDarkMode(false);
    setApiUrlInput(getApiUrl());
    try {
      const saved = localStorage.getItem(storageKey);
      if (saved) setMessages(JSON.parse(saved));
    } catch {}
  }, [storageKey]);

  useEffect(() => {
    localStorage.setItem("codenumbj_theme", darkMode ? "dark" : "light");
  }, [darkMode]);

  useEffect(() => {
    try {
      localStorage.setItem(storageKey, JSON.stringify(messages.slice(-40)));
    } catch {}
  }, [messages, storageKey]);

  useEffect(() => {
    const refresh = async () => setHealth(await fetchHealth());
    refresh();
    const id = setInterval(refresh, 20000);
    window.addEventListener("online", refresh);
    window.addEventListener("offline", refresh);
    return () => {
      clearInterval(id);
      window.removeEventListener("online", refresh);
      window.removeEventListener("offline", refresh);
    };
  }, []);

  useEffect(() => {
    endRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages, statusMsg]);

  const sendQuestion = async (rawQ?: string) => {
    const q = (rawQ ?? input).trim();
    if (!q || loading) return;
    if (!rawQ) setInput("");

    const userMsg: ChatMessage = { id: `u-${Date.now()}`, role: "user", content: q };
    const assistantId = `a-${Date.now()}`;
    const placeholder: ChatMessage = { id: assistantId, role: "assistant", content: "" };

    const historyForApi = messages.slice(-8).map((m) => ({ role: m.role, content: m.content }));
    setMessages((prev) => [...prev, userMsg, placeholder]);
    setLoading(true);
    setStatusMsg("Initialisation…");

    let accText = "";
    let sourcesBuf: SourceItem[] = [];
    let strategyBuf = "";

    await streamChat(
      {
        question: q,
        provider_mode: providerMode,
        law_filter: lawFilter || null,
        history: historyForApi,
      },
      {
        onStatus: (m) => setStatusMsg(m),
        onSources: (srcs, strat) => {
          sourcesBuf = srcs;
          strategyBuf = strat;
          setMessages((prev) =>
            prev.map((m) => (m.id === assistantId ? { ...m, sources: srcs, retrieval_strategy: strat } : m))
          );
        },
        onToken: (piece) => {
          accText += piece;
          setMessages((prev) =>
            prev.map((m) => (m.id === assistantId ? { ...m, content: accText } : m))
          );
        },
        onDone: (payload) => {
          setMessages((prev) =>
            prev.map((m) =>
              m.id === assistantId
                ? {
                    ...m,
                    content: payload.answer || accText,
                    sources: sourcesBuf,
                    retrieval_strategy: strategyBuf,
                    provider: payload.provider,
                    model: payload.model,
                    latency_s: payload.latency_s,
                    refused: payload.refused,
                    citation_check: payload.citation_check,
                  }
                : m
            )
          );
          setStatusMsg(null);
          setLoading(false);
        },
        onError: (errMsg) => {
          setMessages((prev) =>
            prev.map((m) => (m.id === assistantId ? { ...m, content: `⚠️ ${errMsg}` } : m))
          );
          setStatusMsg(null);
          setLoading(false);
        },
      }
    );
  };

  const exportMarkdown = () => {
    const header = `# Conversation CodeNum BJ\nUtilisateur : ${session.user.prenom} ${session.user.nom}\nDate : ${new Date().toLocaleString("fr-FR")}\n\n---\n\n`;
    const body = messages
      .map((m) => `### ${m.role === "user" ? "Question" : "Assistant"}\n${m.content}`)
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
    if (!src.article || !health) {
      setArticleModal({
        loi: src.loi,
        article: src.article || "Extrait",
        ctx: src.ctx || "",
        text: src.text,
      });
      return;
    }
    try {
      const full = await fetchFullArticle(src.loi, src.article);
      setArticleModal(full);
    } catch {
      setArticleModal({
        loi: src.loi,
        article: src.article,
        ctx: src.ctx || "",
        text: src.text,
      });
    }
  };

  const handleSaveSettings = async (e: React.FormEvent) => {
    e.preventDefault();
    setCustomApiUrl(apiUrlInput);
    const updated = await updateProfile(session, {
      nom: profileNom,
      prenom: profilePrenom,
      date_naissance: profileDob,
    });
    onSessionUpdate(updated);
    setHealth(await fetchHealth());
    setShowSettings(false);
  };

  const geminiOk = Boolean(health?.runtime?.gemini?.available);
  const ollamaOk = Boolean(health?.runtime?.ollama?.available);

  const pageCls = darkMode ? "bg-[#07100D] text-slate-100" : "bg-[#F8FAFC] text-slate-900";
  const sideCls = darkMode
    ? "bg-[#0F1B17] border-[#1E352D]"
    : "bg-white border-slate-200";
  const cardCls = darkMode
    ? "bg-[#0F1B17] border-[#1E352D] text-slate-100"
    : "bg-white border-slate-200 text-slate-900 shadow-sm";
  const inputCls = darkMode
    ? "bg-[#07100D] border-[#1E352D] text-slate-100"
    : "bg-slate-50 border-slate-300 text-slate-900";

  return (
    <div className={`h-screen flex overflow-hidden transition-colors ${pageCls}`}>
      <aside
        className={`${
          sidebarOpen ? "translate-x-0" : "-translate-x-full"
        } md:translate-x-0 fixed md:static inset-y-0 left-0 z-30 w-72 border-r flex flex-col transition-transform ${sideCls}`}
      >
        <div className={`p-4 border-b flex items-center justify-between ${darkMode ? "border-[#1E352D]" : "border-slate-200"}`}>
          <div className="flex items-center gap-2.5">
            <div className="w-9 h-9 rounded-xl bg-[#0B6E4F]/20 border border-[#F4C95D]/40 flex items-center justify-center text-[#F4C95D]">
              <Scale className="w-5 h-5" />
            </div>
            <div>
              <div className="font-bold text-sm">CodeNum BJ</div>
              <div className="text-[11px] text-slate-400">
                {health ? `${health.chunks_count} extraits prêts` : "Mode PWA hors ligne"}
              </div>
            </div>
          </div>
          <button onClick={() => setSidebarOpen(false)} className="md:hidden text-slate-400">
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="p-4 space-y-4 flex-1 overflow-y-auto text-xs">
          <button
            onClick={() => {
              setMessages([]);
              setSidebarOpen(false);
            }}
            className="w-full py-2.5 px-3 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 text-white font-semibold flex items-center justify-center gap-2 transition"
          >
            <Plus className="w-4 h-4" /> Nouvelle discussion
          </button>

          <div>
            <label className="block text-slate-400 font-medium mb-1.5">Mode de fonctionnement</label>
            <select
              value={providerMode}
              onChange={(e) => setProviderMode(e.target.value as ProviderMode)}
              className={`w-full border rounded-xl px-3 py-2 text-xs focus:outline-none focus:border-[#0B6E4F] ${inputCls}`}
            >
              <option value="auto">Auto (En ligne + Secours hors ligne)</option>
              <option value="online">En ligne uniquement (Gemini)</option>
              <option value="offline">100 % Hors ligne (Local / PWA)</option>
            </select>
          </div>

          <div>
            <label className="block text-slate-400 font-medium mb-1.5">Filtrer par texte de loi</label>
            <select
              value={lawFilter}
              onChange={(e) => setLawFilter(e.target.value)}
              className={`w-full border rounded-xl px-3 py-2 text-xs focus:outline-none focus:border-[#0B6E4F] ${inputCls}`}
            >
              <option value="">Toutes les lois (Numérique + Pénal + 2020-35)</option>
              <option value="CODE-DU-NUMERIQUE">Code du numérique (Loi 2017-20)</option>
              <option value="LOI-2020-35-CODE-NUMERIQUE">Loi n° 2020-35 (Modification 2021)</option>
              <option value="le-nouveau-code-penal-2018">Code pénal (Loi 2018-16)</option>
            </select>
          </div>

          <div className={`border rounded-xl p-3 space-y-2 ${darkMode ? "bg-[#07100D]/70 border-[#1E352D]" : "bg-slate-50 border-slate-200"}`}>
            <div className="font-semibold">État des moteurs</div>
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Serveur FastAPI</span>
              <span className={health ? "text-emerald-500 font-medium" : "text-amber-500 font-medium"}>
                {health ? "Connecté" : "PWA Locale"}
              </span>
            </div>
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Gemini Cloud</span>
              <span className={geminiOk ? "text-emerald-500" : "text-slate-400"}>
                {geminiOk ? "Prêt" : "Indisponible"}
              </span>
            </div>
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Ollama Local</span>
              <span className={ollamaOk ? "text-emerald-500" : "text-slate-400"}>
                {ollamaOk ? health?.runtime?.ollama?.selected : "Non détecté"}
              </span>
            </div>
            <div className="flex items-center justify-between">
              <span className="text-slate-400">Extractif Hors ligne</span>
              <span className="text-emerald-500">Toujours prêt</span>
            </div>
          </div>

          {messages.length > 0 && (
            <button
              onClick={exportMarkdown}
              className={`w-full py-2 px-3 rounded-xl border flex items-center justify-center gap-2 transition ${
                darkMode ? "border-[#1E352D] hover:bg-[#142620] text-slate-300" : "border-slate-300 hover:bg-slate-100 text-slate-700"
              }`}
            >
              <Download className="w-4 h-4" /> Exporter (.md)
            </button>
          )}
        </div>

        <div className={`p-3 border-t space-y-2 ${darkMode ? "border-[#1E352D]" : "border-slate-200"}`}>
          <div className="flex items-center gap-2.5">
            <div className="w-8 h-8 rounded-full bg-[#0B6E4F]/20 border border-[#F4C95D]/40 flex items-center justify-center text-[#F4C95D] shrink-0">
              <User className="w-4 h-4" />
            </div>
            <div className="min-w-0 flex-1">
              <div className="text-xs font-semibold truncate">
                {session.user.prenom} {session.user.nom}
              </div>
              <div className="text-[11px] text-slate-400 truncate">{session.user.email}</div>
            </div>
            <button
              onClick={() => setShowSettings(true)}
              title="Paramètres & Profil"
              className="p-1.5 rounded-lg hover:bg-emerald-500/10 text-slate-400"
            >
              <Settings className="w-4 h-4" />
            </button>
            <button
              onClick={() => {
                saveSession(null);
                onSessionUpdate(null);
              }}
              title="Déconnexion"
              className="p-1.5 rounded-lg hover:bg-rose-500/10 text-rose-500"
            >
              <LogOut className="w-4 h-4" />
            </button>
          </div>
        </div>
      </aside>

      <main className="flex-1 flex flex-col min-w-0">
        <header className={`h-14 border-b px-4 flex items-center justify-between backdrop-blur ${darkMode ? "border-[#1E352D] bg-[#07100D]/80" : "border-slate-200 bg-white/80"}`}>
          <div className="flex items-center gap-3">
            <button onClick={() => setSidebarOpen(true)} className="md:hidden">
              <Menu className="w-5 h-5" />
            </button>
            <span className="text-sm font-semibold">CodeNum BJ — Droit du Numérique (Bénin)</span>
          </div>
          <div className="flex items-center gap-2">
            <button
              onClick={() => setDarkMode(!darkMode)}
              title={darkMode ? "Passer en mode clair" : "Passer en mode sombre"}
              className={`p-2 rounded-xl border ${darkMode ? "border-[#1E352D] text-[#F4C95D] hover:bg-[#0F1B17]" : "border-slate-200 text-amber-600 hover:bg-slate-100"}`}
            >
              {darkMode ? <Sun className="w-4 h-4" /> : <Moon className="w-4 h-4" />}
            </button>
            <span
              className={`inline-flex items-center gap-1.5 text-xs px-2.5 py-1 rounded-full border ${
                health && (geminiOk || ollamaOk)
                  ? "bg-emerald-500/10 text-emerald-500 border-emerald-500/30"
                  : "bg-amber-500/10 text-amber-500 border-amber-500/30"
              }`}
            >
              {health ? <Wifi className="w-3.5 h-3.5" /> : <WifiOff className="w-3.5 h-3.5" />}
              {providerMode === "offline"
                ? "100 % Hors ligne"
                : health
                  ? geminiOk
                    ? "En ligne (Gemini)"
                    : "Local (FastAPI)"
                  : "Hors ligne (PWA)"}
            </span>
          </div>
        </header>

        <div className="flex-1 overflow-y-auto px-4 py-6">
          <div className="max-w-3xl mx-auto space-y-6">
            {messages.length === 0 ? (
              <div className="py-8 space-y-6">
                <div className="text-center space-y-2">
                  <div className="w-14 h-14 mx-auto rounded-2xl bg-[#0B6E4F]/20 border border-[#F4C95D]/40 flex items-center justify-center text-[#F4C95D]">
                    <Sparkles className="w-7 h-7" />
                  </div>
                  <h2 className="text-xl font-bold">Bonjour {session.user.prenom}, comment puis-je vous éclairer ?</h2>
                  <p className="text-sm text-slate-400 max-w-lg mx-auto">
                    Posez votre question en langage courant. Chaque réponse s&apos;appuie uniquement sur les textes officiels du Bénin et résout automatiquement les renvois d&apos;articles.
                  </p>
                </div>

                <div className="grid sm:grid-cols-2 gap-3">
                  {SUGGESTED_QUESTIONS.map((q) => (
                    <button
                      key={q}
                      onClick={() => sendQuestion(q)}
                      className={`text-left p-3.5 rounded-xl border hover:border-[#0B6E4F] text-xs sm:text-sm transition ${cardCls}`}
                    >
                      {q}
                    </button>
                  ))}
                </div>
              </div>
            ) : (
              messages.map((m) => (
                <div key={m.id} className={`flex ${m.role === "user" ? "justify-end" : "justify-start"}`}>
                  <div
                    className={`max-w-[90%] sm:max-w-[85%] rounded-2xl px-4 py-3.5 ${
                      m.role === "user" ? "bg-[#0B6E4F] text-white" : `border ${cardCls}`
                    }`}
                  >
                    {m.role === "user" ? (
                      <p className="text-sm whitespace-pre-wrap">{m.content}</p>
                    ) : (
                      <div className="space-y-3">
                        <div className={`prose prose-sm max-w-none leading-relaxed ${darkMode ? "prose-invert" : ""}`}>
                          <ReactMarkdown remarkPlugins={[remarkGfm]}>
                            {m.content || (loading ? "…" : "")}
                          </ReactMarkdown>
                        </div>

                        {m.provider && (
                          <div className={`flex flex-wrap items-center gap-2 pt-2 border-t text-[11px] text-slate-400 ${darkMode ? "border-[#1E352D]" : "border-slate-200"}`}>
                            <span className={`px-2 py-0.5 rounded-md ${darkMode ? "bg-[#142620] text-[#F4C95D]" : "bg-emerald-50 text-emerald-800"}`}>
                              {m.provider} · {m.model}
                            </span>
                            {typeof m.latency_s === "number" && <span>{m.latency_s.toFixed(2)}s</span>}
                            {m.citation_check && m.citation_check.cited.length > 0 && (
                              <span
                                className={`inline-flex items-center gap-1 px-2 py-0.5 rounded-md ${
                                  m.citation_check.all_verified
                                    ? "bg-emerald-500/10 text-emerald-500"
                                    : "bg-amber-500/10 text-amber-500"
                                }`}
                              >
                                <ShieldCheck className="w-3 h-3" />
                                {m.citation_check.all_verified
                                  ? "Citations vérifiées"
                                  : `À vérifier : ${m.citation_check.ungrounded.join(", ")}`}
                              </span>
                            )}
                          </div>
                        )}

                        {m.sources && m.sources.length > 0 && (
                          <div className="pt-1 space-y-1.5">
                            <button
                              type="button"
                              onClick={() =>
                                setExpandedSources((prev) => ({ ...prev, [m.id]: !prev[m.id] }))
                              }
                              className="inline-flex items-center gap-1.5 text-xs font-medium text-[#0B6E4F] dark:text-[#F4C95D] hover:underline"
                            >
                              <BookOpen className="w-3.5 h-3.5" />
                              {m.sources.length} article(s) source(s)
                              {expandedSources[m.id] ? (
                                <ChevronUp className="w-3.5 h-3.5" />
                              ) : (
                                <ChevronDown className="w-3.5 h-3.5" />
                              )}
                            </button>

                            {expandedSources[m.id] && (
                              <div className="space-y-2 pt-1">
                                {m.sources.map((src, i) => (
                                  <div
                                    key={`${src.label}-${i}`}
                                    className={`p-3 rounded-xl border text-xs space-y-1.5 ${darkMode ? "bg-[#07100D]/90 border-[#1E352D]" : "bg-slate-50 border-slate-200"}`}
                                  >
                                    <div className="flex items-center justify-between gap-2">
                                      <span className="font-semibold text-emerald-500">
                                        {src.label}
                                        {src.is_cross_ref && (
                                          <span className="ml-2 px-1.5 py-0.5 text-[10px] rounded bg-amber-500/20 text-amber-500">
                                            Renvoi automatique
                                          </span>
                                        )}
                                      </span>
                                      <button
                                        onClick={() => openArticle(src)}
                                        className="text-[11px] text-slate-400 hover:text-emerald-400 underline"
                                      >
                                        Lire l&apos;article complet
                                      </button>
                                    </div>
                                    {src.ctx && <div className="text-[11px] text-slate-400">{src.ctx}</div>}
                                    <p className="whitespace-pre-wrap leading-relaxed line-clamp-6">
                                      {src.text}
                                    </p>
                                  </div>
                                ))}
                              </div>
                            )}
                          </div>
                        )}
                      </div>
                    )}
                  </div>
                </div>
              ))
            )}
            {statusMsg && <div className="text-xs text-emerald-500 animate-pulse">{statusMsg}</div>}
            <div ref={endRef} />
          </div>
        </div>

        <footer className={`border-t p-3 sm:p-4 ${darkMode ? "border-[#1E352D] bg-[#07100D]" : "border-slate-200 bg-white"}`}>
          <div className="max-w-3xl mx-auto space-y-2">
            <form
              onSubmit={(e) => {
                e.preventDefault();
                sendQuestion();
              }}
              className="flex gap-2"
            >
              <input
                type="text"
                value={input}
                onChange={(e) => setInput(e.target.value)}
                placeholder="Posez votre question juridique (ex: sanction harcèlement en ligne)…"
                disabled={loading}
                className={`flex-1 border rounded-xl px-4 py-3 text-sm focus:outline-none focus:border-[#0B6E4F] ${inputCls}`}
              />
              <button
                type="submit"
                disabled={loading || !input.trim()}
                className="px-4 py-3 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 disabled:opacity-50 text-white font-medium flex items-center gap-2 transition"
              >
                <Send className="w-4 h-4" />
                <span className="hidden sm:inline">Envoyer</span>
              </button>
            </form>
            <p className="text-[11px] text-slate-400 flex items-center gap-1.5">
              <AlertTriangle className="w-3.5 h-3.5 text-amber-500 shrink-0" />
              Information générale uniquement — ne remplace pas un avocat. Ne saisissez pas de données personnelles sensibles.
            </p>
          </div>
        </footer>
      </main>

      {articleModal && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <div className={`border rounded-2xl max-w-2xl w-full max-h-[80vh] flex flex-col ${cardCls}`}>
            <div className={`p-4 border-b flex items-center justify-between ${darkMode ? "border-[#1E352D]" : "border-slate-200"}`}>
              <div>
                <h3 className="font-bold text-emerald-500">
                  {articleModal.loi} — Article {articleModal.article}
                </h3>
                {articleModal.ctx && <p className="text-xs text-slate-400">{articleModal.ctx}</p>}
              </div>
              <button onClick={() => setArticleModal(null)} className="text-slate-400 hover:text-emerald-400">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="p-5 overflow-y-auto text-sm whitespace-pre-wrap leading-relaxed">
              {articleModal.text}
            </div>
          </div>
        </div>
      )}

      {showSettings && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <form
            onSubmit={handleSaveSettings}
            className={`border rounded-2xl max-w-md w-full p-6 space-y-4 ${cardCls}`}
          >
            <div className="flex items-center justify-between">
              <h3 className="font-bold">Profil &amp; Serveur API</h3>
              <button type="button" onClick={() => setShowSettings(false)} className="text-slate-400">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs text-slate-400 mb-1">Nom</label>
                <input
                  value={profileNom}
                  onChange={(e) => setProfileNom(e.target.value)}
                  required
                  className={`w-full border rounded-xl px-3 py-2 text-sm ${inputCls}`}
                />
              </div>
              <div>
                <label className="block text-xs text-slate-400 mb-1">Prénom</label>
                <input
                  value={profilePrenom}
                  onChange={(e) => setProfilePrenom(e.target.value)}
                  required
                  className={`w-full border rounded-xl px-3 py-2 text-sm ${inputCls}`}
                />
              </div>
            </div>
            <div>
              <label className="block text-xs text-slate-400 mb-1">Date de naissance</label>
              <input
                type="date"
                value={profileDob}
                onChange={(e) => setProfileDob(e.target.value)}
                required
                className={`w-full border rounded-xl px-3 py-2 text-sm ${inputCls}`}
              />
            </div>
            <div>
              <label className="block text-xs text-slate-400 mb-1">URL du backend FastAPI</label>
              <input
                value={apiUrlInput}
                onChange={(e) => setApiUrlInput(e.target.value)}
                placeholder="http://localhost:8000"
                className={`w-full border rounded-xl px-3 py-2 text-sm ${inputCls}`}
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
