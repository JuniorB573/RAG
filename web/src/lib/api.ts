import { saveSession, StoredSession } from "./offlineAuth";
import { AppLang, HealthResponse, ProviderMode, SourceItem, UserProfile } from "./types";

export function getApiUrl(): string {
  return (
    process.env.NEXT_PUBLIC_API_URL || "https://codenum-bj-api-production.up.railway.app"
  ).replace(/\/+$/, "");
}

export async function fetchHealth(): Promise<HealthResponse | null> {
  try {
    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), 8000);
    const resp = await fetch(`${getApiUrl()}/api/health`, { signal: ctrl.signal });
    clearTimeout(t);
    if (!resp.ok) return null;
    return (await resp.json()) as HealthResponse;
  } catch {
    return null;
  }
}

export async function registerUser(params: {
  email: string;
  password: string;
  nom: string;
  prenom: string;
  date_naissance: string;
  lang: AppLang;
}): Promise<StoredSession> {
  const resp = await fetch(`${getApiUrl()}/api/auth/register`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(params),
  });
  const data = await resp.json();
  if (!resp.ok) {
    throw new Error(
      data.detail || (params.lang === "en" ? "Registration failed." : "Erreur d'inscription.")
    );
  }
  const session: StoredSession = { token: data.token, user: data.user };
  saveSession(session);
  return session;
}

export async function loginUser(email: string, password: string): Promise<StoredSession> {
  const resp = await fetch(`${getApiUrl()}/api/auth/login`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ email, password }),
  });
  const data = await resp.json();
  if (!resp.ok) throw new Error(data.detail || "Identifiants invalides.");
  const session: StoredSession = { token: data.token, user: data.user };
  saveSession(session);
  return session;
}

export async function loginWithGoogleToken(params: {
  id_token: string;
  nom?: string;
  prenom?: string;
  date_naissance?: string;
  lang?: AppLang;
}): Promise<{ session: StoredSession; needs_profile: boolean }> {
  const resp = await fetch(`${getApiUrl()}/api/auth/google`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(params),
  });
  const data = await resp.json();
  if (!resp.ok) throw new Error(data.detail || "Échec de connexion Google.");
  const session: StoredSession = { token: data.token, user: data.user };
  saveSession(session);
  return { session, needs_profile: Boolean(data.needs_profile) };
}

export async function updateProfile(
  session: StoredSession,
  params: { nom: string; prenom: string; date_naissance: string; lang?: AppLang }
): Promise<StoredSession> {
  const resp = await fetch(`${getApiUrl()}/api/auth/profile`, {
    method: "PUT",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${session.token}`,
    },
    body: JSON.stringify(params),
  });
  const data = await resp.json();
  if (!resp.ok) throw new Error(data.detail || "Mise à jour impossible.");
  const next: StoredSession = { token: session.token, user: data.user as UserProfile };
  saveSession(next);
  return next;
}

export interface StreamHandlers {
  onStatus?: (msg: string) => void;
  onSources?: (sources: SourceItem[], strategy: string) => void;
  onToken?: (piece: string) => void;
  onDone?: (payload: {
    answer: string;
    refused: boolean;
    provider?: string | null;
    model?: string | null;
    latency_s?: number;
    citation_check?: unknown;
  }) => void;
  onError?: (msg: string) => void;
}

export async function streamChat(
  params: {
    question: string;
    provider_mode?: ProviderMode;
    law_filter?: string | null;
    lang?: AppLang;
    image_base64?: string | null;
    image_mime?: string | null;
    images?: Array<{ base64: string; mime: string }>;
    history: Array<{ role: "user" | "assistant"; content: string }>;
  },
  handlers: StreamHandlers
) {
  const lang: AppLang = params.lang === "en" ? "en" : "fr";

  if (typeof navigator !== "undefined" && !navigator.onLine) {
    handlers.onError?.("");
    return;
  }

  try {
    const ctrl = new AbortController();
    let idleTimer: ReturnType<typeof setTimeout> | null = setTimeout(() => ctrl.abort(), 45000);
    const resetTimer = () => {
      if (idleTimer) clearTimeout(idleTimer);
      idleTimer = setTimeout(() => ctrl.abort(), 45000);
    };

    const resp = await fetch(`${getApiUrl()}/api/chat/stream`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      signal: ctrl.signal,
      body: JSON.stringify({
        question: params.question,
        provider_mode: "online",
        law_filter: params.law_filter || null,
        lang,
        image_base64: params.image_base64 || null,
        image_mime: params.image_mime || null,
        images: params.images || [],
        history: params.history,
      }),
    });

    if (!resp.ok || !resp.body) {
      if (idleTimer) clearTimeout(idleTimer);
      handlers.onError?.("");
      return;
    }

    const reader = resp.body.getReader();
    const decoder = new TextDecoder("utf-8");
    let buffer = "";
    let finished = false;

    const handleBlock = (block: string) => {
      const dataLine = block.split("\n").find((l) => l.startsWith("data: "));
      if (!dataLine) return;
      const ev = JSON.parse(dataLine.slice(6));
      if (ev.type === "status") handlers.onStatus?.(ev.message);
      else if (ev.type === "sources") handlers.onSources?.(ev.sources || [], ev.retrieval_strategy || "");
      else if (ev.type === "token") handlers.onToken?.(ev.text || "");
      else if (ev.type === "done") {
        finished = true;
        handlers.onDone?.(ev);
      } else if (ev.type === "error") {
        finished = true;
        handlers.onError?.("");
      }
    };

    while (true) {
      const { value, done } = await reader.read();
      resetTimer();
      if (done) break;
      buffer += decoder.decode(value, { stream: true }).replace(/\r\n/g, "\n");
      const lines = buffer.split("\n\n");
      buffer = lines.pop() || "";

      for (const block of lines) {
        handleBlock(block);
      }
    }
    if (idleTimer) clearTimeout(idleTimer);
    if (buffer.trim()) {
      handleBlock(buffer);
    }
    if (!finished) {
      handlers.onError?.("");
    }
  } catch {
    handlers.onError?.("");
  }
}

export async function fetchFullArticle(loi: string, article: string) {
  const resp = await fetch(`${getApiUrl()}/api/articles/${encodeURIComponent(loi)}/${encodeURIComponent(article)}`);
  if (!resp.ok) throw new Error("Article introuvable.");
  return (await resp.json()) as { loi: string; article: string; ctx: string; text: string };
}

export interface SharedConversationData {
  share_id: string;
  title: string;
  lang: AppLang;
  author_name: string;
  created_at: string;
  messages: Array<{
    id: string;
    role: "user" | "assistant";
    content: string;
    imageDataUrl?: string;
    images?: string[];
    sources?: SourceItem[];
    refused?: boolean;
  }>;
}

export async function createRemoteShare(payload: {
  title: string;
  lang: AppLang;
  author_name: string;
  messages: SharedConversationData["messages"];
}): Promise<SharedConversationData> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), 5000);
  try {
    const resp = await fetch(`${getApiUrl()}/api/share`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      signal: ctrl.signal,
      body: JSON.stringify(payload),
    });
    if (!resp.ok) throw new Error("Share failed");
    return (await resp.json()) as SharedConversationData;
  } finally {
    clearTimeout(timer);
  }
}

export async function fetchSharedConversation(shareId: string): Promise<SharedConversationData> {
  const resp = await fetch(`${getApiUrl()}/api/share/${encodeURIComponent(shareId)}`);
  if (!resp.ok) throw new Error("Discussion introuvable.");
  return (await resp.json()) as SharedConversationData;
}
