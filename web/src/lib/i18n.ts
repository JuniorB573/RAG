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
    confirmPassword: "Confirmer le mot de passe",
    passwordMismatch: "Les mots de passe ne correspondent pas.",
    showPassword: "Afficher le mot de passe",
    hidePassword: "Masquer le mot de passe",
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
    shareChat: "Partager",
    shareModalTitle: "Partager la discussion",
    shareModalDesc:
      "Ce lien donne un accès en lecture seule. Le destinataire pourra lire l'échange ou créer sa propre copie pour continuer la discussion.",
    shareReadOnlyBadge: "Discussion partagée · Lecture seule",
    shareContinueBtn: "Continuer cette discussion",
    copyLink: "Copier le lien",
    linkCopied: "Lien copié !",
    shareEmptyErr: "Aucun message à partager dans cette discussion.",
    shareUnavailable:
      "Lien de partage court indisponible pour le moment. Vérifiez votre connexion ou utilisez Exporter en PDF.",
    shareOfflineErr: "Connexion Internet requise pour partager une discussion.",
    shareGenerating: "Création du lien de partage…",
    shareNotFound: "Discussion partagée introuvable ou lien invalide.",
    shareLoading: "Chargement de la discussion partagée…",
    sharedBy: "Partagé par",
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
    copyMessage: "Copier",
    copiedMessage: "Copié",
    retryMessage: "Réessayer",
    editMessage: "Modifier",
    likeResponse: "Utile",
    dislikeResponse: "Pas utile",
    justNow: "À l'instant",
    yesterday: "Hier",
    cancel: "Annuler",
    send: "Envoyer",
    dictate: "Dicter la question",
    stopDictate: "Arrêter la dictée",
    takePhoto: "Prendre une photo",
    importPhoto: "Importer une photo",
    removePhoto: "Retirer la photo",
    rotatePhoto: "Pivoter",
    maxPhotosHint: (count: number) => `${count}/10 photos max`,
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
    confirmPassword: "Confirm password",
    passwordMismatch: "Passwords do not match.",
    showPassword: "Show password",
    hidePassword: "Hide password",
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
    shareChat: "Share",
    shareModalTitle: "Share conversation",
    shareModalDesc:
      "This link grants read-only access. Recipients can read the conversation or fork a copy to continue chatting.",
    shareReadOnlyBadge: "Shared chat · Read-only",
    shareContinueBtn: "Continue this chat",
    copyLink: "Copy link",
    linkCopied: "Link copied!",
    shareEmptyErr: "No messages to share in this conversation.",
    shareUnavailable:
      "Short share link is currently unavailable. Check your connection or use Export PDF.",
    shareOfflineErr: "Internet connection required to share a conversation.",
    shareGenerating: "Creating share link…",
    shareNotFound: "Shared conversation not found or invalid link.",
    shareLoading: "Loading shared conversation…",
    sharedBy: "Shared by",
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
    copyMessage: "Copy",
    copiedMessage: "Copied",
    retryMessage: "Retry",
    editMessage: "Edit",
    likeResponse: "Helpful",
    dislikeResponse: "Not helpful",
    justNow: "Just now",
    yesterday: "Yesterday",
    cancel: "Cancel",
    send: "Send",
    dictate: "Voice input",
    stopDictate: "Stop listening",
    takePhoto: "Take photo",
    importPhoto: "Import photo",
    removePhoto: "Remove photo",
    rotatePhoto: "Rotate",
    maxPhotosHint: (count: number) => `${count}/10 photos max`,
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

const NUM_WORD_PATTERN =
  "(?:z[eé]ro|un|une|deux|trois|quatre|cinq|six|sept|huit|neuf|dix|onze|douze|treize|quatorze|quinze|seize|vingt|trente|quarante|cinquante|soixante|cent|cents|mille|millions?|milliards?|premier|premi[eè]re|second|seconde|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|hundred|thousands?|millions?|billions?)";

export function stripMarkdownForSpeech(md: string, lang: AppLang = "fr"): string {
  const isEn = lang === "en";
  const lines = md
    .replace(/#{1,6}\s*/g, "")
    .replace(/https?:\/\/\S+/g, "")
    .replace(/\*\*([^*]+)\*\*/g, "$1")
    .replace(/\*([^*]+)\*/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/\[([^\]]+)\]\([^)]+\)/g, "$1")
    .replace(/\[([^\]]+)\]/g, "$1")
    .replace(/^\s*\|.*\|\s*$/gm, "")
    .replace(/^\s*[-*•]+\s+/gm, "")
    .split("\n")
    .map((line) => line.trim())
    .filter(Boolean)
    .map((line) => (/[.!?:;,]$/.test(line) ? line : `${line}.`));

  let s = lines.join(" ");
  for (let i = 0; i < 3; i += 1) {
    s = s.replace(/(\d)[\s\u00a0\u202f\u2009]+(\d{3})\b/g, "$1$2");
  }
  s = s.replace(/\b(\d{1,3}(?:\.\d{3})+)\b/g, (m) => m.replace(/\./g, ""));

  // Eviter la répétition des montants en lettres suivis du chiffre entre parenthèses
  s = s.replace(
    new RegExp(`(${NUM_WORD_PATTERN})\\s*\\(\\s*\\d+(?:[.,]\\d+)?\\s*\\)`, "gi"),
    "$1"
  );
  s = s.replace(
    new RegExp(`(\\d+)\\s*\\(\\s*(?:${NUM_WORD_PATTERN}|[\\s-])+\\)`, "gi"),
    "$1"
  );

  s = s.replace(/(\d+)\s*(?:F[-.\s]*CFA|FCFA|francs?\s*CFA)\b/gi, (_, numStr: string) => {
    const isSingular = numStr === "1";
    return isEn
      ? `${numStr} CFA ${isSingular ? "franc" : "francs"}`
      : `${numStr} ${isSingular ? "franc CFA" : "francs CFA"}`;
  });
  s = s.replace(
    new RegExp(`(${NUM_WORD_PATTERN})\\s+(?:F[-.\\s]*CFA|FCFA|F\\.?)(?=\\s|[.,;:!?)]|$)`, "gi"),
    (_, w: string) => `${w} ${isEn ? "CFA francs" : "francs CFA"}`
  );
  s = s.replace(/(\d+)\s*(?:Frs|F)(?=\s|[.,;:!?)]|$)/gi, (_, numStr: string) => {
    const isSingular = numStr === "1";
    return `${numStr} ${isSingular ? "franc" : "francs"}`;
  });
  s = s.replace(/\b(?:F[-.\s]*CFA|FCFA)\b/gi, isEn ? "CFA francs" : "francs CFA");
  s = s.replace(/\bBJ\b/g, "B J");
  s = s.replace(/\b((?:19|20)\d{2})-(\d{1,3})\b/g, "$1 $2");
  s = s.replace(/\bn°\s*/gi, isEn ? "number " : "numéro ");
  s = s.replace(/\barts?\.\s*/gi, isEn ? "Article " : "article ");
  s = s.replace(/\bal\.\s*/gi, isEn ? "paragraph " : "alinéa ");
  s = s.replace(/\bchap\.\s*/gi, isEn ? "chapter " : "chapitre ");
  s = s.replace(/\bsect\.\s*/gi, isEn ? "section " : "section ");
  s = s.replace(/\bcf\.\s*/gi, isEn ? "see " : "confère ");
  s = s.replace(/\bex\.\s*/gi, isEn ? "example " : "exemple ");
  s = s.replace(/\betc\./gi, "et cætera");
  s = s.replace(/\bM\.\s*/g, "Monsieur ");
  s = s.replace(/\bMme\.?\s*/g, "Madame ");
  s = s.replace(/\bMe\.?\s+/g, "Maître ");
  s = s.replace(/§/g, isEn ? "section " : "paragraphe ");
  s = s.replace(/%/g, isEn ? " percent" : " pour cent");
  s = s.replace(/\bet\/ou\b/gi, isEn ? "and or" : "et ou");
  s = s.replace(/\s*[—–]\s*/g, ", ");
  s = s.replace(/\s+/g, " ");
  s = s.replace(/\.\s*\.+/g, ".");
  return s.trim();
}

export function splitSpeechChunks(text: string, maxLen = 220): string[] {
  const clean = text.trim();
  if (!clean) return [];
  const sentences = clean.split(/(?<=[.!?;])\s+/);
  const chunks: string[] = [];
  let current = "";
  for (const sent of sentences) {
    const s = sent.trim();
    if (!s) continue;
    if (!current) {
      current = s;
    } else if (current.length + 1 + s.length <= maxLen) {
      current = `${current} ${s}`;
    } else {
      chunks.push(current);
      current = s;
    }
  }
  if (current) chunks.push(current);
  return chunks;
}
