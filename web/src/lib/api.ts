import {
  cacheCredentialsLocally,
  loginOfflineUser,
  registerOfflineUser,
  saveSession,
  StoredSession,
} from "./offlineAuth";
import { runClientOfflineSearch } from "./offlineSearch";
import { HealthResponse, ProviderMode, SourceItem, UserProfile } from "./types";

const API_URL_KEY = "lexbenin_api_url";

export function getApiUrl(): string {
  if (typeof window !== "undefined") {
    const custom = localStorage.getItem(API_URL_KEY);
    if (custom) return custom.replace(/\/+$/, "");
  }
  return (process.env.NEXT_PUBLIC_API_URL || "http://localhost:8000").replace(/\/+$/, "");
}

export function setCustomApiUrl(url: string) {
  if (typeof window === "undefined") return;
  if (!url.trim()) {
    localStorage.removeItem(API_URL_KEY);
  } else {
    localStorage.setItem(API_URL_KEY, url.trim().replace(/\/+$/, ""));
  }
}

export async function fetchHealth(): Promise<HealthResponse | null> {
  try {
    const ctrl = new AbortController();
    const t = setTimeout(() => ctrl.abort(), 2200);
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
}): Promise<StoredSession> {
  try {
    const resp = await fetch(`${getApiUrl()}/api/auth/register`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(params),
    });
    const data = await resp.json();
    if (!resp.ok) throw new Error(data.detail || "Erreur d'inscription.");
    const session: StoredSession = { token: data.token, user: data.user };
    saveSession(session);
    await cacheCredentialsLocally({
      id: data.user.id,
      email: params.email,
      password: params.password,
      nom: params.nom,
      prenom: params.prenom,
      date_naissance: params.date_naissance,
      pending_sync: false,
    });
    return session;
  } catch (err) {
    if (err instanceof TypeError || (err instanceof Error && err.message.includes("Failed to fetch"))) {
      return registerOfflineUser(params);
    }
    throw err;
  }
}

export async function loginUser(email: string, password: string): Promise<StoredSession> {
  try {
    const resp = await fetch(`${getApiUrl()}/api/auth/login`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ email, password }),
    });
    const data = await resp.json();
    if (!resp.ok) throw new Error(data.detail || "Identifiants invalides.");
    const session: StoredSession = { token: data.token, user: data.user };
    saveSession(session);
    await cacheCredentialsLocally({
      id: data.user.id,
      email,
      password,
      nom: data.user.nom,
      prenom: data.user.prenom,
      date_naissance: data.user.date_naissance,
      pending_sync: false,
    });
    return session;
  } catch (err) {
    if (err instanceof TypeError || (err instanceof Error && err.message.includes("Failed to fetch"))) {
      return loginOfflineUser(email, password);
    }
    throw err;
  }
}

export async function loginWithGoogleToken(params: {
  id_token: string;
  nom?: string;
  prenom?: string;
  date_naissance?: string;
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
  await cacheCredentialsLocally({
    id: data.user.id,
    email: data.user.email,
    nom: data.user.nom || "",
    prenom: data.user.prenom || "",
    date_naissance: data.user.date_naissance || "",
    pending_sync: false,
  });
  return { session, needs_profile: Boolean(data.needs_profile) };
}

export async function updateProfile(
  session: StoredSession,
  params: { nom: string; prenom: string; date_naissance: string }
): Promise<StoredSession> {
  try {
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
  } catch (err) {
    if (err instanceof TypeError || (err instanceof Error && err.message.includes("Failed to fetch"))) {
      const next: StoredSession = {
        ...session,
        user: {
          ...session.user,
          nom: params.nom.trim(),
          prenom: params.prenom.trim(),
          date_naissance: params.date_naissance,
          profile_complete: true,
          pending_sync: true,
        },
      };
      saveSession(next);
      return next;
    }
    throw err;
  }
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
    citation_check?: any;
  }) => void;
  onError?: (msg: string) => void;
}

export async function streamChat(
  params: {
    question: string;
    provider_mode: ProviderMode;
    law_filter?: string | null;
    history: Array<{ role: "user" | "assistant"; content: string }>;
  },
  handlers: StreamHandlers
) {
  // Si hors ligne navigateur ou backend injoignable -> bascule automatique sur le moteur PWA embarqué
  if (typeof navigator !== "undefined" && !navigator.onLine && params.provider_mode !== "online") {
    handlers.onStatus?.("Mode hors ligne (navigateur) : recherche dans la base embarquée…");
    const res = await runClientOfflineSearch(params.question, params.law_filter);
    handlers.onSources?.(res.sources, res.retrieval_strategy);
    handlers.onDone?.(res);
    return;
  }

  try {
    const resp = await fetch(`${getApiUrl()}/api/chat/stream`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(params),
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
    if (params.provider_mode === "online") {
      handlers.onError?.("Serveur en ligne inaccessible. Passez en mode Auto ou Hors ligne.");
      return;
    }
    handlers.onStatus?.("Backend injoignable — recherche PWA locale dans les 1 705 articles…");
    const res = await runClientOfflineSearch(params.question, params.law_filter);
    handlers.onSources?.(res.sources, res.retrieval_strategy);
    handlers.onDone?.(res);
  }
}

export async function fetchFullArticle(loi: string, article: string) {
  const resp = await fetch(`${getApiUrl()}/api/articles/${encodeURIComponent(loi)}/${encodeURIComponent(article)}`);
  if (!resp.ok) throw new Error("Article introuvable.");
  return (await resp.json()) as { loi: string; article: string; ctx: string; text: string };
}
