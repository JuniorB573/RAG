import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import '../models/app_models.dart';

class _ChunkEntry {
  _ChunkEntry({
    required this.loi,
    required this.article,
    required this.ctx,
    required this.text,
    required this.tokens,
  });

  final String loi;
  final String? article;
  final String ctx;
  final String text;
  final Map<String, int> tokens;

  int get length => tokens.values.fold(0, (a, b) => a + b);
}

/// Moteur RAG lexical BM25 + synonymes juridiques + résolution des renvois
/// fonctionnant 100 % hors ligne sur l'appareil Android.
class OfflineRagService {
  static const _stopwords = {
    'le', 'la', 'les', 'de', 'du', 'des', 'un', 'une', 'et', 'en', 'a', 'au',
    'aux', 'ce', 'ces', 'que', 'qui', 'quoi', 'dans', 'par', 'pour', 'sur',
    'avec', 'est', 'sont', 'il', 'elle', 'ils', 'elles', 'on', 'se', 'sa',
    'son', 'ses', 'ou', 'ne', 'pas', 'plus', 'comment', 'quel', 'quelle',
    'the', 'is', 'are', 'was', 'were', 'be', 'been', 'what', 'which', 'who',
    'whom', 'when', 'where', 'why', 'how', 'if', 'my', 'your', 'his', 'her',
    'their', 'our', 'this', 'that', 'these', 'those', 'and', 'or', 'for',
    'with', 'without', 'under', 'benin', 'law', 'code', 'article', 'about',
    'can', 'could', 'would', 'should', 'do', 'does', 'did', 'has', 'have',
    'published', 'someone',
  };

  static const _legalSynonyms = <String, String>{
    'photo': 'image photographie representation personne lieu prive',
    'photos': 'image photographie representation personne lieu prive',
    'picture': 'image photographie representation personne lieu prive',
    'pictures': 'image photographie representation personne lieu prive',
    'image': 'image photographie representation personne lieu prive',
    'video': 'image enregistrement captation transmission lieu prive',
    'filmer': 'fixer enregistrer transmettre image lieu prive consentement',
    'film': 'fixer enregistrer transmettre image lieu prive consentement',
    'publier': 'transmettre diffuser publier reseau communication electronique',
    'publish': 'transmettre diffuser publier reseau communication electronique',
    'facebook': 'reseau communication electronique systeme informatique internet',
    'whatsapp': 'communication electronique message systeme informatique',
    'reseaux': 'reseau communication electronique systeme informatique',
    'pirater': 'acces sans droit systeme informatique donnees maintien',
    'piratage': 'acces sans droit systeme informatique atteinte integrite',
    'hack': 'acces sans droit systeme informatique donnees maintien atteinte',
    'hacking': 'acces sans droit systeme informatique donnees maintien atteinte',
    'compte': 'systeme informatique donnees identification acces',
    'account': 'systeme informatique donnees identification acces',
    'email': 'courrier electronique message donnees systeme informatique',
    'harcelement': 'harceler communication electronique contraindre intimider',
    'harceler': 'harceler communication electronique contraindre intimider',
    'harassment': 'harceler communication electronique contraindre intimider',
    'cyberbullying': 'harceler communication electronique contraindre intimider',
    'injure': 'injure diffamation infraction presse communication electronique',
    'diffamation': 'diffamation injure infraction presse communication electronique',
    'defamation': 'diffamation injure infraction presse communication electronique',
    'fausse': 'fausse information nouvelle initie relaie',
    'fake': 'fausse information nouvelle initie relaie',
    'usurpation': 'usurper identite tiers donnees identification',
    'identite': 'usurper identite donnees identification tiers',
    'identity': 'usurper identite donnees identification tiers',
    'privacy': 'vie privee image consentement donnees personnelles',
    'consent': 'consentement accord image donnees personnelles',
    'supprimer': 'effacement suppression rectification donnees personnel',
    'effacer': 'effacement suppression rectification donnees personnel',
    'delete': 'effacement suppression rectification donnees personnel',
    'signature': 'signature electronique certificat qualifie ecrit',
    'mineur': 'mineur enfant jeunesse pornographique',
    'minor': 'mineur enfant jeunesse pornographique',
    'camera': 'videoprotection videosurveillance captation image donnees',
    'employeur': 'employeur responsable traitement lieu travail',
    'employer': 'employeur responsable traitement lieu travail',
    'apdp': 'autorite protection donnees caractere personnel apdp',
    'arcep': 'arcep autorite regulation communications electroniques poste',
    'penalty': 'peine amende emprisonnement sanction',
    'sanction': 'peine amende emprisonnement sanction',
  };

  final List<_ChunkEntry> _chunks = [];
  final Map<String, List<int>> _inverted = {};
  final Map<String, double> _idf = {};
  final Map<String, List<int>> _articleMap = {};
  double _avgDl = 1.0;
  bool _loaded = false;

  bool get isLoaded => _loaded;
  int get chunkCount => _chunks.length;

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    final raw = await rootBundle.loadString('assets/chunks.json');
    final list = jsonDecode(raw) as List<dynamic>;

    final df = <String, int>{};
    var totalLen = 0;

    for (var i = 0; i < list.length; i++) {
      final item = list[i] as Map<String, dynamic>;
      final meta = (item['meta'] as Map<String, dynamic>?) ?? {};
      final loi = (meta['loi'] ?? '').toString();
      final article = meta['article']?.toString();
      final ctx = (item['ctx'] ?? '').toString();
      final text = (item['text'] ?? '').toString();

      final toks = _tokenize('$ctx\n$text');
      final counts = <String, int>{};
      for (final t in toks) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
      totalLen += toks.length;

      for (final entry in counts.entries) {
        _inverted.putIfAbsent(entry.key, () => []).add(i);
        df[entry.key] = (df[entry.key] ?? 0) + 1;
      }

      if (loi.isNotEmpty && article != null && article.isNotEmpty) {
        _articleMap
            .putIfAbsent('$loi::${article.toLowerCase()}', () => [])
            .add(i);
      }

      _chunks.add(_ChunkEntry(
        loi: loi,
        article: article,
        ctx: ctx,
        text: text,
        tokens: counts,
      ));
    }

    final n = _chunks.length;
    _avgDl = n > 0 ? totalLen / n : 1.0;
    for (final entry in df.entries) {
      _idf[entry.key] = log(1.0 + (n - entry.value + 0.5) / (entry.value + 0.5));
    }
    _loaded = true;
  }

  static String _stripAccents(String s) {
    const src = 'àâäãåéèêëíìîïóòôöõúùûüýÿçñÀÂÄÃÅÉÈÊËÍÌÎÏÓÒÔÖÕÚÙÛÜÝŸÇÑ';
    const dst = 'aaaaaeeeeiiiiooooouuuuyycnaaaaaeeeeiiiiooooouuuuyycn';
    final lower = s.toLowerCase();
    final sb = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      final idx = src.indexOf(ch);
      sb.write(idx >= 0 ? dst[idx] : ch);
    }
    return sb.toString();
  }

  static String _stemFr(String token) {
    if (token.length <= 4 || int.tryParse(token) != null) return token;
    const suffixes = [
      'issements', 'issement', 'ations', 'ation', 'ements', 'ement',
      'itions', 'ition', 'ieuses', 'ieuse', 'iques', 'ique', 'ables',
      'able', 'ments', 'ment', 'ites', 'ite', 'ees', 'ee', 'ers', 'er',
      'es', 'e', 's',
    ];
    for (final suf in suffixes) {
      if (token.endsWith(suf) && token.length - suf.length >= 4) {
        return token.substring(0, token.length - suf.length);
      }
    }
    return token;
  }

  static List<String> _tokenize(String text) {
    final clean = _stripAccents(text);
    final matches = RegExp(r'[a-z0-9]+').allMatches(clean);
    final out = <String>[];
    for (final m in matches) {
      final t = m.group(0)!;
      if (t.length > 1 && !_stopwords.contains(t)) {
        out.add(_stemFr(t));
      }
    }
    return out;
  }

  static String _expandSynonyms(String query) {
    final raw = RegExp(r'[a-z0-9]+').allMatches(_stripAccents(query));
    final extras = <String>[];
    for (final m in raw) {
      final syn = _legalSynonyms[m.group(0)!];
      if (syn != null) extras.add(syn);
    }
    return extras.isEmpty ? query : '$query ${extras.join(' ')}';
  }

  Future<ChatResponsePayload> searchAndAnswer(
    String question, {
    String? lawFilter,
    String lang = 'fr',
  }) async {
    final sw = Stopwatch()..start();
    await ensureLoaded();

    final expanded = _expandSynonyms(question);
    final qTokens = _tokenize(expanded).toSet();

    final directMatch = RegExp(
      r'\b(?:article|art\.?)\s+(premier|1er|\d+(?:\s*(?:bis|ter|quater))?)',
      caseSensitive: false,
    ).firstMatch(question);
    final directArt = directMatch?.group(1)!
        .toLowerCase()
        .replaceAll(RegExp(r'premier|1er'), '1')
        .replaceAll(RegExp(r'\s+'), '');

    final scores = <int, double>{};
    final overlaps = <int, int>{};
    const k1 = 1.5;
    const b = 0.75;

    for (final t in qTokens) {
      final idf = _idf[t];
      if (idf == null) continue;
      for (final idx in _inverted[t] ?? const <int>[]) {
        final chunk = _chunks[idx];
        if (lawFilter != null && lawFilter.isNotEmpty && chunk.loi != lawFilter) {
          continue;
        }
        final f = chunk.tokens[t] ?? 0;
        final denom = f + k1 * (1.0 - b + b * chunk.length / _avgDl);
        scores[idx] = (scores[idx] ?? 0.0) + idf * f * (k1 + 1.0) / denom;
        overlaps[idx] = (overlaps[idx] ?? 0) + 1;
      }
    }

    if (directArt != null) {
      for (var i = 0; i < _chunks.length; i++) {
        final c = _chunks[i];
        if (lawFilter != null && lawFilter.isNotEmpty && c.loi != lawFilter) {
          continue;
        }
        if (c.article?.toLowerCase() == directArt) {
          scores[i] = (scores[i] ?? 0.0) + 50.0;
          overlaps[i] = (overlaps[i] ?? 0) + 3;
        }
      }
    }

    final ranked = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final bestOverlap = ranked.isNotEmpty ? (overlaps[ranked.first.key] ?? 0) : 0;
    if (ranked.isEmpty || (directArt == null && (ranked.first.value < 12.5 || bestOverlap < 2))) {
      sw.stop();
      return ChatResponsePayload(
        answer: lang == 'en'
            ? 'No matching legal provision was found in the embedded Benin legal corpus. Please rephrase your question or consult a legal professional.'
            : "Je ne trouve pas de disposition correspondante dans les textes dont je dispose. Essayez de reformuler votre question ou consultez un professionnel du droit.",
        sources: const [],
        refused: true,
        provider: 'android_offline',
        model: 'bm25-local',
        latencyS: sw.elapsedMilliseconds / 1000.0,
      );
    }

    final topIds = ranked.take(4).map((e) => e.key).toList();
    final maxScore = ranked.first.value;
    final sources = <SourceItem>[];
    final seenIds = <int>{...topIds};

    for (final e in ranked.take(4)) {
      final c = _chunks[e.key];
      sources.add(SourceItem(
        label: c.article != null ? '${c.loi}, Article ${c.article}' : c.loi,
        loi: c.loi,
        article: c.article,
        ctx: c.ctx,
        score: maxScore > 0 ? min(0.99, e.value / maxScore) : null,
        text: c.text,
        isCrossRef: false,
      ));
    }

    // Résolution automatique des renvois inter-articles (ex: "article 454")
    final refRe = RegExp(r'\barticles?\s+(\d+(?:\s*(?:bis|ter|quater))?)', caseSensitive: false);
    var addedRefs = 0;
    for (final id in topIds) {
      if (addedRefs >= 2) break;
      final c = _chunks[id];
      for (final m in refRe.allMatches(c.text)) {
        if (addedRefs >= 2) break;
        final refNum = m.group(1)!.replaceAll(RegExp(r'\s+'), '').toLowerCase();
        if (refNum == c.article?.toLowerCase()) continue;
        final targetIds = _articleMap['${c.loi}::$refNum'] ?? const <int>[];
        if (targetIds.isNotEmpty && !seenIds.contains(targetIds.first)) {
          final targetId = targetIds.first;
          seenIds.add(targetId);
          final refChunk = _chunks[targetId];
          sources.add(SourceItem(
            label: refChunk.article != null
                ? '${refChunk.loi}, Article ${refChunk.article}'
                : refChunk.loi,
            loi: refChunk.loi,
            article: refChunk.article,
            ctx: refChunk.ctx,
            text: refChunk.text,
            isCrossRef: true,
          ));
          addedRefs++;
        }
      }
    }

    final answerText = _buildExtractiveSummary(sources, lang: lang);
    sw.stop();
    return ChatResponsePayload(
      answer: answerText,
      sources: sources,
      refused: false,
      provider: 'android_offline',
      model: 'bm25-local',
      latencyS: sw.elapsedMilliseconds / 1000.0,
    );
  }

  String _buildExtractiveSummary(List<SourceItem> sources, {String lang = 'fr'}) {
    final lawBullets = <String>[];
    final sanctionBullets = <String>[];
    final sanctionRe = RegExp(
      r'(emprisonnement|r[eé]clusion|amende|francs?\s*cfa|puni|peine|d[eé]lai|jours?|mois|ans?)',
      caseSensitive: false,
    );

    for (final s in sources.take(3)) {
      final clean = s.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      final sents = clean.split(RegExp(r'(?<=[.!?])\s+')).where((x) => x.length > 20).toList();
      var excerpt = sents.isNotEmpty ? sents.first : clean;
      if (excerpt.length > 230) {
        excerpt = '${excerpt.substring(0, 229)}…';
      }
      final tag = s.isCrossRef ? (lang == 'en' ? ' (cross-ref)' : ' (renvoi)') : '';
      lawBullets.add('- **[${s.label}]**$tag : $excerpt');

      for (final sent in sents) {
        if (sanctionRe.hasMatch(sent) && sent.length <= 250 && sanctionBullets.length < 4) {
          sanctionBullets.add('- **[${s.label}]** : $sent');
        }
      }
    }

    final isEn = lang == 'en';
    final buf = StringBuffer()
      ..writeln(isEn ? '### What Benin law states (French official text)\n' : '### Ce que dit la loi\n')
      ..writeln(lawBullets.join('\n\n'));

    if (sanctionBullets.isNotEmpty) {
      buf
        ..writeln(isEn ? '\n### Penalties or timelines\n' : '\n### Sanctions ou délais prévus\n')
        ..writeln(sanctionBullets.join('\n'));
    }

    buf
      ..writeln(isEn ? '\n### Note\n' : '\n### À noter\n')
      ..writeln(
        isEn
            ? 'Tap the cited articles below or open the Law Library to read the full text.\n\n'
                '*General legal information only — does not replace professional legal advice.*'
            : 'Touchez les articles sources ci-dessous ou ouvrez la Bibliothèque des lois pour lire le texte intégral.\n\n'
                "*Information générale, qui ne remplace pas l'avis d'un professionnel du droit.*",
      );
    return buf.toString();
  }

  Future<SourceItem?> getArticle(String loi, String article) async {
    await ensureLoaded();
    final ids = _articleMap['$loi::${article.toLowerCase()}'];
    if (ids == null || ids.isEmpty) return null;
    final parts = ids.map((i) => _chunks[i]).toList();
    return SourceItem(
      label: '$loi, Article $article',
      loi: loi,
      article: article,
      ctx: parts.first.ctx,
      text: parts.map((p) => p.text).join('\n\n'),
    );
  }

  Future<List<SourceItem>> getArticlesForLaw(String loi) async {
    await ensureLoaded();
    final grouped = <String, SourceItem>{};
    for (final c in _chunks) {
      if (c.loi != loi) continue;
      final art = c.article ?? 'Extrait';
      final prev = grouped[art];
      if (prev == null) {
        grouped[art] = SourceItem(
          label: 'Article $art',
          loi: loi,
          article: art,
          ctx: c.ctx,
          text: c.text,
        );
      } else {
        grouped[art] = SourceItem(
          label: prev.label,
          loi: loi,
          article: art,
          ctx: prev.ctx,
          text: '${prev.text}\n\n${c.text}',
        );
      }
    }
    final list = grouped.values.toList();
    list.sort((a, b) {
      final na = int.tryParse((a.article ?? '').replaceAll(RegExp(r'\D'), '')) ?? 0;
      final nb = int.tryParse((b.article ?? '').replaceAll(RegExp(r'\D'), '')) ?? 0;
      if (na != nb) return na.compareTo(nb);
      return (a.article ?? '').compareTo(b.article ?? '');
    });
    return list;
  }
}
