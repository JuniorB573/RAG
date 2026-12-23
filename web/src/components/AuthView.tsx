"use client";

import React, { useEffect, useRef, useState } from "react";
import { Mail, Lock, User, ArrowRight, CheckCircle2, Globe, Eye, EyeOff } from "lucide-react";
import { loginUser, loginWithGoogleToken, registerUser, updateProfile } from "@/lib/api";
import { getT } from "@/lib/i18n";
import { StoredSession } from "@/lib/offlineAuth";
import { AppLang } from "@/lib/types";
import BirthDatePicker from "./BirthDatePicker";
import BrandLogo from "./BrandLogo";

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

const DEFAULT_GOOGLE_WEB_CLIENT_ID =
  "985143130148-pctbrm5lqejdk5044i70u28jb1le9orv.apps.googleusercontent.com";

interface AuthViewProps {
  onAuthenticated: (session: StoredSession) => void;
  backendOnline: boolean;
}

export default function AuthView({ onAuthenticated, backendOnline }: AuthViewProps) {
  const [tab, setTab] = useState<"login" | "register">("login");
  const [lang, setLang] = useState<AppLang>("fr");
  const [needsProfileSession, setNeedsProfileSession] = useState<StoredSession | null>(null);

  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [showConfirmPassword, setShowConfirmPassword] = useState(false);
  const [nom, setNom] = useState("");
  const [prenom, setPrenom] = useState("");
  const [dateNaissance, setDateNaissance] = useState("");

  const [loading, setLoading] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const googleBtnRef = useRef<HTMLDivElement | null>(null);

  const t = getT(lang);

  useEffect(() => {
    try {
      const saved = localStorage.getItem("codenumbj_lang");
      if (saved === "en" || saved === "fr") {
        setLang(saved);
      }
    } catch {}
  }, []);

  const handleLangChange = (nextLang: AppLang) => {
    setLang(nextLang);
    try {
      localStorage.setItem("codenumbj_lang", nextLang);
    } catch {}
  };

  const envClientId = (process.env.NEXT_PUBLIC_GOOGLE_CLIENT_ID || "").split(",")[0].trim();
  const googleClientId = envClientId || DEFAULT_GOOGLE_WEB_CLIENT_ID;
  const isOnline = backendOnline && (typeof navigator !== "undefined" ? navigator.onLine : true);
  const canTryGoogle = Boolean(googleClientId && isOnline);

  useEffect(() => {
    if (!canTryGoogle || needsProfileSession) return;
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
              lang,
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
            setError(
              err instanceof Error
                ? err.message
                : lang === "en"
                  ? "Google sign-in error."
                  : "Erreur de connexion Google."
            );
          } finally {
            setLoading(false);
          }
        },
      });
      googleBtnRef.current.innerHTML = "";
      const availWidth = googleBtnRef.current.parentElement?.clientWidth || 300;
      const btnWidth = Math.min(340, Math.max(220, availWidth));
      window.google.accounts.id.renderButton(googleBtnRef.current, {
        theme: "outline",
        size: "large",
        width: btnWidth,
        text: "continue_with",
        locale: lang,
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
  }, [canTryGoogle, googleClientId, lang, needsProfileSession, onAuthenticated, tab]);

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
          lang,
        });
        onAuthenticated(updated);
      } else if (tab === "login") {
        const s = await loginUser(email, password);
        const withLang: StoredSession = {
          ...s,
          user: { ...s.user, lang: s.user.lang || lang },
        };
        onAuthenticated(withLang);
      } else {
        if (password !== confirmPassword) {
          setError(t.passwordMismatch);
          setLoading(false);
          return;
        }
        const s = await registerUser({
          email,
          password,
          nom,
          prenom,
          date_naissance: dateNaissance,
          lang,
        });
        onAuthenticated(s);
      }
    } catch (err) {
      setError(
        err instanceof Error
          ? err.message
          : lang === "en"
            ? "An error occurred."
            : "Une erreur est survenue."
      );
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="min-h-dvh w-full overflow-x-hidden bg-[#1A1A18] text-[#ECECEC] flex items-center justify-center p-3 sm:p-4">
      <div className="w-full max-w-md bg-[#232321] border border-[#343430] rounded-3xl shadow-2xl p-5 sm:p-8">
        <div className="flex items-center justify-between mb-5">
          <div className="flex items-center gap-3">
            <BrandLogo className="w-11 h-11 rounded-xl shadow" />
            <div>
              <h1 className="text-lg font-bold tracking-tight text-white">CodeNum BJ</h1>
              <p className="text-xs text-[#A8A69E]">{t.subtitle}</p>
            </div>
          </div>
          {/* Pastille passive uniquement : En ligne / Hors ligne */}
          <span
            className={`inline-flex items-center gap-1.5 text-xs px-2.5 py-1 rounded-full border select-none ${
              isOnline
                ? "bg-emerald-500/10 text-emerald-300 border-emerald-500/30"
                : "bg-amber-500/10 text-amber-300 border-amber-500/30"
            }`}
          >
            <span className={`w-2 h-2 rounded-full ${isOnline ? "bg-emerald-400" : "bg-amber-400"}`} />
            {isOnline ? t.online : t.offline}
          </span>
        </div>

        {/* Sélecteur "Langues" contenant Français & English */}
        <div className="mb-5">
          <label
            htmlFor="auth-language-select"
            className="flex items-center gap-1.5 text-xs font-medium text-[#A8A69E] mb-1.5"
          >
            <Globe className="w-3.5 h-3.5 text-[#10B981]" />
            <span>{t.languageLabel}</span>
          </label>
          <select
            id="auth-language-select"
            value={lang}
            onChange={(e) => handleLangChange(e.target.value as AppLang)}
            style={{ colorScheme: "dark" }}
            className="w-full bg-[#1A1A18] border border-[#343430] rounded-xl px-3 py-2 text-sm text-[#ECECEC] focus:outline-none focus:border-[#0B6E4F]"
          >
            <option value="fr" className="bg-[#1A1A18] text-[#ECECEC]">Français</option>
            <option value="en" className="bg-[#1A1A18] text-[#ECECEC]">English</option>
          </select>
        </div>

        {needsProfileSession ? (
          <form onSubmit={handleSubmit} className="space-y-4">
            <div className="p-3 rounded-xl bg-emerald-500/10 border border-emerald-500/30 text-xs text-emerald-200 flex items-start gap-2">
              <CheckCircle2 className="w-4 h-4 shrink-0 mt-0.5" />
              <span>
                {t.googleConnectedHint} ({needsProfileSession.user.email})
              </span>
            </div>

            <div className="grid grid-cols-2 gap-3">
              <div>
                <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.lastName}</label>
                <div className="relative">
                  <User className="w-4 h-4 text-[#7D7B73] absolute left-3 top-3" />
                  <input
                    type="text"
                    required
                    value={nom}
                    onChange={(e) => setNom(e.target.value)}
                    placeholder="KOUASSI"
                    className="w-full bg-[#1A1A18] border border-[#343430] rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-[#0B6E4F]"
                  />
                </div>
              </div>
              <div>
                <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.firstName}</label>
                <input
                  type="text"
                  required
                  value={prenom}
                  onChange={(e) => setPrenom(e.target.value)}
                  placeholder="Afi"
                  className="w-full bg-[#1A1A18] border border-[#343430] rounded-xl px-3 py-2.5 text-sm focus:outline-none focus:border-[#0B6E4F]"
                />
              </div>
            </div>

            <div>
              <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.birthDate}</label>
              <BirthDatePicker
                value={dateNaissance}
                onChange={setDateNaissance}
                lang={lang}
                className="bg-[#1A1A18] border-[#343430] text-[#ECECEC]"
              />
            </div>

            {error && <p className="text-xs text-rose-400 bg-rose-500/10 border border-rose-500/30 rounded-lg p-2.5">{error}</p>}

            <button
              type="submit"
              disabled={loading}
              className="w-full bg-[#0B6E4F] hover:bg-emerald-700 disabled:opacity-50 text-white font-semibold py-2.5 rounded-xl flex items-center justify-center gap-2 transition"
            >
              {loading ? t.saving : t.continueBtn}
              <ArrowRight className="w-4 h-4" />
            </button>
          </form>
        ) : (
          <>
            <div className="grid grid-cols-2 bg-[#1A1A18] p-1 rounded-xl border border-[#343430] mb-5">
              <button
                type="button"
                onClick={() => {
                  setTab("login");
                  setError(null);
                }}
                className={`py-2 text-sm font-medium rounded-lg transition ${
                  tab === "login" ? "bg-[#0B6E4F] text-white" : "text-[#A8A69E] hover:text-white"
                }`}
              >
                {t.login}
              </button>
              <button
                type="button"
                onClick={() => {
                  setTab("register");
                  setError(null);
                }}
                className={`py-2 text-sm font-medium rounded-lg transition ${
                  tab === "register" ? "bg-[#0B6E4F] text-white" : "text-[#A8A69E] hover:text-white"
                }`}
              >
                {t.register}
              </button>
            </div>

            <form onSubmit={handleSubmit} className="space-y-3.5">
              {tab === "register" && (
                <>
                  <div className="grid grid-cols-2 gap-3">
                    <div>
                      <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.lastName}</label>
                      <div className="relative">
                        <User className="w-4 h-4 text-[#7D7B73] absolute left-3 top-3" />
                        <input
                          type="text"
                          required
                          autoCapitalize="words"
                          value={nom}
                          onChange={(e) => setNom(e.target.value)}
                          placeholder="ADOGOUN"
                          className="w-full bg-[#1A1A18] border border-[#343430] rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-[#0B6E4F]"
                        />
                      </div>
                    </div>
                    <div>
                      <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.firstName}</label>
                      <input
                        type="text"
                        required
                        autoCapitalize="words"
                        value={prenom}
                        onChange={(e) => setPrenom(e.target.value)}
                        placeholder="Déo Gracias"
                        className="w-full bg-[#1A1A18] border border-[#343430] rounded-xl px-3 py-2.5 text-sm focus:outline-none focus:border-[#0B6E4F]"
                      />
                    </div>
                  </div>

                  <div>
                    <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.birthDate}</label>
                    <BirthDatePicker
                      value={dateNaissance}
                      onChange={setDateNaissance}
                      lang={lang}
                      className="bg-[#1A1A18] border-[#343430] text-[#ECECEC]"
                    />
                  </div>
                </>
              )}

              <div>
                <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.email}</label>
                <div className="relative">
                  <Mail className="w-4 h-4 text-[#7D7B73] absolute left-3 top-3" />
                  <input
                    type="email"
                    required
                    value={email}
                    onChange={(e) => setEmail(e.target.value)}
                    placeholder="exemple@domaine.bj"
                    className="w-full bg-[#1A1A18] border border-[#343430] rounded-xl pl-9 pr-3 py-2.5 text-sm focus:outline-none focus:border-[#0B6E4F]"
                  />
                </div>
              </div>

              <div>
                <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.password}</label>
                <div className="relative">
                  <Lock className="w-4 h-4 text-[#7D7B73] absolute left-3 top-3" />
                  <input
                    type={showPassword ? "text" : "password"}
                    required
                    minLength={6}
                    value={password}
                    onChange={(e) => setPassword(e.target.value)}
                    placeholder="••••••"
                    className="w-full bg-[#1A1A18] border border-[#343430] rounded-xl pl-9 pr-10 py-2.5 text-sm focus:outline-none focus:border-[#0B6E4F]"
                  />
                  <button
                    type="button"
                    aria-label={showPassword ? t.hidePassword : t.showPassword}
                    title={showPassword ? t.hidePassword : t.showPassword}
                    onClick={() => setShowPassword((v) => !v)}
                    className="absolute right-2.5 top-2.5 p-1 text-[#A8A69E] hover:text-white transition"
                  >
                    {showPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                  </button>
                </div>
              </div>

              {tab === "register" && (
                <div>
                  <label className="block text-xs font-medium text-[#A8A69E] mb-1">{t.confirmPassword}</label>
                  <div className="relative">
                    <Lock className="w-4 h-4 text-[#7D7B73] absolute left-3 top-3" />
                    <input
                      type={showConfirmPassword ? "text" : "password"}
                      required
                      minLength={6}
                      value={confirmPassword}
                      onChange={(e) => setConfirmPassword(e.target.value)}
                      placeholder="••••••"
                      className="w-full bg-[#1A1A18] border border-[#343430] rounded-xl pl-9 pr-10 py-2.5 text-sm focus:outline-none focus:border-[#0B6E4F]"
                    />
                    <button
                      type="button"
                      aria-label={showConfirmPassword ? t.hidePassword : t.showPassword}
                      title={showConfirmPassword ? t.hidePassword : t.showPassword}
                      onClick={() => setShowConfirmPassword((v) => !v)}
                      className="absolute right-2.5 top-2.5 p-1 text-[#A8A69E] hover:text-white transition"
                    >
                      {showConfirmPassword ? <EyeOff className="w-4 h-4" /> : <Eye className="w-4 h-4" />}
                    </button>
                  </div>
                </div>
              )}

              {error && (
                <p className="text-xs text-rose-400 bg-rose-500/10 border border-rose-500/30 rounded-lg p-2.5">{error}</p>
              )}

              <button
                type="submit"
                disabled={loading}
                className="w-full bg-[#0B6E4F] hover:bg-emerald-700 disabled:opacity-50 text-white font-semibold py-2.5 rounded-xl flex items-center justify-center gap-2 transition"
              >
                {loading
                  ? t.processing
                  : tab === "login"
                    ? t.signIn
                    : t.createAccount}
                <ArrowRight className="w-4 h-4" />
              </button>
            </form>

            {canTryGoogle && (
              <>
                <div className="my-5 flex items-center gap-3">
                  <div className="h-px flex-1 bg-[#343430]" />
                  <span className="text-xs text-[#7D7B73]">{t.or}</span>
                  <div className="h-px flex-1 bg-[#343430]" />
                </div>
                <div className="flex justify-center w-full max-w-full overflow-hidden">
                  <div ref={googleBtnRef} className="max-w-full" />
                </div>
              </>
            )}
          </>
        )}

        <p className="mt-6 text-[11px] text-center text-[#7D7B73]">{t.authDisclaimer}</p>
      </div>
    </div>
  );
}
