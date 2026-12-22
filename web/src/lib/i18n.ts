import { AppLang } from "./types";

export const TRANSLATIONS = {
  fr: {
    subtitle: "Assistant juridique du Bénin",
    online: "En ligne",
    offline: "Hors ligne",
    login: "Connexion",
    register: "Inscription",
    languageLabel: "Langues",
    settings: "Paramètres",
    lastName: "Nom",
    firstName: "Prénom",
    birthDate: "Date de naissance",
    email: "Adresse email",
    password: "Mot de passe",
    signIn: "Se connecter",
    createAccount: "Créer mon compte",
    processing: "Traitement…",
    saving: "Enregistrement…",
    continueBtn: "Continuer",
    or: "ou",
    googleConnectedHint: "Compte Google connecté. Complétez vos informations :",
    authDisclaimer: "Information juridique générale sur le droit du numérique au Bénin.",
    newChat: "Nouvelle discussion",
    lawLibrary: "Bibliothèque des lois",
    recents: "Récents",
    noConversations: "Aucune conversation enregistrée",
    pin: "Épingler",
    unpin: "Désépingler",
    deleteChat: "Supprimer",
    rename: "Renommer",
    renamePlaceholder: "Nom de la discussion",
    exportChat: "Exporter en PDF",
    myProfile: "Mon profil",
    logout: "Se déconnecter",
    welcomeTitle: (name: string) => `Bonjour ${name}, comment puis-je vous aider ?`,
    welcomeSubtitle: "Posez votre question sur le droit du numérique ou le Code pénal du Bénin.",
    inputPlaceholderWelcome: "Décrivez votre situation ou posez une question juridique…",
    inputPlaceholderChat: "Répondre à CodeNum BJ…",
    allLaws: "Toutes les lois du corpus",
    allLawsShort: "Toutes les lois",
    disclaimerFooter: "Information générale uniquement — ne remplace pas l'avis d'un professionnel du droit.",
    sourcesTitle: "Sources juridiques",
    crossRefBadge: "Renvoi cité",
    readFullArticle: "Lire l'article complet",
    listen: "Écouter",
    stopListen: "Arrêter",
    dictate: "Dicter la question",
    stopDictate: "Arrêter la dictée",
    takePhoto: "Prendre une photo",
    removePhoto: "Retirer la photo",
    photoDefaultPrompt: "Analyse cette photo selon le droit du numérique et le Code pénal du Bénin.",
    voiceUnsupported: "Dictée vocale non supportée par ce navigateur.",
    analyzing: "Analyse des textes juridiques…",
    drafting: "Rédaction de l'explication…",
    save: "Enregistrer",
    libraryHeading: "Bibliothèque des lois du Bénin",
    librarySubheading: "Consultez et lisez librement les textes officiels complets, y compris la Loi n° 2020-35, en ligne comme hors ligne.",
    articlesCount: "articles",
    backToList: "Retour à la liste",
    explainInChat: "Expliquer cet article dans le chat",
    searchArticlePlaceholder: "Rechercher un numéro d'article ou un mot-clé",
    displayedArticles: "article(s) affiché(s)",
    searchHintLong: " (utilisez la recherche pour accéder directement à un article précis)",
    loadingLaws: "Chargement de la bibliothèque juridique…",
    suggestions: [
      "Ma photo a été publiée sur Facebook sans mon accord",
      "Sanction du harcèlement par message électronique",
      "Piratage d'un compte email ou système informatique",
      "Que change la loi n° 2020-35 pour l'APDP et l'ARCEP ?",
    ],
  },
  en: {
    subtitle: "Benin Digital Law Assistant",
    online: "Online",
    offline: "Offline",
    login: "Sign in",
    register: "Sign up",
    languageLabel: "Languages",
    settings: "Settings",
    lastName: "Last name",
    firstName: "First name",
    birthDate: "Date of birth",
    email: "Email address",
    password: "Password",
    signIn: "Sign in",
    createAccount: "Create account",
    processing: "Processing…",
    saving: "Saving…",
    continueBtn: "Continue",
    or: "or",
    googleConnectedHint: "Google account connected. Complete your profile:",
    authDisclaimer: "General legal information on Beninese digital law.",
    newChat: "New chat",
    lawLibrary: "Law Library",
    recents: "Recents",
    noConversations: "No saved conversations",
    pin: "Pin",
    unpin: "Unpin",
    deleteChat: "Delete",
    rename: "Rename",
    renamePlaceholder: "Chat title",
    exportChat: "Export PDF",
    myProfile: "My profile",
    logout: "Sign out",
    welcomeTitle: (name: string) => `Hello ${name}, how can I help you?`,
    welcomeSubtitle: "Ask your question about Benin's Digital Code or Penal Code.",
    inputPlaceholderWelcome: "Describe your situation or ask a legal question…",
    inputPlaceholderChat: "Reply to CodeNum BJ…",
    allLaws: "All laws in corpus",
    allLawsShort: "All laws",
    disclaimerFooter: "General information only — not a substitute for advice from a legal professional.",
    sourcesTitle: "Legal sources",
    crossRefBadge: "Cross-reference",
    readFullArticle: "Read full article",
    listen: "Listen",
    stopListen: "Stop",
    dictate: "Voice input",
    stopDictate: "Stop listening",
    takePhoto: "Take photo",
    removePhoto: "Remove photo",
    photoDefaultPrompt: "Analyze this photo under Benin digital law and the Penal Code.",
    voiceUnsupported: "Voice dictation is not supported by this browser.",
    analyzing: "Analyzing legal provisions…",
    drafting: "Drafting explanation…",
    save: "Save",
    libraryHeading: "Benin Law Library",
    librarySubheading: "Browse and read the full official texts, including Law No. 2020-35, both online and offline.",
    articlesCount: "articles",
    backToList: "Back to list",
    explainInChat: "Explain this article in chat",
    searchArticlePlaceholder: "Search article number or keyword",
    displayedArticles: "article(s) shown",
    searchHintLong: " (use search to jump to a specific article)",
    loadingLaws: "Loading law library…",
    suggestions: [
      "Someone posted my photo on Facebook without my consent",
      "Penalty for online harassment via electronic messages",
      "Hacking someone's email account or computer system",
      "What does Law 2020-35 change for APDP and ARCEP?",
    ],
  },
} as const;

export function getT(lang: AppLang) {
  return TRANSLATIONS[lang] || TRANSLATIONS.fr;
}

export function stripMarkdownForSpeech(md: string, lang: AppLang = "fr"): string {
  const isEn = lang === "en";
  const lines = md
    .replace(/#{1,6}\s*/g, "")
    .replace(/\*\*([^*]+)\*\*/g, "$1")
    .replace(/\*([^*]+)\*/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    .replace(/\[([^\]]+)\]/g, "$1")
    .replace(/^\s*[-*•]\s+/gm, "")
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean)
    .map((line) => (/[.!?:;,]$/.test(line) ? line : `${line}.`));

  let s = lines.join(" ");
  for (let i = 0; i < 3; i += 1) {
    s = s.replace(/(\d)[\s\u00a0\u202f\u2009]+(\d{3})\b/g, "$1$2");
  }
  s = s.replace(/(\d+)\s*(?:F[-.\s]*CFA|FCFA|francs?\s*CFA)\b/gi, (_, numStr: string) => {
    const isSingular = numStr === "1";
    return isEn
      ? `${numStr} CFA ${isSingular ? "franc" : "francs"}`
      : `${numStr} ${isSingular ? "franc CFA" : "francs CFA"}`;
  });
  s = s.replace(/(\d+)\s*(?:Frs|F)(?=\s|[.,;:!?)]|$)/gi, (_, numStr: string) => {
    const isSingular = numStr === "1";
    return `${numStr} ${isSingular ? "franc" : "francs"}`;
  });
  s = s.replace(/\b(?:F[-.\s]*CFA|FCFA)\b/gi, isEn ? "CFA francs" : "francs CFA");
  s = s.replace(/\b((?:19|20)\d{2})-(\d{1,3})\b/g, "$1 $2");
  s = s.replace(/\bn°\s*/gi, isEn ? "number " : "numéro ");
  s = s.replace(/\barts?\.\s*/gi, isEn ? "Article " : "article ");
  s = s.replace(/\bal\.\s*/gi, isEn ? "paragraph " : "alinéa ");
  s = s.replace(/\bcf\.\s*/gi, isEn ? "see " : "confère ");
  s = s.replace(/§/g, isEn ? "section " : "paragraphe ");
  s = s.replace(/%/g, isEn ? " percent" : " pour cent");
  s = s.replace(/\s*[—–]\s*/g, ", ");
  s = s.replace(/\.\s*\.+/g, ".");
  return s.replace(/\s+/g, " ").trim();
}
