import { createRemoteShare, SharedConversationData } from "./api";
import { ConversationThread } from "./conversations";
import { AppLang } from "./types";

export const PENDING_FORK_KEY = "codenumbj_pending_fork_v1";

function toBase64Url(bytes: Uint8Array): string {
  let bin = "";
  for (let i = 0; i < bytes.length; i += 1) {
    bin += String.fromCharCode(bytes[i]);
  }
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function fromBase64Url(str: string): Uint8Array {
  const pad = "=".repeat((4 - (str.length % 4)) % 4);
  const b64 = (str + pad).replace(/-/g, "+").replace(/_/g, "/");
  const bin = atob(b64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    bytes[i] = bin.charCodeAt(i);
  }
  return bytes;
}

export function encodeSharePayload(data: {
  title: string;
  lang: AppLang;
  author_name: string;
  messages: ConversationThread["messages"];
}): string {
  const compact = {
    t: data.title,
    l: data.lang,
    a: data.author_name,
    c: new Date().toISOString(),
    m: data.messages.slice(0, 40).map((m) => ({
      i: m.id,
      r: m.role,
      c: m.content,
      s: m.sources?.slice(0, 6).map((src) => ({
        label: src.label,
        loi: src.loi,
        article: src.article ?? null,
        ctx: src.ctx || "",
        text: src.text.slice(0, 800),
        is_cross_ref: Boolean(src.is_cross_ref),
      })),
    })),
  };
  const bytes = new TextEncoder().encode(JSON.stringify(compact));
  return toBase64Url(bytes);
}

export function decodeSharePayload(encoded: string): SharedConversationData | null {
  try {
    const jsonStr = new TextDecoder().decode(fromBase64Url(encoded));
    const raw = JSON.parse(jsonStr) as {
      t?: string;
      l?: string;
      a?: string;
      c?: string;
      m?: Array<{
        i?: string;
        r?: string;
        c?: string;
        s?: SharedConversationData["messages"][number]["sources"];
      }>;
    };
    const msgs = (raw.m || [])
      .filter((m) => m.r === "user" || m.r === "assistant")
      .map((m, idx) => ({
        id: m.i || `s-${idx}`,
        role: (m.r === "user" ? "user" : "assistant") as "user" | "assistant",
        content: m.c || "",
        sources: m.s || [],
      }));
    if (msgs.length === 0) return null;
    return {
      share_id: "local",
      title: raw.t || "CodeNum BJ",
      lang: raw.l === "en" ? "en" : "fr",
      author_name: raw.a || "",
      created_at: raw.c || new Date().toISOString(),
      messages: msgs,
    };
  } catch {
    return null;
  }
}

export async function createShareLink(params: {
  title: string;
  lang: AppLang;
  author_name: string;
  messages: ConversationThread["messages"];
  origin?: string;
}): Promise<string> {
  const baseOrigin =
    (params.origin || (typeof window !== "undefined" ? window.location.origin : "https://codenum-bj.vercel.app")).replace(
      /\/+$/,
      ""
    );

  try {
    const created = await createRemoteShare({
      title: params.title,
      lang: params.lang,
      author_name: params.author_name,
      messages: params.messages,
    });
    if (created.share_id) {
      return `${baseOrigin}/share/${encodeURIComponent(created.share_id)}`;
    }
  } catch {
    // Fallback autonome si le backend est hors ligne ou pas encore redéployé
  }

  const encoded = encodeSharePayload({
    title: params.title,
    lang: params.lang,
    author_name: params.author_name,
    messages: params.messages,
  });
  return `${baseOrigin}/share/local?d=${encoded}`;
}
