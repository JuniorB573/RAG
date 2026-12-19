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
    imageDataUrl?: string;
    sources?: SourceItem[];
    refused?: boolean;
  }>;
}
