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
  ChevronRight,
  ChevronUp,
  ChevronsUpDown,
  Check,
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
  Mic,
  MicOff,
  Volume2,
  Square,
  Globe,
  Pencil,
  MoreHorizontal,
  Pin,
  Camera,
  ImagePlus,
  Share2,
  Copy,
  RotateCw,
  ThumbsUp,
  ThumbsDown,
  ChevronLeft,
} from "lucide-react";
import { fetchFullArticle, fetchHealth, streamChat, updateProfile } from "@/lib/api";
import { ConversationThread } from "@/lib/conversations";
import { exportThreadAsPdf } from "@/lib/exportPdf";
import { getT, splitSpeechChunks, stripMarkdownForSpeech } from "@/lib/i18n";
import { LAW_CATALOG, LawArticle, LawMetaInfo, loadAllLawArticles } from "@/lib/laws";
import { saveSession, StoredSession } from "@/lib/offlineAuth";
import { createShareLink, PENDING_FORK_KEY } from "@/lib/share";
import { AppLang, ChatMessage, SourceItem } from "@/lib/types";
import BirthDatePicker from "./BirthDatePicker";
import BrandLogo from "./BrandLogo";
import LawLibraryView from "./LawLibraryView";

interface SpeechRecognitionAlternativeLike {
  transcript: string;
}

interface SpeechRecognitionResultLike {
  isFinal: boolean;
  0: SpeechRecognitionAlternativeLike;
}

interface SpeechRecognitionEventLike {
  resultIndex: number;
  results: ArrayLike<SpeechRecognitionResultLike>;
}

interface SpeechRecognitionInstanceLike {
  lang: string;
  interimResults: boolean;
  continuous: boolean;
  onresult: ((ev: SpeechRecognitionEventLike) => void) | null;
  onerror: ((ev: { error?: string }) => void) | null;
  onend: (() => void) | null;
  start: () => void;
  stop: () => void;
}

type SpeechRecognitionCtor = new () => SpeechRecognitionInstanceLike;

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
  const [threadStatus, setThreadStatus] = useState<Record<string, string>>({});
  const activeThreadIdRef = useRef<string | null>(null);
  const loading = Boolean(activeThreadId && threadStatus[activeThreadId]);
  const statusMsg = activeThreadId ? (threadStatus[activeThreadId] ?? null) : null;

  const [darkMode, setDarkMode] = useState(true);
  const [lang, setLang] = useState<AppLang>(session.user.lang === "en" ? "en" : "fr");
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
  const [profileMenuOpen, setProfileMenuOpen] = useState(false);
  const [langSubmenuOpen, setLangSubmenuOpen] = useState(false);
  const [editingThreadId, setEditingThreadId] = useState<string | null>(null);
  const [editingTitle, setEditingTitle] = useState("");
  const [threadMenuId, setThreadMenuId] = useState<string | null>(null);
  const [profileNom, setProfileNom] = useState(session.user.nom);
  const [profilePrenom, setProfilePrenom] = useState(session.user.prenom);
  const [profileDob, setProfileDob] = useState(session.user.date_naissance);
  const [profileLang, setProfileLang] = useState<AppLang>(session.user.lang === "en" ? "en" : "fr");
  const [settingsSaving, setSettingsSaving] = useState(false);
  const [settingsError, setSettingsError] = useState<string | null>(null);

  const [isListening, setIsListening] = useState(false);
  const [voiceError, setVoiceError] = useState<string | null>(null);
  const [speakingMessageId, setSpeakingMessageId] = useState<string | null>(null);
  const [pendingPhotos, setPendingPhotos] = useState<
    Array<{ id: string; dataUrl: string; base64: string; mime: string }>
  >([]);
  const [lightboxState, setLightboxState] = useState<{
    images: string[];
    index: number;
    angles: number[];
    pendingIds?: string[];
  } | null>(null);
  const [copiedMsgId, setCopiedMsgId] = useState<string | null>(null);
  const [editingMsgId, setEditingMsgId] = useState<string | null>(null);
  const [editingMsgText, setEditingMsgText] = useState("");
  const [photoMenuOpen, setPhotoMenuOpen] = useState(false);
  const [shareModal, setShareModal] = useState<{
    title: string;
    url: string;
    copied: boolean;
    loading?: boolean;
    error?: string;
  } | null>(null);
  const [sharingBusy, setSharingBusy] = useState(false);
  const shareCacheRef = useRef<Map<string, string>>(new Map());
  const shareReqIdRef = useRef<number>(0);

  const profileMenuRef = useRef<HTMLDivElement | null>(null);
  const cameraInputRef = useRef<HTMLInputElement | null>(null);
  const galleryInputRef = useRef<HTMLInputElement | null>(null);
  const chatTextareaRef = useRef<HTMLTextAreaElement | null>(null);
  const welcomeTextareaRef = useRef<HTMLTextAreaElement | null>(null);
  const recognitionRef = useRef<SpeechRecognitionInstanceLike | null>(null);
  const speechQueueIdRef = useRef<number>(0);
  const dictatingBaseRef = useRef<string>("");
  useEffect(() => {
    activeThreadIdRef.current = activeThreadId;
  }, [activeThreadId]);

  useEffect(() => {
    if (!activeThreadId) return;
    const live = threads.find((tItem) => tItem.id === activeThreadId);
    if (live) {
      setMessages(live.messages);
    }
  }, [threads, activeThreadId]);

  const endRef = useRef<HTMLDivElement | null>(null);

  const t = getT(lang);

  useEffect(() => {
    const savedTheme = localStorage.getItem("codenumbj_theme");
    if (savedTheme === "light") setDarkMode(false);
    try {
      const savedLang = localStorage.getItem("codenumbj_lang");
      if (session.user.lang === "en" || session.user.lang === "fr") {
        setLang(session.user.lang);
        setProfileLang(session.user.lang);
      } else if (savedLang === "en" || savedLang === "fr") {
        setLang(savedLang);
        setProfileLang(savedLang);
      }
      const raw = localStorage.getItem(threadsKey);
      let loadedThreads: ConversationThread[] = [];
      if (raw) {
        loadedThreads = JSON.parse(raw) as ConversationThread[];
        loadedThreads.sort((a, b) => {
          const pa = a.pinned ? 1 : 0;
          const pb = b.pinned ? 1 : 0;
          if (pa !== pb) return pb - pa;
          return b.updatedAt - a.updatedAt;
        });
      }

      const rawFork = localStorage.getItem(PENDING_FORK_KEY);
      if (rawFork) {
        localStorage.removeItem(PENDING_FORK_KEY);
        const fork = JSON.parse(rawFork) as {
          title?: string;
          messages?: ConversationThread["messages"];
        };
        if (Array.isArray(fork.messages) && fork.messages.length > 0) {
          const forkedId = `conv-${Date.now()}`;
          const forkedThread: ConversationThread = {
            id: forkedId,
            title: (fork.title || "CodeNum BJ").slice(0, 80),
            updatedAt: Date.now(),
            messages: fork.messages,
          };
          loadedThreads = [forkedThread, ...loadedThreads];
          localStorage.setItem(threadsKey, JSON.stringify(loadedThreads.slice(0, 30)));
          setActiveThreadId(forkedId);
          setMessages(fork.messages);
          setActiveView("chat");
        }
      }
      setThreads(loadedThreads);
    } catch {}
  }, [session.user.lang, threadsKey]);

  useEffect(() => {
    localStorage.setItem("codenumbj_theme", darkMode ? "dark" : "light");
  }, [darkMode]);

  useEffect(() => {
    const resize = (el: HTMLTextAreaElement | null) => {
      if (!el) return;
      el.style.height = "auto";
      el.style.height = `${Math.min(el.scrollHeight, 168)}px`;
    };
    resize(chatTextareaRef.current);
    resize(welcomeTextareaRef.current);
  }, [input, messages.length, activeView]);

  useEffect(() => {
    if (!profileMenuOpen && !threadMenuId && !photoMenuOpen) return;
    const onDown = (e: MouseEvent) => {
      const target = e.target as HTMLElement | null;
      if (profileMenuOpen && profileMenuRef.current && !profileMenuRef.current.contains(target)) {
        setProfileMenuOpen(false);
        setLangSubmenuOpen(false);
      }
      if (threadMenuId && !target?.closest("[data-thread-menu]")) {
        setThreadMenuId(null);
      }
      if (photoMenuOpen && !target?.closest("[data-photo-menu]")) {
        setPhotoMenuOpen(false);
      }
    };
    document.addEventListener("mousedown", onDown);
    return () => document.removeEventListener("mousedown", onDown);
  }, [profileMenuOpen, threadMenuId, photoMenuOpen]);

  useEffect(() => {
    return () => {
      try {
        recognitionRef.current?.stop();
      } catch {}
      if (typeof window !== "undefined" && "speechSynthesis" in window) {
        window.speechSynthesis.cancel();
      }
    };
  }, []);

  useEffect(() => {
    const checkOnline = async () => {
      const navOn = typeof navigator !== "undefined" ? navigator.onLine : true;
      if (!navOn) {
        setIsOnline(false);
        return;
      }
      const h = await fetchHealth();
      setIsOnline(Boolean(h));
    };
    const onOffline = () => setIsOnline(false);
    checkOnline();
    const id = setInterval(checkOnline, 12000);
    window.addEventListener("online", checkOnline);
    window.addEventListener("offline", onOffline);
    return () => {
      clearInterval(id);
      window.removeEventListener("online", checkOnline);
      window.removeEventListener("offline", onOffline);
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

  const handleLanguageSwitch = (nextLang: AppLang) => {
    setLang(nextLang);
    setProfileLang(nextLang);
    try {
      localStorage.setItem("codenumbj_lang", nextLang);
    } catch {}
    const updatedSession: StoredSession = {
      ...session,
      user: { ...session.user, lang: nextLang },
    };
    saveSession(updatedSession);
    onSessionUpdate(updatedSession);
    if (session.user.nom && session.user.prenom && session.user.date_naissance) {
      updateProfile(session, {
        nom: session.user.nom,
        prenom: session.user.prenom,
        date_naissance: session.user.date_naissance,
        lang: nextLang,
      }).catch(() => {});
    }
    if (typeof window !== "undefined" && "speechSynthesis" in window) {
      window.speechSynthesis.cancel();
      setSpeakingMessageId(null);
    }
  };

  const stopSpeech = () => {
    speechQueueIdRef.current += 1;
    if (typeof window !== "undefined" && "speechSynthesis" in window) {
      window.speechSynthesis.cancel();
    }
    setSpeakingMessageId(null);
  };

  const stopDictationCleanly = () => {
    const rec = recognitionRef.current;
    if (rec) {
      rec.onresult = null;
      rec.onerror = null;
      rec.onend = null;
      try {
        rec.stop();
      } catch {}
      recognitionRef.current = null;
    }
    dictatingBaseRef.current = "";
    setIsListening(false);
  };

  const pickProfessionalVoice = (targetLang: AppLang) => {
    const voices = window.speechSynthesis.getVoices();
    const targetPrefix = targetLang === "en" ? "en" : "fr";
    const candidates = voices.filter((v) => v.lang.toLowerCase().startsWith(targetPrefix));
    if (candidates.length === 0) return null;
    const preferred = candidates.find((v) =>
      /(natural|neural|google|microsoft|denise|henri|hortense|julie|thomas|amelie|paul)/i.test(v.name)
    );
    return preferred || candidates[0];
  };

  const toggleSpeakMessage = (msg: ChatMessage) => {
    if (typeof window === "undefined" || !("speechSynthesis" in window)) {
      setVoiceError(t.voiceUnsupported);
      return;
    }
    if (speakingMessageId === msg.id) {
      stopSpeech();
      return;
    }
    speechQueueIdRef.current += 1;
    const runId = speechQueueIdRef.current;
    window.speechSynthesis.cancel();

    const cleanText = stripMarkdownForSpeech(msg.content, lang);
    const chunks = splitSpeechChunks(cleanText, 220);
    if (chunks.length === 0) return;

    const voice = pickProfessionalVoice(lang);
    setVoiceError(null);
    setSpeakingMessageId(msg.id);

    const speakAt = (idx: number) => {
      if (speechQueueIdRef.current !== runId) return;
      if (idx >= chunks.length) {
        setSpeakingMessageId((curr) => (curr === msg.id ? null : curr));
        return;
      }
      const utterance = new SpeechSynthesisUtterance(chunks[idx]);
      utterance.lang = lang === "en" ? "en-US" : "fr-FR";
      if (voice) utterance.voice = voice;
      utterance.rate = 0.96;
      utterance.pitch = 1.0;
      utterance.onend = () => speakAt(idx + 1);
      utterance.onerror = () => {
        if (speechQueueIdRef.current === runId) {
          setSpeakingMessageId((curr) => (curr === msg.id ? null : curr));
        }
      };
      window.speechSynthesis.speak(utterance);
    };

    speakAt(0);
  };

  const toggleDictation = () => {
    if (isListening) {
      stopDictationCleanly();
      return;
    }

    if (typeof window === "undefined") return;
    const win = window as unknown as {
      SpeechRecognition?: SpeechRecognitionCtor;
      webkitSpeechRecognition?: SpeechRecognitionCtor;
    };
    const Ctor = win.SpeechRecognition || win.webkitSpeechRecognition;
    if (!Ctor) {
      setVoiceError(t.voiceUnsupported);
      return;
    }

    setVoiceError(null);
    const recognition = new Ctor();
    recognition.lang = lang === "en" ? "en-US" : "fr-FR";
    recognition.interimResults = true;
    recognition.continuous = true;
    dictatingBaseRef.current = input.trim();

    recognition.onresult = (ev: SpeechRecognitionEventLike) => {
      if (recognitionRef.current !== recognition) return;
      let transcript = "";
      for (let i = 0; i < ev.results.length; i += 1) {
        transcript += ev.results[i][0].transcript;
      }
      const prefix = dictatingBaseRef.current ? `${dictatingBaseRef.current} ` : "";
      const combined = `${prefix}${transcript}`.trimStart();
      const capitalized = combined ? combined.charAt(0).toUpperCase() + combined.slice(1) : "";
      setInput(capitalized);
    };

    recognition.onerror = () => {
      if (recognitionRef.current === recognition) {
        recognitionRef.current = null;
        setIsListening(false);
      }
    };
    recognition.onend = () => {
      if (recognitionRef.current === recognition) {
        recognitionRef.current = null;
        setIsListening(false);
      }
    };

    recognitionRef.current = recognition;
    setIsListening(true);
    recognition.start();
  };

  const persistThreads = (nextThreads: ConversationThread[]) => {
    const sorted = [...nextThreads].sort((a, b) => {
      const pa = a.pinned ? 1 : 0;
      const pb = b.pinned ? 1 : 0;
      if (pa !== pb) return pb - pa;
      return b.updatedAt - a.updatedAt;
    });
    setThreads(sorted);
    try {
      localStorage.setItem(threadsKey, JSON.stringify(sorted.slice(0, 30)));
    } catch {}
  };

  const togglePinThread = (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    const next = threads.map((tItem) =>
      tItem.id === id ? { ...tItem, pinned: !tItem.pinned } : tItem
    );
    persistThreads(next);
    setThreadMenuId(null);
  };

  const syncMessagesToThread = (threadId: string, msgs: ChatMessage[], firstQuestion?: string) => {
    setThreads((prev) => {
      const exists = prev.find((tItem) => tItem.id === threadId);
      const compactMsgs = msgs.map((m) => ({
        id: m.id,
        role: m.role,
        content: m.content,
        ...(m.createdAt ? { createdAt: m.createdAt } : {}),
        ...(m.feedback ? { feedback: m.feedback } : {}),
        ...(m.images && m.images.length > 0 ? { images: m.images } : {}),
        ...(m.imageDataUrl ? { imageDataUrl: m.imageDataUrl } : {}),
        sources: m.sources,
        refused: m.refused,
      }));
      let updated: ConversationThread[];
      if (exists) {
        updated = prev.map((tItem) =>
          tItem.id === threadId ? { ...tItem, updatedAt: Date.now(), messages: compactMsgs } : tItem
        );
      } else {
        const title = (firstQuestion || t.newChat).slice(0, 48);
        updated = [{ id: threadId, title, updatedAt: Date.now(), messages: compactMsgs }, ...prev];
      }
      updated.sort((a, b) => {
        const pa = a.pinned ? 1 : 0;
        const pb = b.pinned ? 1 : 0;
        if (pa !== pb) return pb - pa;
        return b.updatedAt - a.updatedAt;
      });
      try {
        localStorage.setItem(threadsKey, JSON.stringify(updated.slice(0, 30)));
      } catch {}
      return updated;
    });
  };

  const startNewChat = () => {
    stopSpeech();
    setActiveView("chat");
    activeThreadIdRef.current = null;
    setActiveThreadId(null);
    setMessages([]);
    setSidebarOpen(false);
  };

  const openThread = (thread: ConversationThread) => {
    stopSpeech();
    setActiveView("chat");
    activeThreadIdRef.current = thread.id;
    setActiveThreadId(thread.id);
    const live = threads.find((tItem) => tItem.id === thread.id) || thread;
    setMessages(
      live.messages.map((m) => ({
        id: m.id,
        role: m.role,
        content: m.content,
        createdAt: m.createdAt,
        feedback: m.feedback,
        images: m.images,
        imageDataUrl: m.imageDataUrl,
        sources: m.sources,
        refused: m.refused,
      }))
    );
    setSidebarOpen(false);
  };

  const deleteThread = (e: React.MouseEvent, id: string) => {
    e.stopPropagation();
    setThreadStatus((prev) => {
      const nextMap = { ...prev };
      delete nextMap[id];
      return nextMap;
    });
    const next = threads.filter((tItem) => tItem.id !== id);
    persistThreads(next);
    if (activeThreadId === id) {
      activeThreadIdRef.current = null;
      setActiveThreadId(null);
      setMessages([]);
    }
  };

  const startRenameThread = (e: React.MouseEvent, thread: ConversationThread) => {
    e.stopPropagation();
    setEditingThreadId(thread.id);
    setEditingTitle(thread.title);
  };

  const commitRenameThread = (id: string) => {
    const clean = editingTitle.trim();
    if (clean) {
      const next = threads.map((tItem) =>
        tItem.id === id ? { ...tItem, title: clean } : tItem
      );
      persistThreads(next);
    }
    setEditingThreadId(null);
    setEditingTitle("");
  };

  const compressImageFile = (
    file: File
  ): Promise<{ id: string; dataUrl: string; base64: string; mime: string } | null> =>
    new Promise((resolve) => {
      const reader = new FileReader();
      reader.onload = () => {
        const rawUrl = String(reader.result || "");
        const img = new Image();
        img.onload = () => {
          const maxSide = 1024;
          const scale = Math.min(1, maxSide / Math.max(img.width || 1, img.height || 1));
          const w = Math.max(1, Math.round(img.width * scale));
          const h = Math.max(1, Math.round(img.height * scale));
          const canvas = document.createElement("canvas");
          canvas.width = w;
          canvas.height = h;
          const ctx = canvas.getContext("2d");
          if (ctx) {
            ctx.drawImage(img, 0, 0, w, h);
            const dataUrl = canvas.toDataURL("image/jpeg", 0.78);
            const base64 = dataUrl.split(",")[1] || "";
            resolve({
              id: `ph-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`,
              dataUrl,
              base64,
              mime: "image/jpeg",
            });
          } else {
            resolve(null);
          }
        };
        img.onerror = () => resolve(null);
        img.src = rawUrl;
      };
      reader.onerror = () => resolve(null);
      reader.readAsDataURL(file);
    });

  const rotateDataUrl90 = (
    dataUrl: string
  ): Promise<{ dataUrl: string; base64: string; mime: string } | null> =>
    new Promise((resolve) => {
      const img = new Image();
      img.onload = () => {
        const w = img.naturalHeight || img.height || 1;
        const h = img.naturalWidth || img.width || 1;
        const canvas = document.createElement("canvas");
        canvas.width = w;
        canvas.height = h;
        const ctx = canvas.getContext("2d");
        if (!ctx) {
          resolve(null);
          return;
        }
        ctx.translate(w / 2, h / 2);
        ctx.rotate(Math.PI / 2);
        ctx.drawImage(img, -h / 2, -w / 2, h, w);
        const nextUrl = canvas.toDataURL("image/jpeg", 0.85);
        const base64 = nextUrl.split(",")[1] || "";
        resolve(base64 ? { dataUrl: nextUrl, base64, mime: "image/jpeg" } : null);
      };
      img.onerror = () => resolve(null);
      img.src = dataUrl;
    });

  const rotatePendingPhoto = async (photoId: string) => {
    const target = pendingPhotos.find((p) => p.id === photoId);
    if (!target) return;
    const rotated = await rotateDataUrl90(target.dataUrl);
    if (!rotated) return;
    setPendingPhotos((prev) =>
      prev.map((item) => (item.id === photoId ? { ...item, ...rotated } : item))
    );
    setLightboxState((prev) => {
      if (!prev?.pendingIds) return prev;
      const idx = prev.pendingIds.indexOf(photoId);
      if (idx === -1) return prev;
      const nextImages = [...prev.images];
      nextImages[idx] = rotated.dataUrl;
      return { ...prev, images: nextImages };
    });
  };

  const handlePhotoCaptured = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const fileList = Array.from(e.target.files || []).filter((f) => f.type.startsWith("image/"));
    e.target.value = "";
    if (fileList.length === 0) return;

    const remaining = Math.max(0, 10 - pendingPhotos.length);
    if (remaining === 0) return;
    const processed = await Promise.all(fileList.slice(0, remaining).map(compressImageFile));
    const valid = processed.filter(
      (item): item is { id: string; dataUrl: string; base64: string; mime: string } => Boolean(item)
    );
    if (valid.length > 0) {
      setPendingPhotos((prev) => [...prev, ...valid].slice(0, 10));
    }
  };

  const formatMsgTime = (ts?: number) => {
    if (!ts) return "";
    const diffMs = Date.now() - ts;
    if (diffMs < 60_000) return t.justNow;
    const d = new Date(ts);
    const now = new Date();
    const sameDay =
      d.getFullYear() === now.getFullYear() &&
      d.getMonth() === now.getMonth() &&
      d.getDate() === now.getDate();
    if (sameDay) {
      return d.toLocaleTimeString(lang === "en" ? "en-US" : "fr-FR", {
        hour: "2-digit",
        minute: "2-digit",
      });
    }
    const yest = new Date(now);
    yest.setDate(now.getDate() - 1);
    const isYesterday =
      d.getFullYear() === yest.getFullYear() &&
      d.getMonth() === yest.getMonth() &&
      d.getDate() === yest.getDate();
    if (isYesterday) return t.yesterday;
    return d.toLocaleDateString(lang === "en" ? "en-US" : "fr-FR", {
      day: "numeric",
      month: "short",
    });
  };

  const copyMessageText = async (msgId: string, text: string) => {
    try {
      await navigator.clipboard.writeText(text);
      setCopiedMsgId(msgId);
      setTimeout(() => {
        setCopiedMsgId((curr) => (curr === msgId ? null : curr));
      }, 1600);
    } catch {}
  };

  const toggleFeedback = (msgId: string, value: "up" | "down") => {
    setMessages((prev) => {
      const next = prev.map((m) =>
        m.id === msgId ? { ...m, feedback: m.feedback === value ? null : value } : m
      );
      if (activeThreadId) syncMessagesToThread(activeThreadId, next);
      return next;
    });
  };

  const handleShareConversation = async (title: string, msgs: ChatMessage[]) => {
    if (msgs.length === 0) return;
    if (!isOnline || (typeof navigator !== "undefined" && !navigator.onLine)) {
      setVoiceError(t.shareOfflineErr);
      setTimeout(() => {
        setVoiceError((curr) => (curr === t.shareOfflineErr ? null : curr));
      }, 3200);
      return;
    }
    const cacheKey = `${title}::${lang}::${msgs.map((m) => `${m.id}:${m.content.length}`).join("|")}`;
    const cached = shareCacheRef.current.get(cacheKey);
    if (cached) {
      setShareModal({ title, url: cached, copied: false, loading: false });
      return;
    }

    const reqId = ++shareReqIdRef.current;
    setSharingBusy(true);
    setShareModal({ title, url: "", copied: false, loading: true });
    try {
      const url = await createShareLink({
        title,
        lang,
        author_name: `${session.user.prenom} ${session.user.nom}`.trim(),
        messages: msgs,
      });
      shareCacheRef.current.set(cacheKey, url);
      if (shareReqIdRef.current !== reqId) return;
      setShareModal((prev) =>
        prev ? { title, url, copied: false, loading: false } : null
      );
    } catch {
      if (shareReqIdRef.current !== reqId) return;
      setShareModal((prev) =>
        prev ? { title, url: "", copied: false, loading: false, error: t.shareUnavailable } : null
      );
    } finally {
      if (shareReqIdRef.current === reqId) {
        setSharingBusy(false);
      }
    }
  };

  const sendQuestion = async (
    rawQ?: string,
    opts?: { baseMessages?: ChatMessage[]; overrideImages?: string[] }
  ) => {
    const useComposer = rawQ === undefined;
    const photos = useComposer ? pendingPhotos : [];
    const overrideUrls = opts?.overrideImages || [];
    const dataUrls = useComposer ? photos.map((p) => p.dataUrl) : overrideUrls;
    const apiImages = useComposer
      ? photos.map((p) => ({ base64: p.base64, mime: p.mime }))
      : overrideUrls
          .map((u) => {
            const parts = u.split(",");
            const b64 = parts[1] || "";
            const mMatch = /^data:([^;]+);/.exec(u);
            return b64 ? { base64: b64, mime: mMatch?.[1] || "image/jpeg" } : null;
          })
          .filter((x): x is { base64: string; mime: string } => Boolean(x));

    const rawText = (rawQ ?? input).trim();
    const q = rawText || (dataUrls.length > 0 ? t.photoDefaultPrompt : "");
    if (!q || loading) return;
    if (!isOnline || (typeof navigator !== "undefined" && !navigator.onLine)) {
      return;
    }
    stopDictationCleanly();
    if (useComposer) {
      setInput("");
      setPendingPhotos([]);
      setPhotoMenuOpen(false);
    }
    setEditingMsgId(null);
    setEditingMsgText("");
    setActiveView("chat");

    const threadId = activeThreadId || `conv-${Date.now()}`;
    if (!activeThreadId) {
      activeThreadIdRef.current = threadId;
      setActiveThreadId(threadId);
    }

    const nowTs = Date.now();
    const userMsg: ChatMessage = {
      id: `u-${nowTs}`,
      role: "user",
      content: q,
      createdAt: nowTs,
      ...(dataUrls.length > 0 ? { images: dataUrls, imageDataUrl: dataUrls[0] } : {}),
    };
    const assistantId = `a-${nowTs + 1}`;
    const placeholder: ChatMessage = {
      id: assistantId,
      role: "assistant",
      content: "",
      createdAt: nowTs + 1,
    };

    const baseList = opts?.baseMessages ?? messages;
    const historyForApi = baseList.slice(-8).map((m) => ({ role: m.role, content: m.content }));
    const initialList = [...baseList, userMsg, placeholder];
    setMessages(initialList);
    syncMessagesToThread(threadId, initialList, q);
    setThreadStatus((prev) => ({ ...prev, [threadId]: t.analyzing }));

    let accText = "";
    let sourcesBuf: SourceItem[] = [];

    const updateScopedAssistant = (updater: (m: ChatMessage) => ChatMessage) => {
      setThreads((prev) => {
        const nextThreads = prev.map((tItem) => {
          if (tItem.id !== threadId) return tItem;
          const nextMsgs = tItem.messages.map((m) =>
            m.id === assistantId
              ? updater({
                  id: m.id,
                  role: m.role,
                  content: m.content,
                  createdAt: m.createdAt,
                  feedback: m.feedback,
                  images: m.images,
                  imageDataUrl: m.imageDataUrl,
                  sources: m.sources,
                  refused: m.refused,
                })
              : m
          );
          return { ...tItem, messages: nextMsgs };
        });
        try {
          localStorage.setItem(threadsKey, JSON.stringify(nextThreads.slice(0, 30)));
        } catch {}
        return nextThreads;
      });
    };

    await streamChat(
      {
        question: q,
        provider_mode: "online",
        law_filter: lawFilter || null,
        lang,
        image_base64: apiImages[0]?.base64 || null,
        image_mime: apiImages[0]?.mime || null,
        images: apiImages,
        history: historyForApi,
      },
      {
        onStatus: () =>
          setThreadStatus((prev) => ({ ...prev, [threadId]: t.drafting })),
        onSources: (srcs) => {
          sourcesBuf = srcs;
          updateScopedAssistant((m) => ({ ...m, sources: srcs }));
        },
        onToken: (piece) => {
          accText += piece;
          updateScopedAssistant((m) => ({ ...m, content: accText }));
        },
        onDone: (payload) => {
          updateScopedAssistant((m) => ({
            ...m,
            content: payload.answer || accText,
            sources: sourcesBuf,
            refused: payload.refused,
            createdAt: Date.now(),
          }));
          setThreadStatus((prev) => {
            const next = { ...prev };
            delete next[threadId];
            return next;
          });
        },
        onError: () => {
          setThreads((prev) => {
            const nextThreads = prev
              .map((tItem) => {
                if (tItem.id !== threadId) return tItem;
                const cleaned = tItem.messages.filter(
                  (m) => m.id !== assistantId && (accText ? true : m.id !== userMsg.id)
                );
                return { ...tItem, messages: cleaned };
              })
              .filter((tItem) => tItem.messages.length > 0);
            try {
              localStorage.setItem(threadsKey, JSON.stringify(nextThreads.slice(0, 30)));
            } catch {}
            return nextThreads;
          });
          if (activeThreadIdRef.current === threadId && !accText && baseList.length === 0) {
            setMessages([]);
          }
          setIsOnline(false);
          setThreadStatus((prev) => {
            const next = { ...prev };
            delete next[threadId];
            return next;
          });
        },
      }
    );
  };

  const retryTurnAt = (idx: number, nextContent?: string) => {
    if (loading || !isOnline) return;
    let userIdx = idx;
    if (messages[idx]?.role === "assistant") {
      userIdx = idx - 1;
      while (userIdx >= 0 && messages[userIdx].role !== "user") userIdx -= 1;
    }
    if (userIdx < 0 || !messages[userIdx]) return;
    const targetUser = messages[userIdx];
    const imgs =
      targetUser.images && targetUser.images.length > 0
        ? targetUser.images
        : targetUser.imageDataUrl
          ? [targetUser.imageDataUrl]
          : [];
    const baseMessages = messages.slice(0, userIdx);
    const promptText = nextContent !== undefined ? nextContent : targetUser.content;
    sendQuestion(promptText, { baseMessages, overrideImages: imgs });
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

  const openSettingsModal = () => {
    setProfileNom(session.user.nom);
    setProfilePrenom(session.user.prenom);
    setProfileDob(session.user.date_naissance);
    setProfileLang(lang);
    setSettingsError(null);
    setShowSettings(true);
  };

  const handleSaveSettings = async (e: React.FormEvent) => {
    e.preventDefault();
    setSettingsError(null);
    setSettingsSaving(true);
    try {
      const updated = await updateProfile(session, {
        nom: profileNom,
        prenom: profilePrenom,
        date_naissance: profileDob,
        lang,
      });
      onSessionUpdate(updated);
      setShowSettings(false);
    } catch (err) {
      setSettingsError(
        err instanceof Error
          ? err.message
          : lang === "en"
            ? "Could not save profile changes."
            : "Impossible d'enregistrer les modifications."
      );
    } finally {
      setSettingsSaving(false);
    }
  };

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
      ? t.lawLibrary
      : threads.find((tItem) => tItem.id === activeThreadId)?.title || t.newChat;

  return (
    <div className={`h-dvh w-full max-w-full flex overflow-hidden transition-colors ${pageCls}`}>
      {sidebarOpen && (
        <div
          onClick={() => setSidebarOpen(false)}
          className="fixed inset-0 z-20 bg-black/50 md:hidden"
        />
      )}
      <aside
        className={`${sidebarOpen ? "translate-x-0" : "-translate-x-full"} ${
          sidebarCollapsed ? "md:w-0 md:overflow-hidden md:border-r-0" : "md:w-68"
        } md:translate-x-0 fixed md:static inset-y-0 left-0 z-30 w-[82vw] max-w-72 border-r flex flex-col transition-all duration-200 ${sideCls}`}
      >
        <div className="p-3.5 flex items-center justify-between">
          <div className="flex items-center gap-2.5">
            <BrandLogo className="w-8 h-8 rounded-lg shadow-xs" />
            <span className="font-semibold text-sm tracking-tight">CodeNum BJ</span>
          </div>
          <div className="flex items-center gap-1">
            <button
              onClick={() => setSidebarCollapsed(true)}
              title="Collapse"
              className="hidden md:inline-flex p-1.5 rounded-lg opacity-60 hover:opacity-100 hover:bg-current/10"
            >
              <PanelLeftClose className="w-4 h-4" />
            </button>
            <button onClick={() => setSidebarOpen(false)} className="md:hidden p-1.5 opacity-70">
              <X className="w-5 h-5" />
            </button>
          </div>
        </div>

        <div className="px-3 space-y-1">
          <button
            onClick={startNewChat}
            className={`w-full py-2 px-3 rounded-xl text-xs font-medium flex items-center gap-2.5 transition ${
              activeView === "chat" && messages.length === 0
                ? "bg-[#0B6E4F] text-white"
                : "hover:bg-current/5"
            }`}
          >
            <Plus className="w-4 h-4" /> {t.newChat}
          </button>

          <button
            onClick={() => {
              setActiveView("library");
              setSidebarOpen(false);
            }}
            className={`w-full py-2 px-3 rounded-xl text-xs font-medium flex items-center gap-2.5 transition ${
              activeView === "library" ? "bg-[#0B6E4F] text-white" : "hover:bg-current/5"
            }`}
          >
            <BookOpen className="w-4 h-4" /> {t.lawLibrary}
          </button>
        </div>

        <div className="mt-5 px-3 flex-1 overflow-y-auto">
          <div className="px-2 mb-2 text-[11px] font-medium uppercase tracking-wider opacity-50">
            {t.recents}
          </div>
          {threads.length === 0 ? (
            <p className="px-2 text-xs opacity-45">{t.noConversations}</p>
          ) : (
            <div className="space-y-0.5">
              {threads.map((tItem) => {
                const selected = activeView === "chat" && tItem.id === activeThreadId;
                const isEditing = editingThreadId === tItem.id;
                const menuOpen = threadMenuId === tItem.id;
                return (
                  <div
                    key={tItem.id}
                    onClick={() => !isEditing && openThread(tItem)}
                    role="button"
                    tabIndex={0}
                    className={`relative group flex items-center justify-between gap-1.5 px-2.5 py-2 rounded-xl text-xs cursor-pointer transition ${
                      menuOpen ? "z-40 bg-current/10" : selected ? "bg-current/10 font-medium" : "hover:bg-current/5"
                    }`}
                  >
                    <div className="flex items-center gap-2 min-w-0 flex-1">
                      {threadStatus[tItem.id] ? (
                        <Loader2 className="w-3.5 h-3.5 shrink-0 text-[#10B981] animate-spin" />
                      ) : tItem.pinned ? (
                        <Pin className="w-3.5 h-3.5 shrink-0 text-[#10B981]" />
                      ) : (
                        <MessageSquare className={`w-3.5 h-3.5 shrink-0 ${selected ? "opacity-70" : "opacity-50"}`} />
                      )}
                      {isEditing ? (
                        <input
                          type="text"
                          autoFocus
                          value={editingTitle}
                          onChange={(e) => setEditingTitle(e.target.value)}
                          onClick={(e) => e.stopPropagation()}
                          onBlur={() => commitRenameThread(tItem.id)}
                          onKeyDown={(e) => {
                            if (e.key === "Enter") {
                              e.preventDefault();
                              commitRenameThread(tItem.id);
                            } else if (e.key === "Escape") {
                              setEditingThreadId(null);
                              setEditingTitle("");
                            }
                          }}
                          placeholder={t.renamePlaceholder}
                          className={`w-full px-1.5 py-0.5 rounded border text-xs focus:outline-none focus:border-[#0B6E4F] ${inputBoxCls}`}
                        />
                      ) : (
                        <span className={`truncate ${selected ? "" : "opacity-80 group-hover:opacity-100"}`}>
                          {tItem.title}
                        </span>
                      )}
                    </div>
                    {!isEditing && (
                      <div data-thread-menu="true" className="relative shrink-0">
                        <button
                          type="button"
                          onClick={(e) => {
                            e.stopPropagation();
                            setThreadMenuId(menuOpen ? null : tItem.id);
                          }}
                          className={`p-1 rounded-lg hover:bg-current/10 transition ${
                            menuOpen ? "opacity-100 bg-current/10" : "opacity-75 md:opacity-0 md:group-hover:opacity-75 hover:!opacity-100"
                          }`}
                        >
                          <MoreHorizontal className="w-3.5 h-3.5" />
                        </button>

                        {menuOpen && (
                          <div
                            onClick={(e) => e.stopPropagation()}
                            className={`absolute right-0 top-full mt-1 w-44 rounded-2xl border shadow-xl p-1.5 z-50 ${
                              darkMode
                                ? "bg-[#232320] border-[#383833] text-[#ECECEC]"
                                : "bg-white border-[#E4E1D6] text-[#1F1E1B]"
                            }`}
                          >
                            <button
                              type="button"
                              onClick={(e) => togglePinThread(e, tItem.id)}
                              className="w-full flex items-center gap-2.5 px-2.5 py-1.5 rounded-xl text-xs hover:bg-current/10 transition"
                            >
                              <Pin className="w-3.5 h-3.5 opacity-75" />
                              <span>{tItem.pinned ? t.unpin : t.pin}</span>
                            </button>
                            <button
                              type="button"
                              onClick={(e) => {
                                setThreadMenuId(null);
                                startRenameThread(e, tItem);
                              }}
                              className="w-full flex items-center gap-2.5 px-2.5 py-1.5 rounded-xl text-xs hover:bg-current/10 transition"
                            >
                              <Pencil className="w-3.5 h-3.5 opacity-75" />
                              <span>{t.rename}</span>
                            </button>
                            <button
                              type="button"
                              onClick={() => {
                                setThreadMenuId(null);
                                handleShareConversation(tItem.title, tItem.messages);
                              }}
                              className="w-full flex items-center gap-2.5 px-2.5 py-1.5 rounded-xl text-xs hover:bg-current/10 transition"
                            >
                              <Share2 className="w-3.5 h-3.5 opacity-75" />
                              <span>{t.shareChat}</span>
                            </button>
                            <button
                              type="button"
                              onClick={() => {
                                setThreadMenuId(null);
                                exportThreadAsPdf(
                                  tItem,
                                  `${session.user.prenom} ${session.user.nom}`.trim(),
                                  lang
                                );
                              }}
                              className="w-full flex items-center gap-2.5 px-2.5 py-1.5 rounded-xl text-xs hover:bg-current/10 transition"
                            >
                              <Download className="w-3.5 h-3.5 opacity-75" />
                              <span>{t.exportChat}</span>
                            </button>
                            <div className="my-1 border-t border-current/10" />
                            <button
                              type="button"
                              onClick={(e) => {
                                setThreadMenuId(null);
                                deleteThread(e, tItem.id);
                              }}
                              className="w-full flex items-center gap-2.5 px-2.5 py-1.5 rounded-xl text-xs text-rose-400 hover:bg-rose-500/10 transition"
                            >
                              <Trash2 className="w-3.5 h-3.5" />
                              <span>{t.deleteChat}</span>
                            </button>
                          </div>
                        )}
                      </div>
                    )}
                  </div>
                );
              })}
            </div>
          )}
        </div>

        <div ref={profileMenuRef} className="relative p-3 border-t border-current/10 space-y-2">
          {profileMenuOpen && (
            <div
              className={`absolute bottom-full left-3 right-3 mb-2 rounded-2xl border shadow-xl p-1.5 z-40 ${
                darkMode
                  ? "bg-[#232320] border-[#383833] text-[#ECECEC]"
                  : "bg-white border-[#E4E1D6] text-[#1F1E1B]"
              }`}
            >
              <button
                type="button"
                onClick={() => {
                  setProfileMenuOpen(false);
                  setLangSubmenuOpen(false);
                  openSettingsModal();
                }}
                className="w-full flex items-center gap-2.5 px-3 py-2 rounded-xl text-xs hover:bg-current/10 transition"
              >
                <Settings className="w-4 h-4 opacity-75" />
                <span className="flex-1 text-left">{t.settings}</span>
              </button>

              <button
                type="button"
                onClick={() => setLangSubmenuOpen((v) => !v)}
                className="w-full flex items-center gap-2.5 px-3 py-2 rounded-xl text-xs hover:bg-current/10 transition"
              >
                <Globe className="w-4 h-4 opacity-75" />
                <span className="flex-1 text-left">{t.languageLabel}</span>
                <ChevronRight
                  className={`w-3.5 h-3.5 opacity-60 transition-transform ${
                    langSubmenuOpen ? "rotate-90" : ""
                  }`}
                />
              </button>

              {langSubmenuOpen && (
                <div className="mx-2 my-1 pl-3 border-l border-current/15 space-y-0.5">
                  <button
                    type="button"
                    onClick={() => {
                      handleLanguageSwitch("fr");
                      setLangSubmenuOpen(false);
                      setProfileMenuOpen(false);
                    }}
                    className={`w-full flex items-center justify-between px-2.5 py-1.5 rounded-lg text-xs transition ${
                      lang === "fr" ? "bg-[#0B6E4F]/15 text-[#10B981] font-medium" : "hover:bg-current/10"
                    }`}
                  >
                    <span>Français</span>
                    {lang === "fr" && <Check className="w-3.5 h-3.5" />}
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      handleLanguageSwitch("en");
                      setLangSubmenuOpen(false);
                      setProfileMenuOpen(false);
                    }}
                    className={`w-full flex items-center justify-between px-2.5 py-1.5 rounded-lg text-xs transition ${
                      lang === "en" ? "bg-[#0B6E4F]/15 text-[#10B981] font-medium" : "hover:bg-current/10"
                    }`}
                  >
                    <span>English</span>
                    {lang === "en" && <Check className="w-3.5 h-3.5" />}
                  </button>
                </div>
              )}

              <div className="my-1 border-t border-current/10" />

              <button
                type="button"
                onClick={() => {
                  setProfileMenuOpen(false);
                  stopSpeech();
                  saveSession(null);
                  onSessionUpdate(null);
                }}
                className="w-full flex items-center gap-2.5 px-3 py-2 rounded-xl text-xs text-rose-400 hover:bg-rose-500/10 transition"
              >
                <LogOut className="w-4 h-4" />
                <span className="flex-1 text-left">{t.logout}</span>
              </button>
            </div>
          )}

          <button
            type="button"
            onClick={() => {
              setProfileMenuOpen((v) => !v);
              setLangSubmenuOpen(false);
            }}
            className="w-full flex items-center gap-2.5 p-1.5 rounded-xl hover:bg-current/5 transition text-left"
          >
            <div className="w-8 h-8 rounded-full bg-[#0B6E4F]/20 border border-[#0B6E4F]/40 flex items-center justify-center text-[#10B981] shrink-0">
              <User className="w-4 h-4" />
            </div>
            <div className="min-w-0 flex-1">
              <div className="text-xs font-semibold truncate">
                {session.user.prenom} {session.user.nom}
              </div>
              <div className="text-[11px] opacity-55 truncate">{session.user.email}</div>
            </div>
            <ChevronsUpDown className="w-4 h-4 opacity-50 shrink-0" />
          </button>
        </div>
      </aside>

      <main className="flex-1 flex flex-col min-w-0">
        <header className="h-13 border-b border-current/10 px-4 flex items-center justify-between">
          <div className="flex items-center gap-2.5 min-w-0">
            <button onClick={() => setSidebarOpen(true)} className="md:hidden p-1.5">
              <Menu className="w-5 h-5" />
            </button>
            {sidebarCollapsed && (
              <button
                onClick={() => setSidebarCollapsed(false)}
                className="hidden md:inline-flex p-1.5 rounded-lg opacity-70 hover:opacity-100 hover:bg-current/10"
              >
                <PanelLeftOpen className="w-4 h-4" />
              </button>
            )}
            <span className="text-sm font-medium truncate">{activeThreadTitle}</span>
            {activeView === "chat" && activeThreadId && (() => {
              const currentThread = threads.find((tItem) => tItem.id === activeThreadId);
              if (!currentThread) return null;
              return (
                <button
                  type="button"
                  title={t.rename}
                  onClick={() => {
                    const nextName = window.prompt(t.renamePlaceholder, currentThread.title);
                    if (nextName && nextName.trim()) {
                      const next = threads.map((tItem) =>
                        tItem.id === currentThread.id ? { ...tItem, title: nextName.trim() } : tItem
                      );
                      persistThreads(next);
                    }
                  }}
                  className="p-1 rounded-lg opacity-55 hover:opacity-100 hover:bg-current/10 shrink-0"
                >
                  <Pencil className="w-3.5 h-3.5" />
                </button>
              );
            })()}
          </div>

          <div className="flex items-center gap-2 shrink-0">
            {activeView === "chat" && messages.length > 0 && isOnline && (
              <button
                type="button"
                onClick={() => handleShareConversation(activeThreadTitle, messages)}
                disabled={sharingBusy}
                title={t.shareChat}
                className="inline-flex items-center gap-1.5 text-xs px-2.5 py-1.5 rounded-xl border border-current/15 opacity-80 hover:opacity-100 disabled:opacity-40 transition"
              >
                <Share2 className="w-3.5 h-3.5" />
                <span className="hidden sm:inline">{t.shareChat}</span>
              </button>
            )}
            <button
              onClick={() => setDarkMode(!darkMode)}
              className="p-2 rounded-xl border border-current/15 opacity-75 hover:opacity-100 transition"
            >
              {darkMode ? <Sun className="w-4 h-4" /> : <Moon className="w-4 h-4" />}
            </button>
            <span
              className={`inline-flex items-center gap-1.5 text-xs px-2.5 py-1 rounded-full border select-none ${
                isOnline
                  ? "bg-emerald-500/10 text-emerald-400 border-emerald-500/30"
                  : "bg-amber-500/10 text-amber-400 border-amber-500/30"
              }`}
            >
              <span className={`w-2 h-2 rounded-full ${isOnline ? "bg-emerald-400" : "bg-amber-400"}`} />
              {isOnline ? t.online : t.offline}
            </span>
          </div>
        </header>

        {activeView === "library" ? (
          <LawLibraryView
            articlesByLaw={articlesByLaw}
            loading={lawsLoading}
            darkMode={darkMode}
            lang={lang}
            onAskAboutArticle={(law: LawMetaInfo, art: LawArticle) => {
              setLawFilter(law.id);
              const prompt =
                lang === "en"
                  ? `Simply explain Article ${art.article} of ${law.badge} (${law.title}).`
                  : `Explique-moi simplement l'article ${art.article} de la ${law.badge} (${law.title}).`;
              sendQuestion(prompt);
            }}
          />
        ) : (
          <>
            {messages.length === 0 ? (
              <div className="flex-1 flex flex-col items-center justify-center px-4 py-8 overflow-y-auto">
                <div className="w-full max-w-2xl space-y-6">
                  <div className="text-center space-y-3">
                    <BrandLogo className="w-14 h-14 mx-auto rounded-2xl shadow-md" />
                    <h2 className="text-2xl sm:text-3xl font-serif font-medium tracking-tight">
                      {t.welcomeTitle(session.user.prenom)}
                    </h2>
                    <p className="text-sm opacity-65 max-w-md mx-auto">{t.welcomeSubtitle}</p>
                  </div>

                  <form
                    onSubmit={(e) => {
                      e.preventDefault();
                      sendQuestion();
                    }}
                    className={`border rounded-3xl p-3 space-y-3 ${inputBoxCls}`}
                  >
                    {pendingPhotos.length > 0 && (
                      <div className="flex flex-wrap items-center gap-2 px-1">
                        {pendingPhotos.map((ph, idx) => (
                          <div key={ph.id} className="relative group">
                            {/* eslint-disable-next-line @next/next/no-img-element */}
                            <img
                              src={ph.dataUrl}
                              alt={`Photo ${idx + 1}`}
                              onClick={() =>
                                setLightboxState({
                                  images: pendingPhotos.map((p) => p.dataUrl),
                                  index: idx,
                                  angles: pendingPhotos.map(() => 0),
                                  pendingIds: pendingPhotos.map((p) => p.id),
                                })
                              }
                              className="w-15 h-15 object-cover rounded-xl border border-current/20 cursor-pointer hover:opacity-90 transition"
                            />
                            <button
                              type="button"
                              title={t.rotatePhoto}
                              onClick={(e) => {
                                e.stopPropagation();
                                rotatePendingPhoto(ph.id);
                              }}
                              className="absolute -bottom-1.5 -right-1.5 w-5 h-5 rounded-full bg-[#0B6E4F] text-white flex items-center justify-center shadow"
                            >
                              <RotateCw className="w-2.5 h-2.5" />
                            </button>
                            <button
                              type="button"
                              title={t.removePhoto}
                              onClick={() =>
                                setPendingPhotos((prev) => prev.filter((item) => item.id !== ph.id))
                              }
                              className="absolute -top-1.5 -right-1.5 w-5 h-5 rounded-full bg-black/85 text-white flex items-center justify-center shadow"
                            >
                              <X className="w-3 h-3" />
                            </button>
                          </div>
                        ))}
                        <span className="text-[11px] opacity-55 ml-1">
                          {t.maxPhotosHint(pendingPhotos.length)}
                        </span>
                      </div>
                    )}
                    <textarea
                      ref={welcomeTextareaRef}
                      rows={2}
                      autoCapitalize="sentences"
                      value={input}
                      onChange={(e) => {
                        const val = e.target.value;
                        setInput(val.length === 1 ? val.toUpperCase() : val);
                      }}
                      onKeyDown={(e) => {
                        if (e.key === "Enter" && !e.shiftKey) {
                          e.preventDefault();
                          sendQuestion();
                        }
                      }}
                      placeholder={t.inputPlaceholderWelcome}
                      className="w-full bg-transparent px-2 py-1 text-sm sm:text-base resize-none overflow-y-auto max-h-42 focus:outline-none leading-relaxed"
                    />
                    <div className="flex items-center justify-between gap-2 pt-1 min-w-0">
                      <div className="flex items-center gap-1.5 min-w-0 flex-1">
                        <div data-photo-menu="true" className="relative shrink-0">
                          <button
                            type="button"
                            onClick={() => setPhotoMenuOpen((v) => !v)}
                            disabled={loading || !isOnline || pendingPhotos.length >= 10}
                            title={`${t.takePhoto} / ${t.importPhoto}`}
                            className="w-9 h-9 rounded-xl border border-current/15 opacity-80 hover:opacity-100 disabled:opacity-35 flex items-center justify-center transition"
                          >
                            <Plus className="w-4 h-4" />
                          </button>
                          {photoMenuOpen && (
                            <div
                              className={`absolute left-0 bottom-full mb-2 w-52 rounded-2xl border shadow-xl p-1.5 z-50 ${
                                darkMode
                                  ? "bg-[#232320] border-[#383833] text-[#ECECEC]"
                                  : "bg-white border-[#E4E1D6] text-[#1F1E1B]"
                              }`}
                            >
                              <button
                                type="button"
                                onClick={() => {
                                  setPhotoMenuOpen(false);
                                  cameraInputRef.current?.click();
                                }}
                                className="w-full flex items-center gap-2.5 px-2.5 py-2 rounded-xl text-xs hover:bg-current/10 transition"
                              >
                                <Camera className="w-3.5 h-3.5 opacity-80" />
                                <span>{t.takePhoto}</span>
                              </button>
                              <button
                                type="button"
                                onClick={() => {
                                  setPhotoMenuOpen(false);
                                  galleryInputRef.current?.click();
                                }}
                                className="w-full flex items-center gap-2.5 px-2.5 py-2 rounded-xl text-xs hover:bg-current/10 transition"
                              >
                                <ImagePlus className="w-3.5 h-3.5 opacity-80" />
                                <span>{t.importPhoto}</span>
                              </button>
                            </div>
                          )}
                        </div>
                        <select
                          value={lawFilter}
                          onChange={(e) => setLawFilter(e.target.value)}
                          style={{ colorScheme: darkMode ? "dark" : "light" }}
                          className="min-w-0 flex-1 max-w-[68%] truncate text-xs bg-transparent border border-current/15 rounded-xl px-2.5 py-1.5 opacity-80 focus:outline-none"
                        >
                          <option value="" className={darkMode ? "bg-[#232320] text-[#ECECEC]" : "bg-white text-[#1F1E1B]"}>
                            {t.allLaws}
                          </option>
                          {LAW_CATALOG.map((l) => (
                            <option key={l.id} value={l.id} className={darkMode ? "bg-[#232320] text-[#ECECEC]" : "bg-white text-[#1F1E1B]"}>
                              {l.badge} · {l.title}
                            </option>
                          ))}
                        </select>
                      </div>

                      <div className="flex items-center gap-1.5 shrink-0">
                        <button
                          type="button"
                          onClick={toggleDictation}
                          disabled={loading || !isOnline}
                          title={isListening ? t.stopDictate : t.dictate}
                          className={`w-9 h-9 rounded-xl border flex items-center justify-center transition disabled:opacity-35 ${
                            isListening
                              ? "bg-rose-500 text-white border-rose-500 animate-pulse"
                              : "border-current/15 opacity-75 hover:opacity-100"
                          }`}
                        >
                          {isListening ? <MicOff className="w-4 h-4" /> : <Mic className="w-4 h-4" />}
                        </button>
                        <button
                          type="submit"
                          disabled={loading || !isOnline || (!input.trim() && pendingPhotos.length === 0)}
                          className="w-9 h-9 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 disabled:opacity-40 text-white flex items-center justify-center transition"
                        >
                          <Send className="w-4 h-4" />
                        </button>
                      </div>
                    </div>
                  </form>

                  {voiceError && (
                    <p className="text-xs text-center text-amber-400">{voiceError}</p>
                  )}

                  <div className="flex flex-wrap justify-center gap-2">
                    {t.suggestions.map((q) => (
                      <button
                        key={q}
                        onClick={() => sendQuestion(q)}
                        className={`max-w-full text-left sm:text-center px-3.5 py-2 rounded-2xl sm:rounded-full border text-xs hover:border-[#0B6E4F] transition ${cardCls}`}
                      >
                        {q}
                      </button>
                    ))}
                  </div>
                </div>
              </div>
            ) : (
              <>
                <div className="flex-1 overflow-y-auto overflow-x-hidden px-3 sm:px-4 py-5 sm:py-6">
                  <div className="max-w-3xl mx-auto space-y-6">
                    {messages.map((m, idx) => {
                      const msgImages =
                        m.images && m.images.length > 0
                          ? m.images
                          : m.imageDataUrl
                            ? [m.imageDataUrl]
                            : [];
                      const isEditingThis = editingMsgId === m.id;
                      return (
                        <div key={m.id} className={`flex ${m.role === "user" ? "justify-end" : "justify-start"}`}>
                          {m.role === "user" ? (
                            <div className="max-w-[85%] flex flex-col items-end gap-1.5 group">
                              <div className={`w-full rounded-2xl px-4 py-3 text-sm whitespace-pre-wrap break-words space-y-2 ${cardCls}`}>
                                {msgImages.length > 0 && (
                                  <div className="flex flex-wrap gap-2">
                                    {msgImages.map((imgUrl, imgIdx) => (
                                      // eslint-disable-next-line @next/next/no-img-element
                                      <img
                                        key={`${m.id}-img-${imgIdx}`}
                                        src={imgUrl}
                                        alt={`Photo ${imgIdx + 1}`}
                                        onClick={() =>
                                          setLightboxState({
                                            images: msgImages,
                                            index: imgIdx,
                                            angles: msgImages.map(() => 0),
                                          })
                                        }
                                        className="h-28 w-28 sm:h-32 sm:w-32 rounded-xl object-cover border border-current/15 cursor-pointer hover:opacity-90 transition"
                                      />
                                    ))}
                                  </div>
                                )}
                                {isEditingThis ? (
                                  <div className="space-y-2 min-w-[220px]">
                                    <textarea
                                      rows={2}
                                      autoFocus
                                      autoCapitalize="sentences"
                                      value={editingMsgText}
                                      onChange={(e) => {
                                        const v = e.target.value;
                                        setEditingMsgText(v.length === 1 ? v.toUpperCase() : v);
                                      }}
                                      className={`w-full border rounded-xl px-2.5 py-1.5 text-sm resize-y focus:outline-none focus:border-[#0B6E4F] ${inputBoxCls}`}
                                    />
                                    <div className="flex justify-end gap-2">
                                      <button
                                        type="button"
                                        onClick={() => {
                                          setEditingMsgId(null);
                                          setEditingMsgText("");
                                        }}
                                        className="px-2.5 py-1 rounded-lg border border-current/20 text-xs opacity-75 hover:opacity-100"
                                      >
                                        {t.cancel}
                                      </button>
                                      <button
                                        type="button"
                                        disabled={!editingMsgText.trim() || loading || !isOnline}
                                        onClick={() => retryTurnAt(idx, editingMsgText.trim())}
                                        className="px-3 py-1 rounded-lg bg-[#0B6E4F] text-white text-xs font-medium disabled:opacity-40"
                                      >
                                        {t.send}
                                      </button>
                                    </div>
                                  </div>
                                ) : (
                                  <div>{m.content}</div>
                                )}
                              </div>
                              {!isEditingThis && (
                                <div className="flex items-center gap-2.5 px-1 text-[11px] opacity-60">
                                  {m.createdAt && <span>{formatMsgTime(m.createdAt)}</span>}
                                  <button
                                    type="button"
                                    title={t.retryMessage}
                                    disabled={loading || !isOnline}
                                    onClick={() => retryTurnAt(idx)}
                                    className="p-1 rounded-md hover:bg-current/10 hover:opacity-100 disabled:opacity-30 transition"
                                  >
                                    <RotateCw className="w-3.5 h-3.5" />
                                  </button>
                                  <button
                                    type="button"
                                    title={t.editMessage}
                                    disabled={loading || !isOnline}
                                    onClick={() => {
                                      setEditingMsgId(m.id);
                                      setEditingMsgText(m.content);
                                    }}
                                    className="p-1 rounded-md hover:bg-current/10 hover:opacity-100 disabled:opacity-30 transition"
                                  >
                                    <Pencil className="w-3.5 h-3.5" />
                                  </button>
                                  <button
                                    type="button"
                                    title={copiedMsgId === m.id ? t.copiedMessage : t.copyMessage}
                                    onClick={() => copyMessageText(m.id, m.content)}
                                    className="p-1 rounded-md hover:bg-current/10 hover:opacity-100 transition"
                                  >
                                    {copiedMsgId === m.id ? (
                                      <Check className="w-3.5 h-3.5 text-[#10B981]" />
                                    ) : (
                                      <Copy className="w-3.5 h-3.5" />
                                    )}
                                  </button>
                                </div>
                              )}
                            </div>
                          ) : (
                            <div className="w-full min-w-0 flex gap-2.5 sm:gap-3.5 items-start">
                              <BrandLogo className="w-7 h-7 rounded-lg shrink-0 mt-0.5 shadow-xs" />
                              <div className="min-w-0 flex-1 space-y-2.5">
                                <div className={`prose prose-sm sm:prose-base max-w-none leading-relaxed break-words [&_pre]:overflow-x-auto [&_table]:block [&_table]:overflow-x-auto ${darkMode ? "prose-invert" : ""}`}>
                                  <ReactMarkdown remarkPlugins={[remarkGfm]}>
                                    {m.content || (loading ? "…" : "")}
                                  </ReactMarkdown>
                                </div>

                                {m.content && (
                                  <div className="flex flex-wrap items-center gap-1 pt-0.5">
                                    <button
                                      type="button"
                                      title={copiedMsgId === m.id ? t.copiedMessage : t.copyMessage}
                                      onClick={() => copyMessageText(m.id, m.content)}
                                      className="p-1.5 rounded-lg opacity-65 hover:opacity-100 hover:bg-current/10 transition"
                                    >
                                      {copiedMsgId === m.id ? (
                                        <Check className="w-3.5 h-3.5 text-[#10B981]" />
                                      ) : (
                                        <Copy className="w-3.5 h-3.5" />
                                      )}
                                    </button>
                                    <button
                                      type="button"
                                      title={speakingMessageId === m.id ? t.stopListen : t.listen}
                                      onClick={() => toggleSpeakMessage(m)}
                                      className={`p-1.5 rounded-lg transition ${
                                        speakingMessageId === m.id
                                          ? "bg-[#0B6E4F]/20 text-[#10B981] opacity-100"
                                          : "opacity-65 hover:opacity-100 hover:bg-current/10"
                                      }`}
                                    >
                                      {speakingMessageId === m.id ? (
                                        <Square className="w-3.5 h-3.5 fill-current" />
                                      ) : (
                                        <Volume2 className="w-3.5 h-3.5" />
                                      )}
                                    </button>
                                    <button
                                      type="button"
                                      title={t.likeResponse}
                                      onClick={() => toggleFeedback(m.id, "up")}
                                      className={`p-1.5 rounded-lg transition ${
                                        m.feedback === "up"
                                          ? "text-[#10B981] bg-[#0B6E4F]/15 opacity-100"
                                          : "opacity-65 hover:opacity-100 hover:bg-current/10"
                                      }`}
                                    >
                                      <ThumbsUp className="w-3.5 h-3.5" />
                                    </button>
                                    <button
                                      type="button"
                                      title={t.dislikeResponse}
                                      onClick={() => toggleFeedback(m.id, "down")}
                                      className={`p-1.5 rounded-lg transition ${
                                        m.feedback === "down"
                                          ? "text-rose-400 bg-rose-500/15 opacity-100"
                                          : "opacity-65 hover:opacity-100 hover:bg-current/10"
                                      }`}
                                    >
                                      <ThumbsDown className="w-3.5 h-3.5" />
                                    </button>
                                    <button
                                      type="button"
                                      title={t.retryMessage}
                                      disabled={loading || !isOnline}
                                      onClick={() => retryTurnAt(idx)}
                                      className="p-1.5 rounded-lg opacity-65 hover:opacity-100 hover:bg-current/10 disabled:opacity-30 transition"
                                    >
                                      <RotateCw className="w-3.5 h-3.5" />
                                    </button>

                                    {m.sources && m.sources.length > 0 && (
                                      <button
                                        type="button"
                                        onClick={() =>
                                          setExpandedSources((prev) => ({ ...prev, [m.id]: !prev[m.id] }))
                                        }
                                        className="ml-2 inline-flex items-center gap-1.5 text-xs font-medium text-[#10B981] hover:underline"
                                      >
                                        <BookOpen className="w-3.5 h-3.5" />
                                        {t.sourcesTitle} ({m.sources.length})
                                        {expandedSources[m.id] ? (
                                          <ChevronUp className="w-3.5 h-3.5" />
                                        ) : (
                                          <ChevronDown className="w-3.5 h-3.5" />
                                        )}
                                      </button>
                                    )}
                                  </div>
                                )}

                                {m.sources && m.sources.length > 0 && expandedSources[m.id] && (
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
                                                {t.crossRefBadge}
                                              </span>
                                            )}
                                          </span>
                                          <button
                                            onClick={() => openArticle(src)}
                                            className="text-[11px] opacity-70 hover:opacity-100 underline"
                                          >
                                            {t.readFullArticle}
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
                            </div>
                          )}
                        </div>
                      );
                    })}
                    {statusMsg && <div className="text-xs text-[#10B981] animate-pulse pl-10">{statusMsg}</div>}
                    <div ref={endRef} />
                  </div>
                </div>

                <footer className="px-3 sm:px-4 pb-3 sm:pb-4 pt-2">
                  <div className="max-w-3xl mx-auto space-y-2">
                    {voiceError && (
                      <p className="text-xs text-center text-amber-400">{voiceError}</p>
                    )}
                    {pendingPhotos.length > 0 && (
                      <div className="flex flex-wrap items-center gap-2 px-1">
                        {pendingPhotos.map((ph, idx) => (
                          <div key={ph.id} className="relative">
                            {/* eslint-disable-next-line @next/next/no-img-element */}
                            <img
                              src={ph.dataUrl}
                              alt={`Photo ${idx + 1}`}
                              onClick={() =>
                                setLightboxState({
                                  images: pendingPhotos.map((p) => p.dataUrl),
                                  index: idx,
                                  angles: pendingPhotos.map(() => 0),
                                  pendingIds: pendingPhotos.map((p) => p.id),
                                })
                              }
                              className="w-14 h-14 object-cover rounded-xl border border-current/20 cursor-pointer hover:opacity-90 transition"
                            />
                            <button
                              type="button"
                              title={t.rotatePhoto}
                              onClick={(e) => {
                                e.stopPropagation();
                                rotatePendingPhoto(ph.id);
                              }}
                              className="absolute -bottom-1.5 -right-1.5 w-5 h-5 rounded-full bg-[#0B6E4F] text-white flex items-center justify-center shadow"
                            >
                              <RotateCw className="w-2.5 h-2.5" />
                            </button>
                            <button
                              type="button"
                              title={t.removePhoto}
                              onClick={() =>
                                setPendingPhotos((prev) => prev.filter((item) => item.id !== ph.id))
                              }
                              className="absolute -top-1.5 -right-1.5 w-5 h-5 rounded-full bg-black/85 text-white flex items-center justify-center shadow"
                            >
                              <X className="w-3 h-3" />
                            </button>
                          </div>
                        ))}
                        <span className="text-[11px] opacity-55 ml-1">
                          {t.maxPhotosHint(pendingPhotos.length)}
                        </span>
                      </div>
                    )}
                    <form
                      onSubmit={(e) => {
                        e.preventDefault();
                        sendQuestion();
                      }}
                      className={`border rounded-2xl p-2 sm:p-2.5 flex flex-col gap-2 min-w-0 ${inputBoxCls}`}
                    >
                      <textarea
                        ref={chatTextareaRef}
                        rows={1}
                        autoCapitalize="sentences"
                        value={input}
                        onChange={(e) => {
                          const val = e.target.value;
                          setInput(val.length === 1 ? val.toUpperCase() : val);
                        }}
                        onKeyDown={(e) => {
                          if (e.key === "Enter" && !e.shiftKey) {
                            e.preventDefault();
                            sendQuestion();
                          }
                        }}
                        placeholder={t.inputPlaceholderChat}
                        disabled={loading}
                        className="w-full bg-transparent px-2 py-1 text-sm resize-none overflow-y-auto max-h-42 focus:outline-none leading-relaxed"
                      />
                      <div className="flex items-center justify-between gap-2 min-w-0">
                        <div className="flex items-center gap-1.5 min-w-0 flex-1">
                          <div data-photo-menu="true" className="relative shrink-0">
                            <button
                              type="button"
                              onClick={() => setPhotoMenuOpen((v) => !v)}
                              disabled={loading || !isOnline || pendingPhotos.length >= 10}
                              title={`${t.takePhoto} / ${t.importPhoto}`}
                              className="p-2 rounded-xl border border-current/15 opacity-80 hover:opacity-100 disabled:opacity-35 transition"
                            >
                              <Plus className="w-4 h-4" />
                            </button>
                            {photoMenuOpen && (
                              <div
                                className={`absolute left-0 bottom-full mb-2 w-52 rounded-2xl border shadow-xl p-1.5 z-50 ${
                                  darkMode
                                    ? "bg-[#232320] border-[#383833] text-[#ECECEC]"
                                    : "bg-white border-[#E4E1D6] text-[#1F1E1B]"
                                }`}
                              >
                                <button
                                  type="button"
                                  onClick={() => {
                                    setPhotoMenuOpen(false);
                                    cameraInputRef.current?.click();
                                  }}
                                  className="w-full flex items-center gap-2.5 px-2.5 py-2 rounded-xl text-xs hover:bg-current/10 transition"
                                >
                                  <Camera className="w-3.5 h-3.5 opacity-80" />
                                  <span>{t.takePhoto}</span>
                                </button>
                                <button
                                  type="button"
                                  onClick={() => {
                                    setPhotoMenuOpen(false);
                                    galleryInputRef.current?.click();
                                  }}
                                  className="w-full flex items-center gap-2.5 px-2.5 py-2 rounded-xl text-xs hover:bg-current/10 transition"
                                >
                                  <ImagePlus className="w-3.5 h-3.5 opacity-80" />
                                  <span>{t.importPhoto}</span>
                                </button>
                              </div>
                            )}
                          </div>
                          <select
                            value={lawFilter}
                            onChange={(e) => setLawFilter(e.target.value)}
                            style={{ colorScheme: darkMode ? "dark" : "light" }}
                            className="min-w-0 flex-1 max-w-[68%] truncate text-xs bg-transparent border border-current/15 rounded-xl px-2 py-1.5 opacity-75 focus:outline-none"
                          >
                            <option value="" className={darkMode ? "bg-[#232320] text-[#ECECEC]" : "bg-white text-[#1F1E1B]"}>
                              {t.allLawsShort}
                            </option>
                            {LAW_CATALOG.map((l) => (
                              <option key={l.id} value={l.id} className={darkMode ? "bg-[#232320] text-[#ECECEC]" : "bg-white text-[#1F1E1B]"}>
                                {l.badge}
                              </option>
                            ))}
                          </select>
                        </div>
                        <div className="flex items-center gap-1.5 shrink-0">
                          <button
                            type="button"
                            onClick={toggleDictation}
                            disabled={loading || !isOnline}
                            title={isListening ? t.stopDictate : t.dictate}
                            className={`p-2 rounded-xl border transition disabled:opacity-35 ${
                              isListening
                                ? "bg-rose-500 text-white border-rose-500 animate-pulse"
                                : "border-current/15 opacity-75 hover:opacity-100"
                            }`}
                          >
                            {isListening ? <MicOff className="w-4 h-4" /> : <Mic className="w-4 h-4" />}
                          </button>
                          <button
                            type="submit"
                            disabled={loading || !isOnline || (!input.trim() && pendingPhotos.length === 0)}
                            className="p-2 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 disabled:opacity-40 text-white transition"
                          >
                            <Send className="w-4 h-4" />
                          </button>
                        </div>
                      </div>
                    </form>
                    <p className="text-[11px] text-center opacity-50">{t.disclaimerFooter}</p>
                  </div>
                </footer>
              </>
            )}
          </>
        )}
      </main>

      <input
        ref={cameraInputRef}
        type="file"
        accept="image/*"
        capture="environment"
        onChange={handlePhotoCaptured}
        className="hidden"
      />
      <input
        ref={galleryInputRef}
        type="file"
        accept="image/*"
        multiple
        onChange={handlePhotoCaptured}
        className="hidden"
      />

      {lightboxState && lightboxState.images[lightboxState.index] && (
        <div
          onClick={() => setLightboxState(null)}
          className="fixed inset-0 z-50 bg-black/88 flex items-center justify-center p-4"
        >
          <div className="absolute top-4 right-4 flex items-center gap-2 z-10">
            <button
              type="button"
              title={t.rotatePhoto}
              onClick={(e) => {
                e.stopPropagation();
                const pid = lightboxState.pendingIds?.[lightboxState.index];
                if (pid) {
                  rotatePendingPhoto(pid);
                } else {
                  setLightboxState((prev) => {
                    if (!prev) return null;
                    const nextAngles = [...prev.angles];
                    nextAngles[prev.index] = ((nextAngles[prev.index] || 0) + 90) % 360;
                    return { ...prev, angles: nextAngles };
                  });
                }
              }}
              className="w-10 h-10 rounded-full bg-white/15 hover:bg-white/25 text-white flex items-center justify-center"
            >
              <RotateCw className="w-5 h-5" />
            </button>
            <button
              type="button"
              onClick={() => setLightboxState(null)}
              className="w-10 h-10 rounded-full bg-white/15 hover:bg-white/25 text-white flex items-center justify-center"
            >
              <X className="w-5 h-5" />
            </button>
          </div>
          {lightboxState.images.length > 1 && (
            <>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  setLightboxState((prev) =>
                    prev
                      ? {
                          ...prev,
                          index: (prev.index - 1 + prev.images.length) % prev.images.length,
                        }
                      : null
                  );
                }}
                className="absolute left-3 sm:left-6 w-10 h-10 rounded-full bg-white/15 hover:bg-white/25 text-white flex items-center justify-center z-10"
              >
                <ChevronLeft className="w-5 h-5" />
              </button>
              <button
                type="button"
                onClick={(e) => {
                  e.stopPropagation();
                  setLightboxState((prev) =>
                    prev ? { ...prev, index: (prev.index + 1) % prev.images.length } : null
                  );
                }}
                className="absolute right-3 sm:right-6 w-10 h-10 rounded-full bg-white/15 hover:bg-white/25 text-white flex items-center justify-center z-10"
              >
                <ChevronRight className="w-5 h-5" />
              </button>
            </>
          )}
          {/* eslint-disable-next-line @next/next/no-img-element */}
          <img
            src={lightboxState.images[lightboxState.index]}
            alt="Photo"
            onClick={(e) => e.stopPropagation()}
            style={{
              transform: `rotate(${lightboxState.angles[lightboxState.index] || 0}deg)`,
            }}
            className="max-h-[82vh] max-w-[88vw] rounded-2xl object-contain shadow-2xl transition-transform duration-200"
          />
          {lightboxState.images.length > 1 && (
            <span className="absolute bottom-5 text-xs text-white/80 bg-black/50 px-3 py-1 rounded-full">
              {lightboxState.index + 1} / {lightboxState.images.length}
            </span>
          )}
        </div>
      )}

      {shareModal && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <div className={`border rounded-2xl max-w-md w-full p-5 space-y-4 ${cardCls}`}>
            <div className="flex items-center justify-between gap-2">
              <div className="flex items-center gap-2 min-w-0">
                <Share2 className="w-4 h-4 text-[#10B981] shrink-0" />
                <h3 className="font-bold text-sm truncate">{t.shareModalTitle}</h3>
              </div>
              <button
                type="button"
                onClick={() => {
                  shareReqIdRef.current += 1;
                  setSharingBusy(false);
                  setShareModal(null);
                }}
                className="opacity-65 hover:opacity-100"
              >
                <X className="w-5 h-5" />
              </button>
            </div>
            {shareModal.loading ? (
              <div className="flex items-center gap-2.5 py-3 text-xs opacity-80">
                <Loader2 className="w-4 h-4 animate-spin text-[#10B981]" />
                <span>{t.shareGenerating}</span>
              </div>
            ) : shareModal.error ? (
              <div className="rounded-xl border border-amber-500/40 bg-amber-500/10 px-3 py-2.5 text-xs leading-relaxed">
                {shareModal.error}
              </div>
            ) : (
              <>
                <p className="text-xs opacity-75 leading-relaxed">{t.shareModalDesc}</p>
                <div className={`flex items-center gap-2 border rounded-xl p-1.5 ${inputBoxCls}`}>
                  <input
                    type="text"
                    readOnly
                    value={shareModal.url}
                    onFocus={(e) => e.currentTarget.select()}
                    className="min-w-0 flex-1 bg-transparent px-2 py-1 text-xs focus:outline-none"
                  />
                  <button
                    type="button"
                    onClick={async () => {
                      try {
                        await navigator.clipboard.writeText(shareModal.url);
                        setShareModal((prev) => (prev ? { ...prev, copied: true } : null));
                      } catch {}
                    }}
                    className="shrink-0 px-3 py-1.5 rounded-lg bg-[#0B6E4F] hover:bg-emerald-700 text-white text-xs font-semibold flex items-center gap-1.5 transition"
                  >
                    {shareModal.copied ? <Check className="w-3.5 h-3.5" /> : <Copy className="w-3.5 h-3.5" />}
                    <span>{shareModal.copied ? t.linkCopied : t.copyLink}</span>
                  </button>
                </div>
              </>
            )}
          </div>
        </div>
      )}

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

      {showSettings && (
        <div className="fixed inset-0 z-50 bg-black/70 flex items-center justify-center p-4">
          <form
            onSubmit={handleSaveSettings}
            className={`border rounded-2xl max-w-md w-full p-6 space-y-4 ${cardCls}`}
          >
            <div className="flex items-center justify-between">
              <h3 className="font-bold">{t.myProfile}</h3>
              <button type="button" onClick={() => setShowSettings(false)} className="opacity-65">
                <X className="w-5 h-5" />
              </button>
            </div>
            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs opacity-70 mb-1">{t.lastName}</label>
                <input
                  value={profileNom}
                  onChange={(e) => setProfileNom(e.target.value)}
                  required
                  className={`w-full border rounded-xl px-3 py-2 text-sm ${inputBoxCls}`}
                />
              </div>
              <div>
                <label className="block text-xs opacity-70 mb-1">{t.firstName}</label>
                <input
                  value={profilePrenom}
                  onChange={(e) => setProfilePrenom(e.target.value)}
                  required
                  className={`w-full border rounded-xl px-3 py-2 text-sm ${inputBoxCls}`}
                />
              </div>
            </div>
            <div>
              <label className="block text-xs opacity-70 mb-1">{t.birthDate}</label>
              <BirthDatePicker
                value={profileDob}
                onChange={setProfileDob}
                lang={lang}
                darkMode={darkMode}
                className={inputBoxCls}
              />
            </div>
            {settingsError && (
              <p className="text-xs text-rose-400 bg-rose-500/10 border border-rose-500/30 rounded-lg p-2.5">
                {settingsError}
              </p>
            )}
            <button
              type="submit"
              disabled={settingsSaving}
              className="w-full py-2.5 rounded-xl bg-[#0B6E4F] hover:bg-emerald-700 disabled:opacity-50 text-white font-semibold"
            >
              {settingsSaving ? t.saving : t.save}
            </button>
          </form>
        </div>
      )}
    </div>
  );
}
