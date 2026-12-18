import { AppLang, UserProfile } from "./types";

const SESSION_KEY = "lexbenin_session_v1";
const LOCAL_USERS_KEY = "lexbenin_local_users_v1";

interface LocalUserRecord {
  id: string;
  email: string;
  passwordHash: string;
  salt: string;
  nom: string;
  prenom: string;
  date_naissance: string;
  lang?: AppLang;
  pending_sync?: boolean;
}

export interface StoredSession {
  token: string;
  user: UserProfile;
}

async function sha256Hex(input: string): Promise<string> {
  const buf = new TextEncoder().encode(input);
  const digest = await crypto.subtle.digest("SHA-256", buf);
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function getLocalUsers(): LocalUserRecord[] {
  if (typeof window === "undefined") return [];
  try {
    return JSON.parse(localStorage.getItem(LOCAL_USERS_KEY) || "[]");
  } catch {
    return [];
  }
}

function saveLocalUsers(users: LocalUserRecord[]) {
  if (typeof window === "undefined") return;
  localStorage.setItem(LOCAL_USERS_KEY, JSON.stringify(users));
}

export function getSavedSession(): StoredSession | null {
  if (typeof window === "undefined") return null;
  try {
    const raw = localStorage.getItem(SESSION_KEY);
    return raw ? (JSON.parse(raw) as StoredSession) : null;
  } catch {
    return null;
  }
}

export function saveSession(session: StoredSession | null) {
  if (typeof window === "undefined") return;
  if (!session) {
    localStorage.removeItem(SESSION_KEY);
  } else {
    localStorage.setItem(SESSION_KEY, JSON.stringify(session));
  }
}

export async function cacheCredentialsLocally(params: {
  id: string;
  email: string;
  password?: string;
  nom: string;
  prenom: string;
  date_naissance: string;
  lang?: AppLang;
  pending_sync?: boolean;
}) {
  const email = params.email.trim().toLowerCase();
  const users = getLocalUsers();
  const existingIdx = users.findIndex((u) => u.email === email);
  const salt = existingIdx >= 0 ? users[existingIdx].salt : Math.random().toString(36).slice(2, 12);
  const passwordHash = params.password
    ? await sha256Hex(`${salt}:${params.password}`)
    : existingIdx >= 0
      ? users[existingIdx].passwordHash
      : "";

  const rec: LocalUserRecord = {
    id: params.id,
    email,
    passwordHash,
    salt,
    nom: params.nom.trim(),
    prenom: params.prenom.trim(),
    date_naissance: params.date_naissance,
    lang: params.lang || (existingIdx >= 0 ? users[existingIdx].lang : "fr") || "fr",
    pending_sync: params.pending_sync,
  };
  if (existingIdx >= 0) {
    users[existingIdx] = rec;
  } else {
    users.push(rec);
  }
  saveLocalUsers(users);
}

export async function registerOfflineUser(params: {
  email: string;
  password: string;
  nom: string;
  prenom: string;
  date_naissance: string;
  lang?: AppLang;
}): Promise<StoredSession> {
  const email = params.email.trim().toLowerCase();
  if (!email.includes("@")) throw new Error("Adresse email invalide.");
  if (params.password.length < 6) throw new Error("Mot de passe : 6 caractères minimum.");
  if (!params.nom.trim() || !params.prenom.trim() || !params.date_naissance) {
    throw new Error("Nom, prénom et date de naissance sont obligatoires.");
  }

  const users = getLocalUsers();
  if (users.some((u) => u.email === email)) {
    throw new Error("Un compte local existe déjà avec cet email.");
  }
  const id = `local-${Date.now()}`;
  const lang: AppLang = params.lang === "en" ? "en" : "fr";
  await cacheCredentialsLocally({ ...params, id, lang, pending_sync: true });

  const session: StoredSession = {
    token: `offline-${id}`,
    user: {
      id,
      email,
      nom: params.nom.trim(),
      prenom: params.prenom.trim(),
      date_naissance: params.date_naissance,
      lang,
      auth_provider: "offline-local",
      profile_complete: true,
      pending_sync: true,
    },
  };
  saveSession(session);
  return session;
}

export async function loginOfflineUser(email: string, password: string): Promise<StoredSession> {
  const emailClean = email.trim().toLowerCase();
  const users = getLocalUsers();
  const found = users.find((u) => u.email === emailClean);
  if (!found || !found.passwordHash) {
    throw new Error("Compte introuvable hors ligne. Connectez-vous au réseau ou créez un compte local.");
  }
  const h = await sha256Hex(`${found.salt}:${password}`);
  if (h !== found.passwordHash) {
    throw new Error("Email ou mot de passe incorrect.");
  }
  const session: StoredSession = {
    token: `offline-${found.id}`,
    user: {
      id: found.id,
      email: found.email,
      nom: found.nom,
      prenom: found.prenom,
      date_naissance: found.date_naissance,
      lang: found.lang || "fr",
      auth_provider: "offline-local",
      profile_complete: Boolean(found.nom && found.prenom && found.date_naissance),
      pending_sync: found.pending_sync,
    },
  };
  saveSession(session);
  return session;
}
