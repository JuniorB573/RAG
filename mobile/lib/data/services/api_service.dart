import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_models.dart';

/// Client HTTP/SSE vers le backend FastAPI CodeNum BJ.
class ApiService {
  ApiService({String baseUrl = 'https://codenum-bj-api-production.up.railway.app'})
      : _baseUrl = baseUrl;

  String _baseUrl;
  String get baseUrl => _baseUrl;

  void setBaseUrl(String url) {
    _baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
  }

  Future<bool> isReachable() async {
    try {
      final resp = await http
          .get(Uri.parse('$_baseUrl/api/health'))
          .timeout(const Duration(seconds: 2));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<AuthSession> register({
    required String email,
    required String password,
    required String nom,
    required String prenom,
    required String dateNaissance,
    String lang = 'fr',
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/auth/register'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'password': password,
            'nom': nom,
            'prenom': prenom,
            'date_naissance': dateNaissance,
            'lang': lang,
          }),
        )
        .timeout(const Duration(seconds: 6));
    final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(data['detail'] ?? "Erreur lors de l'inscription.");
    }
    return AuthSession.fromJson(data);
  }

  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/auth/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email, 'password': password}),
        )
        .timeout(const Duration(seconds: 6));
    final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(data['detail'] ?? 'Email ou mot de passe incorrect.');
    }
    return AuthSession.fromJson(data);
  }

  Future<AuthSession> googleLogin({
    required String idToken,
    String? nom,
    String? prenom,
    String? dateNaissance,
    String lang = 'fr',
  }) async {
    final resp = await http
        .post(
          Uri.parse('$_baseUrl/api/auth/google'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'id_token': idToken,
            'nom': ?nom,
            'prenom': ?prenom,
            'date_naissance': ?dateNaissance,
            'lang': lang,
          }),
        )
        .timeout(const Duration(seconds: 8));
    final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(data['detail'] ?? 'Connexion Google refusée.');
    }
    return AuthSession.fromJson(data);
  }

  Future<UserProfile> updateProfile({
    required String token,
    required String nom,
    required String prenom,
    required String dateNaissance,
    String? lang,
  }) async {
    final resp = await http
        .put(
          Uri.parse('$_baseUrl/api/auth/profile'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'nom': nom,
            'prenom': prenom,
            'date_naissance': dateNaissance,
            'lang': ?lang,
          }),
        )
        .timeout(const Duration(seconds: 6));
    final data = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    if (resp.statusCode != 200) {
      throw Exception(data['detail'] ?? 'Mise à jour impossible.');
    }
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  Stream<Map<String, dynamic>> streamChat({
    required String question,
    required ProviderMode mode,
    String? lawFilter,
    String lang = 'fr',
    String? imageBase64,
    String? imageMime,
    List<String> imagesBase64 = const [],
    required List<Map<String, String>> history,
  }) async* {
    final client = http.Client();
    try {
      final req = http.Request('POST', Uri.parse('$_baseUrl/api/chat/stream'));
      req.headers['Content-Type'] = 'application/json';
      final allImgs = imagesBase64.isNotEmpty
          ? imagesBase64
          : (imageBase64 != null && imageBase64.isNotEmpty ? [imageBase64] : const <String>[]);
      req.body = jsonEncode({
        'question': question,
        'provider_mode': mode.name,
        'law_filter': lawFilter,
        'lang': lang,
        if (allImgs.isNotEmpty) 'image_base64': allImgs.first,
        if (allImgs.isNotEmpty) 'image_mime': imageMime ?? 'image/jpeg',
        if (allImgs.isNotEmpty)
          'images': [
            for (final b64 in allImgs.take(10))
              {'base64': b64, 'mime': imageMime ?? 'image/jpeg'},
          ],
        'history': history,
      });

      final streamed = await client.send(req).timeout(const Duration(seconds: 15));
      if (streamed.statusCode != 200) {
        throw Exception('HTTP ${streamed.statusCode}');
      }

      var buffer = '';
      await for (final chunk in streamed.stream.transform(utf8.decoder)) {
        buffer += chunk;
        final parts = buffer.split('\n\n');
        buffer = parts.removeLast();
        for (final block in parts) {
          final dataLine = block
              .split('\n')
              .firstWhere((l) => l.startsWith('data: '), orElse: () => '');
          if (dataLine.isEmpty) continue;
          yield jsonDecode(dataLine.substring(6)) as Map<String, dynamic>;
        }
      }
    } finally {
      client.close();
    }
  }

  Future<SourceItem?> fetchArticle(String loi, String article) async {
    final resp = await http
        .get(Uri.parse('$_baseUrl/api/articles/${Uri.encodeComponent(loi)}/${Uri.encodeComponent(article)}'))
        .timeout(const Duration(seconds: 4));
    if (resp.statusCode != 200) return null;
    final d = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
    return SourceItem(
      label: '${d['loi']}, Article ${d['article']}',
      loi: d['loi'].toString(),
      article: d['article'].toString(),
      ctx: (d['ctx'] ?? '').toString(),
      text: (d['text'] ?? '').toString(),
    );
  }

  static const _webOrigin = 'https://codenum-bj.vercel.app';

  Future<String> createShareLink({
    required String title,
    required String lang,
    required String authorName,
    required List<ChatMessage> messages,
  }) async {
    final compactApi = [
      for (final m in messages.take(60))
        if (m.content.trim().isNotEmpty)
          {
            'id': m.id,
            'role': m.role,
            'content': m.content,
            if (m.sources.isNotEmpty)
              'sources': [
                for (final s in m.sources.take(8)) s.toJson(),
              ],
            if (m.refused) 'refused': true,
          },
    ];

    try {
      final resp = await http
          .post(
            Uri.parse('$_baseUrl/api/share'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'title': title,
              'lang': lang,
              'author_name': authorName,
              'messages': compactApi,
            }),
          )
          .timeout(const Duration(seconds: 6));
      if (resp.statusCode == 200) {
        final d = jsonDecode(utf8.decode(resp.bodyBytes)) as Map<String, dynamic>;
        final id = (d['share_id'] ?? '').toString().trim();
        if (id.isNotEmpty) {
          return '$_webOrigin/s/${Uri.encodeComponent(id)}';
        }
      }
    } catch (_) {}

    final payload = {
      't': title,
      'l': lang == 'en' ? 'en' : 'fr',
      'a': authorName,
      'c': DateTime.now().toUtc().toIso8601String(),
      'm': [
        for (final m in messages.take(20))
          if (m.content.trim().isNotEmpty)
            {
              'i': m.id,
              'r': m.role,
              'c': m.content.length > 1000 ? m.content.substring(0, 1000) : m.content,
              if (m.sources.isNotEmpty)
                's': [
                  for (final s in m.sources.take(3))
                    {
                      'label': s.label,
                      'loi': s.loi,
                      'article': s.article,
                      'text': '',
                    },
                ],
            },
      ],
    };
    final encoded = base64UrlEncode(utf8.encode(jsonEncode(payload))).replaceAll('=', '');
    return '$_webOrigin/s/local?d=$encoded';
  }
}
