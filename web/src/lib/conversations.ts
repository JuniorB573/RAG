import { SourceItem } from "./types";

export interface ConversationThread {
  id: string;
  title: string;
  updatedAt: number;
  messages: Array<{
    id: string;
    role: "user" | "assistant";
    content: string;
    sources?: SourceItem[];
    refused?: boolean;
  }>;
}
