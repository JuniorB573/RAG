"use client";

import React, { useEffect, useState } from "react";
import AuthView from "@/components/AuthView";
import ChatApp from "@/components/ChatApp";
import { fetchHealth } from "@/lib/api";
import { getSavedSession, StoredSession } from "@/lib/offlineAuth";

export default function HomePage() {
  const [session, setSession] = useState<StoredSession | null>(null);
  const [ready, setReady] = useState(false);
  const [backendOnline, setBackendOnline] = useState(false);

  useEffect(() => {
    setSession(getSavedSession());
    setReady(true);

    if ("serviceWorker" in navigator) {
      navigator.serviceWorker.register("/sw.js").catch(() => {});
    }

    fetchHealth().then((h) => setBackendOnline(Boolean(h)));
  }, []);

  if (!ready) {
    return (
      <div className="min-h-screen bg-[#07100D] flex items-center justify-center text-slate-400 text-sm">
        Chargement de CodeNum BJ…
      </div>
    );
  }

  if (!session || !session.user.profile_complete) {
    return <AuthView backendOnline={backendOnline} onAuthenticated={(s) => setSession(s)} />;
  }

  return <ChatApp session={session} onSessionUpdate={(s) => setSession(s)} />;
}
