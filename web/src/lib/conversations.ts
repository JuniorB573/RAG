import { SourceItem } from "./types";

export interface ConversationThread {
  id: string;
  title: string;
  pinned?: boolean;
  updatedAt: number;
  messages: Array<{
    id: string;
    role: "user" | "assistant";
    content: string;
    createdAt?: number;
    feedback?: "up" | "down" | null;
    imageDataUrl?: string;
    images?: string[];
    sources?: SourceItem[];
    refused?: boolean;
  }>;
}
