"use client";

import React, { useEffect, useRef, useState } from "react";
import { Scale, Mail, Lock, User, Calendar, Wifi, WifiOff, ArrowRight, CheckCircle2 } from "lucide-react";
import { loginUser, loginWithGoogleToken, registerUser, updateProfile } from "@/lib/api";
import { StoredSession } from "@/lib/offlineAuth";

declare global {
  interface Window {
    google?: {
      accounts: {
        id: {
          initialize: (cfg: { client_id: string; callback: (res: { credential: string }) => void }) => void;
          renderButton: (el: HTMLElement, opts: Record<string, unknown>) => void;
        };
      };
    };
  }
}

interface AuthViewProps {
  onAuthenticated: (session: StoredSession) => void;
  backendOnline: boolean;
}

export default function AuthView({ onAuthenticated, backendOnline }: AuthViewProps) {
  const [tab, setTab] = useState<"login" | "register">("login");
  const [needsProfileSession, setNeedsProfileSession] = useState<StoredSession | null>(null);

  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [nom, setNom] = useState("");
  const [prenom, setPrenom] = useState("");
  const [dateNaissance, setDateNaissance] = useState("");

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const googleBtnRef = useRef<HTMLDivElement | null>(null);

  const googleClientId = process.env.NEXT_PUBLIC_GOOGLE_CLIENT_ID || "";

  useEffect(() => {
    if (!googleClientId || !backendOnline || needsProfileSession) return;
    const scriptId = "google-gsi-script";
    const initGsi = () => {
      if (!window.google || !googleBtnRef.current) return;
      window.google.accounts.id.initialize({
        client_id: googleClientId,
        callback: async (response) => {
          setError(null);
          setLoading(true);
          try {
            const { session, needs_profile } = await loginWithGoogleToken({
              id_token: response.credential,
            });
            if (needs_profile) {
              setNom(session.user.nom || "");
              setPrenom(session.user.prenom || "");
              setDateNaissance(session.user.date_naissance || "");
              setNeedsProfileSession(session);
            } else {
              onAuthenticated(session);
            }
          } catch (err) {
            setError(err instanceof Error ? err.message : "Erreur Google Sign-In.");
          } finally {
            setLoading(false);
          }
        },
      });
      googleBtnRef.current.innerHTML = "";
      window.google.accounts.id.renderButton(googleBtnRef.current, {
        theme: "outline",
        size: "large",
        width: 340,
        text: "continue_with",
        locale: "fr",
      });
    };

    if (!document.getElementById(scriptId)) {
      const s = document.createElement("script");
      s.id = scriptId;
      s.src = "https://accounts.google.com/gsi/client";
      s.async = true;
      s.defer = true;
      s.onload = initGsi;
      document.body.appendChild(s);
    } else {
      initGsi();
    }
  }, [googleClientId, backendOnline, needsProfileSession, onAuthenticated, tab]);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setLoading(true);
    try {
      if (needsProfileSession) {
        const updated = await updateProfile(needsProfileSession, {
          nom,
          prenom,
          date_naissance: dateNaissance,
        });
        onAuthenticated(updated);
      } else if (tab === "login") {
        const s = await loginUser(email, password);
        onAuthenticated(s);
      } else {
        const s = await registerUser({
          email,
          password,
          nom,
          prenom,
          date_naissance: dateNaissance,
        });
        onAuthenticated(s);
      }
    } catch (err) {
      setError(err instanceof Error ? err.message : "Une erreur est survenue.");
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-screen bg-gradient-to-br from-[#07100D] via-[#0B1C16] to-[#0F241C] text-slate-100 flex items-center justify-center p-4">
      <div className="w-full max-w-md bg-[#0F1B17]/95 border border-[#1E352D] rounded-2xl shadow-2xl p-6 sm:p-8 backdrop-blur">
        <div className="flex items-center justify-between mb-6">
          <div className="flex items-center gap-3">
            <div className="w-11 h-11 rounded-xl bg-[#0B6E4F]/25 border border-[#F4C95D]/40 flex items-center justify-center text-[#F4C95D]">
              <Scale className="w-6 h-6" />
            </div>
            <div>
              <h1 className="text-lg font-bold tracking-tight text-white">CodeNum BJ</h1>
              <p className="text-xs text-slate-400">Lois numériques &amp; Code pénal du Bénin</p>
            </div>
          </div>
          <span
            className={`inline-flex items-center gap-1.5 text-xs px-2.5 py-1 rounded-full border ${
              backendOnline
                ? "bg-emerald-500/10 text-emerald-300 border-emerald-500/30"
                : "bg-amber-500/10 text-amber-300 border-amber-500/30"
            }`}
          >
            {backendOnline ? <Wifi className="w-3.5 h-3.5" /> : <WifiOff className="w-3.5 h-3.5" />}
            {backendOnline ? "En ligne" : "Hors ligne"}
          </span>
        </div>

        {needsProfileSession ? (
          <form onSubmit={handleSubmit} className="space-y-4">
            <div className="p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-xs text-emerald-200 flex items-start gap-2">
              <CheckCircle2 className="w-4 h-4 shrink-0 mt-0.5" />
              <span>
                Compte Google connecté ({needsProfileSession.user.email}). Complétez vos informations pour finaliser :
              </span>
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs font-medium text-slate-300 mb-1">Nom</label>
                <div className="relative">
                  <User className="w-4 h-4 text-slate-500 absolute left-3 top-3" />
                  <input
                    type="text"
                    required
                    value={nom}
                    onChange={(e) => setNom(e.target.value)}
                    placeholder="KOUASSI"
                    className="w-full bg-slate-950 border border-slate-700 rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-emerald-500"
                  />
                </div>
              </div>
              <div>
                <label className="block text-xs font-medium text-slate-300 mb-1">Prénom</label>
                <input
                  type="text"
                  required
                  value={prenom}
                  onChange={(e) => setPrenom(e.target.value)}
                  placeholder="Afi"
                  className="w-full bg-slate-950 border border-slate-700 rounded-xl px-3 py-2.5 text-sm focus:outline-none focus:border-emerald-500"
                />
              </div>
            </div>

            <div>
              <label className="block text-xs font-medium text-slate-300 mb-1">Date de naissance</label>
              <div className="relative">
                <Calendar className="w-4 h-4 text-slate-500 absolute left-3 top-3" />
                <input
                  type="date"
                  required
                  value={dateNaissance}
                  onChange={(e) => setDateNaissance(e.target.value)}
                  className="w-full bg-slate-950 border border-slate-700 rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-emerald-500"
                />
              </div>
            </div>

            {error && <p className="text-xs text-rose-400 bg-rose-500/10 border border-rose-500/30 rounded-lg p-2.5">{error}</p>}

            <button
              type="submit"
              disabled={loading}
              className="w-full bg-emerald-600 hover:bg-emerald-500 disabled:opacity-50 text-white font-semibold py-2.5 rounded-xl flex items-center justify-center gap-2 transition"
            >
              {loading ? "Enregistrement…" : "Accéder à l'assistant"}
              <ArrowRight className="w-4 h-4" />
            </button>
          </form>
        ) : (
          <>
            <div className="grid grid-cols-2 bg-slate-950 p-1 rounded-xl border border-slate-800 mb-5">
              <button
                type="button"
                onClick={() => {
                  setTab("login");
                  setError(null);
                }}
                className={`py-2 text-sm font-medium rounded-lg transition ${
                  tab === "login" ? "bg-emerald-600 text-white" : "text-slate-400 hover:text-slate-200"
                }`}
              >
                Connexion
              </button>
              <button
                type="button"
                onClick={() => {
                  setTab("register");
                  setError(null);
                }}
                className={`py-2 text-sm font-medium rounded-lg transition ${
                  tab === "register" ? "bg-emerald-600 text-white" : "text-slate-400 hover:text-slate-200"
                }`}
              >
                Inscription
              </button>
            </div>

            <form onSubmit={handleSubmit} className="space-y-3.5">
              {tab === "register" && (
                <>
                  <div className="grid grid-cols-2 gap-3">
                    <div>
                      <label className="block text-xs font-medium text-slate-300 mb-1">Nom</label>
                      <div className="relative">
                        <User className="w-4 h-4 text-slate-500 absolute left-3 top-3" />
                        <input
                          type="text"
                          required
                          value={nom}
                          onChange={(e) => setNom(e.target.value)}
                          placeholder="ADOGOUN"
                          className="w-full bg-slate-950 border border-slate-700 rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-emerald-500"
                        />
                      </div>
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-slate-300 mb-1">Prénom</label>
                      <input
                        type="text"
                        required
                        value={prenom}
                        onChange={(e) => setPrenom(e.target.value)}
                        placeholder="Déo Gracias"
                        className="w-full bg-slate-950 border border-slate-700 rounded-xl px-3 py-2.5 text-sm focus:outline-none focus:border-emerald-500"
                      />
                    </div>
                  </div>

                  <div>
                    <label className="block text-xs font-medium text-slate-300 mb-1">Date de naissance</label>
                    <div className="relative">
                      <Calendar className="w-4 h-4 text-slate-500 absolute left-3 top-3" />
                      <input
                        type="date"
                        required
                        value={dateNaissance}
                        onChange={(e) => setDateNaissance(e.target.value)}
                        className="w-full bg-slate-950 border border-slate-700 rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-emerald-500"
                      />
                    </div>
                  </div>
                </>
              )}

              <div>
                <label className="block text-xs font-medium text-slate-300 mb-1">Adresse email</label>
                <div className="relative">
                  <Mail className="w-4 h-4 text-slate-500 absolute left-3 top-3" />
                  <input
                    type="email"
                    required
                    value={email}
                    onChange={(e) => setEmail(e.target.value)}
                    placeholder="exemple@domaine.bj"
                    className="w-full bg-slate-950 border border-slate-700 rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-emerald-500"
                  />
                </div>
              </div>

              <div>
                <label className="block text-xs font-medium text-slate-300 mb-1">Mot de passe</label>
                <div className="relative">
                  <Lock className="w-4 h-4 text-slate-500 absolute left-3 top-3" />
                  <input
                    type="password"
                    required
                    minLength={6}
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    placeholder="••••••"
                    className="w-full bg-slate-950 border border-slate-700 rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-emerald-500"
                  />
                </div>
              </div>

              {error && (
                <p className="text-xs text-rose-400 bg-rose-500/10 border border-rose-500/30 rounded-lg p-2.5">{error}</p>
              )}

              <button
                type="submit"
                disabled={loading}
                className="w-full bg-emerald-600 hover:bg-emerald-500 disabled:opacity-50 text-white font-semibold py-2.5 rounded-xl flex items-center justify-center gap-2 transition"
              >
                {loading
                  ? "Traitement…"
                  : tab === "login"
                    ? "Se connecter"
                    : "Créer mon compte"}
                <ArrowRight className="w-4 h-4" />
              </button>
            </form>

            <div className="my-5 flex items-center gap-3">
              <div className="h-px flex-1 bg-slate-800" />
              <span className="text-xs text-slate-500">ou</span>
              <div className="h-px flex-1 bg-slate-800" />
            </div>

            {backendOnline && googleClientId ? (
              <div className="flex justify-center">
                <div ref={googleBtnRef} />
              </div>
            ) : (
              <div className="text-center text-xs text-slate-400 bg-slate-950/70 border border-slate-800 rounded-xl p-3">
                {!backendOnline
                  ? "Connexion Google disponible dès que Internet et le serveur sont actifs. En mode hors ligne, utilisez la connexion / inscription locale ci-dessus."
                  : "Pour activer le bouton Google Sign-In, définissez NEXT_PUBLIC_GOOGLE_CLIENT_ID et GOOGLE_CLIENT_ID."}
              </div>
            )}
          </>
        )}

        <p className="mt-6 text-[11px] text-center text-slate-500">
          Accessible en ligne (Vercel + IA) et 100 % hors ligne (base embarquée). Ne saisissez pas de données sensibles dans le chat.
        </p>
      </div>
    </div>
  );
}
