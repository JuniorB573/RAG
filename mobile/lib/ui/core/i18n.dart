class AppStrings {
  const AppStrings._(this.isEn);

  final bool isEn;

  factory AppStrings.of(String lang) => AppStrings._(lang == 'en');

  String get subtitle =>
      isEn ? 'Benin Legal AI Assistant' : 'Assistant juridique du Bénin';
  String get online => isEn ? 'Online' : 'En ligne';
  String get offline => isEn ? 'Offline' : 'Hors ligne';
  String get languageLabel => isEn ? 'Languages' : 'Langues';

  String get login => isEn ? 'Sign in' : 'Connexion';
  String get register => isEn ? 'Register' : 'Inscription';
  String get lastName => isEn ? 'Last name' : 'Nom';
  String get firstName => isEn ? 'First name' : 'Prénom';
  String get birthDate => isEn ? 'Date of birth' : 'Date de naissance';
  String get email => isEn ? 'Email address' : 'Adresse email';
  String get password => isEn ? 'Password' : 'Mot de passe';
  String get confirmPassword =>
      isEn ? 'Confirm password' : 'Confirmer le mot de passe';
  String get passwordMismatch => isEn
      ? 'Passwords do not match'
      : 'Les mots de passe ne correspondent pas';
  String get showPassword => isEn ? 'Show' : 'Afficher';
  String get hidePassword => isEn ? 'Hide' : 'Masquer';
  String get requiredField => isEn ? 'Required' : 'Obligatoire';
  String get requiredDate => isEn ? 'Date required' : 'Date requise';
  String get invalidEmail => isEn ? 'Invalid email' : 'Email invalide';
  String get minChars => isEn ? 'Minimum 6 characters' : '6 caractères minimum';
  String get signInBtn => isEn ? 'Sign in' : 'Se connecter';
  String get createAccountBtn => isEn ? 'Create my account' : 'Créer mon compte';
  String get continueBtn => isEn ? 'Continue' : 'Continuer';
  String get orLabel => isEn ? 'or' : 'ou';
  String get googleContinue =>
      isEn ? 'Continue with Google' : 'Continuer avec Google';
  String get authDisclaimer => isEn
      ? 'General legal information on Benin digital law.'
      : 'Information juridique générale sur le droit du numérique au Bénin.';
  String googleConnectedHint(String mail) => isEn
      ? 'Google account connected ($mail). Complete your profile to continue:'
      : 'Compte Google connecté ($mail). Complétez vos informations pour continuer :';

  String get newChat => isEn ? 'New chat' : 'Nouvelle discussion';
  String get lawLibrary => isEn ? 'Law library' : 'Bibliothèque des lois';
  String get recents => isEn ? 'RECENTS' : 'RÉCENTS';
  String get noThreads =>
      isEn ? 'No saved conversations' : 'Aucune discussion enregistrée';
  String get rename => isEn ? 'Rename' : 'Renommer';
  String get exportPdf => isEn ? 'Export PDF' : 'Exporter en PDF';
  String get pin => isEn ? 'Pin' : 'Épingler';
  String get unpin => isEn ? 'Unpin' : 'Désépingler';
  String get deleteChat => isEn ? 'Delete' : 'Supprimer';
  String get renameTitle =>
      isEn ? 'Rename conversation' : 'Renommer la discussion';
  String get renameHint =>
      isEn ? 'Conversation title' : 'Nom de la discussion';
  String get themeTooltip => isEn ? 'Theme' : 'Thème';

  String welcomeTitle(String prenom) => isEn
      ? 'Hello $prenom,\nhow can I help you?'
      : 'Bonjour $prenom,\ncomment puis-je vous aider ?';
  String get welcomeSubtitle => isEn
      ? 'Ask your question about Benin Digital Law or Criminal Law.'
      : 'Posez votre question sur le droit du numérique ou le Code pénal du Bénin.';
  String get inputHint =>
      isEn ? 'Ask CodeNum BJ a question…' : 'Posez votre question à CodeNum BJ…';
  String get offlineInputHint => isEn
      ? 'Offline — connection required to send'
      : 'Hors ligne — connexion requise pour envoyer';
  String get allLaws => isEn
      ? 'All laws (2017-20, 2020-35, Penal Code)'
      : 'Toutes les lois (2017-20, 2020-35, Code pénal)';
  String get law2017 => isEn
      ? 'Law 2017-20 · Digital Code'
      : 'Loi 2017-20 · Code du numérique';
  String get law2020 => isEn
      ? 'Law 2020-35 · Digital Code Amendment'
      : 'Loi 2020-35 · Modification Code du numérique';
  String get law2018 =>
      isEn ? 'Law 2018-16 · Penal Code' : 'Loi 2018-16 · Code pénal';
  String get footerDisclaimer => isEn
      ? 'General information only — does not replace professional legal advice.'
      : 'Information générale uniquement — ne remplace pas un professionnel du droit.';

  String get crossRefTag => isEn ? 'cross-ref' : 'renvoi';
  String get listen => isEn ? 'Listen' : 'Écouter';
  String get stopListen => isEn ? 'Stop' : 'Arrêter';
  String get copyMessage => isEn ? 'Copy' : 'Copier';
  String get copiedMessage => isEn ? 'Copied!' : 'Copié !';
  String get retryMessage => isEn ? 'Retry' : 'Réessayer';
  String get editMessage => isEn ? 'Edit' : 'Modifier';
  String get likeResponse => isEn ? 'Helpful' : 'Utile';
  String get dislikeResponse => isEn ? 'Not helpful' : 'Pas utile';
  String get justNow => isEn ? 'Just now' : "À l'instant";
  String get yesterday => isEn ? 'Yesterday' : 'Hier';
  String get cancel => isEn ? 'Cancel' : 'Annuler';
  String get send => isEn ? 'Send' : 'Envoyer';
  String get dictate => isEn ? 'Voice dictation' : 'Dictée vocale';
  String get stopDictate => isEn ? 'Stop dictation' : 'Arrêter la dictée';
String get shareChat => isEn ? 'Share' : 'Partager';
  String get shareTitle => isEn ? 'Share conversation' : 'Partager la discussion';
  String get shareDesc => isEn
      ? 'Recipients can read this conversation in read-only mode or create a copy to continue.'
      : 'Le destinataire pourra lire cette discussion en lecture seule ou en créer une copie pour la continuer.';
  String get copyLink => isEn ? 'Copy link' : 'Copier le lien';
  String get linkCopied => isEn ? 'Link copied!' : 'Lien copié !';
  String get shareVia => isEn ? 'Share via…' : 'Partager via…';
  String get shareUnavailable => isEn
      ? 'Short share link unavailable right now. Please use Export PDF.'
      : 'Lien de partage court indisponible pour le moment. Utilisez Exporter en PDF.';
  String get shareOfflineErr => isEn
      ? 'Internet connection required to share a conversation.'
      : 'Connexion Internet requise pour partager une discussion.';
  String get shareGenerating =>
      isEn ? 'Creating share link…' : 'Création du lien de partage…';
  String get photoSourceTitle => isEn ? 'Add a photo' : 'Ajouter une photo';
  String get takePhoto => isEn ? 'Take a photo' : 'Prendre une photo';
  String get importPhoto => isEn ? 'Import a photo' : 'Importer une photo';
  String get removePhoto => isEn ? 'Remove photo' : 'Retirer la photo';
  String get rotatePhoto => isEn ? 'Rotate' : 'Pivoter';
  String maxPhotosHint(int count) =>
      isEn ? '$count/10 photos max' : '$count/10 photos max';
  String get photoDefaultPrompt => isEn
      ? 'Analyze this photo under Benin digital law and the Penal Code.'
      : 'Analyse cette photo selon le droit du numérique et le Code pénal du Bénin.';
  String get micUnavailable => isEn
      ? 'Speech recognition unavailable on this device.'
      : 'Reconnaissance vocale indisponible sur cet appareil.';

  String get myProfile => isEn ? 'My profile' : 'Mon profil';
  String get settings => isEn ? 'Settings' : 'Paramètres';
  String get logout => isEn ? 'Sign out' : 'Se déconnecter';
  String get close => isEn ? 'Close' : 'Fermer';
  String get save => isEn ? 'Save' : 'Enregistrer';
  String get explainBtn => isEn ? 'Explain' : 'Expliquer';
  String searchHint(String badge) => isEn
      ? 'Search an article or keyword ($badge)…'
      : 'Rechercher un article ou mot-clé ($badge)…';
  String articlesShown(int shown, int total) => isEn
      ? '$shown article(s) out of $total'
      : '$shown article(s) sur $total';

  List<String> get suggestions => isEn
      ? const [
          'My photo was posted on Facebook without my consent',
          'Penalty for cyber harassment by electronic message',
          'Hacking an email account or computer system',
          'What does Law No. 2020-35 change for APDP and ARCEP?',
        ]
      : const [
          'Ma photo a été publiée sur Facebook sans mon accord',
          'Sanction du harcèlement par message électronique',
          "Piratage d'un compte email ou système informatique",
          "Que change la loi n° 2020-35 pour l'APDP et l'ARCEP ?",
        ];
}

String stripMarkdownForDisplay(String md) {
  return md
      .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
      .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\*([^*]+)\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]'), (m) => m.group(1) ?? '')
      .replaceAll(RegExp(r'^\s*[-*•]\s+', multiLine: true), '')
      .trim();
}

const _numWordPattern =
    r'(?:z[eé]ro|un|une|deux|trois|quatre|cinq|six|sept|huit|neuf|dix|onze|douze|treize|quatorze|quinze|seize|vingt|trente|quarante|cinquante|soixante|cent|cents|mille|millions?|milliards?|premier|premi[eè]re|second|seconde|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|hundred|thousands?|millions?|billions?)';

String stripMarkdownForSpeech(String md, {String lang = 'fr'}) {
  final isEn = lang == 'en';
  final lines = md
      .replaceAll(RegExp(r'^#{1,6}\s+', multiLine: true), '')
      .replaceAll(RegExp(r'https?://\S+'), '')
      .replaceAllMapped(RegExp(r'\*\*([^*]+)\*\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\*([^*]+)\*'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]\([^)]+\)'), (m) => m.group(1) ?? '')
      .replaceAllMapped(RegExp(r'\[([^\]]+)\]'), (m) => m.group(1) ?? '')
      .replaceAll(RegExp(r'^\s*\|.*\|\s*$', multiLine: true), '')
      .replaceAll(RegExp(r'^\s*[-*•]+\s+', multiLine: true), '')
      .split('\n');

  final joined = <String>[];
  for (final raw in lines) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final hasEndPunct = RegExp(r'[.!?:;,]$').hasMatch(line);
    joined.add(hasEndPunct ? line : '$line.');
  }
  var s = joined.join(' ');

  // Regrouper les milliers (ex: 1 500 000 ou 1.500.000 -> 1500000)
  for (var i = 0; i < 3; i++) {
    s = s.replaceAllMapped(
      RegExp(r'(\d)[\s\u00a0\u202f\u2009]+(\d{3})\b'),
      (m) => '${m.group(1)}${m.group(2)}',
    );
  }
  s = s.replaceAllMapped(
    RegExp(r'\b(\d{1,3}(?:\.\d{3})+)\b'),
    (m) => (m.group(1) ?? '').replaceAll('.', ''),
  );

  // Supprimer les doublons entre lettres et chiffres entre parenthèses :
  // ex: "cinq cent mille (500000) francs CFA" -> "cinq cent mille francs CFA"
  // ex: "trois (3) ans" -> "trois ans"
  s = s.replaceAllMapped(
    RegExp('($_numWordPattern)\\s*\\(\\s*\\d+(?:[.,]\\d+)?\\s*\\)', caseSensitive: false),
    (m) => m.group(1) ?? '',
  );
  // Cas inverse : "500000 (cinq cent mille)" -> "500000"
  s = s.replaceAllMapped(
    RegExp('(\\d+)\\s*\\(\\s*(?:$_numWordPattern|[\\s-])+\\)', caseSensitive: false),
    (m) => m.group(1) ?? '',
  );

  // Montants en francs CFA / F CFA / F.CFA / Frs / F -> "franc" ou "francs" (jamais "f")
  s = s.replaceAllMapped(
    RegExp(r'(\d+)\s*(?:F[-.\s]*CFA|FCFA|francs?\s*CFA)\b', caseSensitive: false),
    (m) {
      final numStr = m.group(1) ?? '';
      final isSingular = numStr == '1';
      return isEn
          ? '$numStr CFA ${isSingular ? 'franc' : 'francs'}'
          : '$numStr ${isSingular ? 'franc CFA' : 'francs CFA'}';
    },
  );
  s = s.replaceAllMapped(
    RegExp('($_numWordPattern)\\s+(?:F[-.\\s]*CFA|FCFA|F\\.?)(?=\\s|[.,;:!?)]|\$)', caseSensitive: false),
    (m) => '${m.group(1)} ${isEn ? 'CFA francs' : 'francs CFA'}',
  );
  s = s.replaceAllMapped(
    RegExp(r'(\d+)\s*(?:Frs|F)(?=\s|[.,;:!?)]|$)', caseSensitive: false),
    (m) {
      final numStr = m.group(1) ?? '';
      final isSingular = numStr == '1';
      return '$numStr ${isSingular ? 'franc' : 'francs'}';
    },
  );
  s = s.replaceAll(
    RegExp(r'\b(?:F[-.\s]*CFA|FCFA)\b', caseSensitive: false),
    isEn ? 'CFA francs' : 'francs CFA',
  );

  // Sigles & abréviations juridiques pour une diction professionnelle
  s = s.replaceAll(RegExp(r'\bBJ\b'), 'B J');
  s = s.replaceAllMapped(
    RegExp(r'\b((?:19|20)\d{2})-(\d{1,3})\b'),
    (m) => '${m.group(1)} ${m.group(2)}',
  );
  s = s.replaceAll(RegExp(r'\bn°\s*', caseSensitive: false), isEn ? 'number ' : 'numéro ');
  s = s.replaceAll(RegExp(r'\barts?\.\s*', caseSensitive: false), isEn ? 'Article ' : 'article ');
  s = s.replaceAll(RegExp(r'\bal\.\s*', caseSensitive: false), isEn ? 'paragraph ' : 'alinéa ');
  s = s.replaceAll(RegExp(r'\bchap\.\s*', caseSensitive: false), isEn ? 'chapter ' : 'chapitre ');
  s = s.replaceAll(RegExp(r'\bsect\.\s*', caseSensitive: false), isEn ? 'section ' : 'section ');
  s = s.replaceAll(RegExp(r'\bcf\.\s*', caseSensitive: false), isEn ? 'see ' : 'confère ');
  s = s.replaceAll(RegExp(r'\bex\.\s*', caseSensitive: false), isEn ? 'example ' : 'exemple ');
  s = s.replaceAll(RegExp(r'\betc\.', caseSensitive: false), 'et cætera');
  s = s.replaceAll(RegExp(r'\bM\.\s*'), 'Monsieur ');
  s = s.replaceAll(RegExp(r'\bMme\.?\s*'), 'Madame ');
  s = s.replaceAll(RegExp(r'\bMe\.?\s+'), 'Maître ');
  s = s.replaceAll('§', isEn ? 'section ' : 'paragraphe ');
  s = s.replaceAll('%', isEn ? ' percent' : ' pour cent');
  s = s.replaceAll(RegExp(r'\bet/ou\b', caseSensitive: false), isEn ? 'and or' : 'et ou');
  s = s.replaceAll(RegExp(r'\s*[—–]\s*'), ', ');
  s = s.replaceAll(RegExp(r'\s+'), ' ');
  s = s.replaceAll(RegExp(r'\.\s*\.+'), '.');

  return s.trim();
}

List<String> splitSpeechChunks(String text, {int maxLen = 220}) {
  final clean = text.trim();
  if (clean.isEmpty) return const [];
  final sentences = clean.split(RegExp(r'(?<=[.!?;])\s+'));
  final chunks = <String>[];
  var current = '';
  for (final sent in sentences) {
    final s = sent.trim();
    if (s.isEmpty) continue;
    if (current.isEmpty) {
      current = s;
    } else if (current.length + 1 + s.length <= maxLen) {
      current = '$current $s';
    } else {
      chunks.add(current);
      current = s;
    }
  }
  if (current.isNotEmpty) chunks.add(current);
  return chunks;
}
