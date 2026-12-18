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
    history: Array<{ role: "user" | "assistant"; content: string }>;
  },
  handlers: StreamHandlers
) {
  const lang: AppLang = params.lang === "en" ? "en" : "fr";

  try {
    const resp = await fetch(`${getApiUrl()}/api/chat/stream`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        question: params.question,
        provider_mode: "online",
        law_filter: params.law_filter || null,
        lang,
        history: params.history,
      }),
    });

    if (!resp.ok || !resp.body) {
      throw new Error(`HTTP ${resp.status}`);
    }

    const reader = resp.body.getReader();
    const decoder = new TextDecoder("utf-8");
    let buffer = "";

    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      buffer += decoder.decode(value, { stream: true });
      const lines = buffer.split("\n\n");
      buffer = lines.pop() || "";

      for (const block of lines) {
        const dataLine = block.split("\n").find((l) => l.startsWith("data: "));
        if (!dataLine) continue;
        const ev = JSON.parse(dataLine.slice(6));
        if (ev.type === "status") handlers.onStatus?.(ev.message);
        else if (ev.type === "sources") handlers.onSources?.(ev.sources || [], ev.retrieval_strategy || "");
        else if (ev.type === "token") handlers.onToken?.(ev.text || "");
        else if (ev.type === "done") handlers.onDone?.(ev);
        else if (ev.type === "error") handlers.onError?.(ev.message || "Erreur serveur");
      }
    }
  } catch (err) {
    const msg =
      err instanceof Error && err.message
        ? err.message
        : lang === "en"
          ? "Online AI server unreachable. Check your internet connection."
          : "Serveur IA en ligne inaccessible. Vérifiez votre connexion Internet.";
    handlers.onError?.(msg);
  }
}

export async function fetchFullArticle(loi: string, article: string) {
  const resp = await fetch(`${getApiUrl()}/api/articles/${encodeURIComponent(loi)}/${encodeURIComponent(article)}`);
  if (!resp.ok) throw new Error("Article introuvable.");
  return (await resp.json()) as { loi: string; article: string; ctx: string; text: string };
}
