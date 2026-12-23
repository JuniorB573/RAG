export type AppLang = "fr" | "en";

export interface UserProfile {
  id: string;
  email: string;
  nom: string;
  prenom: string;
  date_naissance: string;
  lang?: AppLang;
  auth_provider: "local" | "google" | "offline-local";
  profile_complete: boolean;
  pending_sync?: boolean;
}

export interface SourceItem {
  label: string;
  loi: string;
  article?: string | null;
  ctx?: string;
  score?: number | null;
  text: string;
  is_cross_ref?: boolean;
}

export interface CitationCheck {
  cited: string[];
  provided: string[];
  ungrounded: string[];
  all_verified: boolean;
}

export interface ChatMessage {
  id: string;
  role: "user" | "assistant";
  content: string;
  createdAt?: number;
  feedback?: "up" | "down" | null;
  imageDataUrl?: string;
  images?: string[];
  sources?: SourceItem[];
  provider?: string | null;
  model?: string | null;
  retrieval_strategy?: string | null;
  latency_s?: number;
  refused?: boolean;
  citation_check?: CitationCheck | null;
}

export interface RuntimeStatus {
  gemini: {
    api_key_present: boolean;
    online_reachable: boolean;
    available: boolean;
    model: string;
  };
  ollama: {
    available: boolean;
    models: string[];
    selected: string | null;
  };
  gguf: {
    available: boolean;
    files: string[];
    selected: string | null;
  };
  extractive: { available: boolean };
  hf_cache?: Record<string, boolean>;
}

export interface HealthResponse {
  status: string;
  chunks_count: number;
  laws: Record<string, number>;
  google_client_id_configured?: boolean;
  runtime: RuntimeStatus;
  disclaimer: string;
}

export type ProviderMode = "auto" | "online" | "offline";
