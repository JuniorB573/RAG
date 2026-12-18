import type { Metadata, Viewport } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: "CodeNum BJ — Assistant Lois Numériques du Bénin",
  description: "Assistant RAG sur le Code du numérique et le Code pénal du Bénin (En ligne & Hors ligne).",
  manifest: "/manifest.json",
};

export const viewport: Viewport = {
  themeColor: "#0b6e4f",
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="fr">
      <body>{children}</body>
    </html>
  );
}
