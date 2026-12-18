import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_models.dart';
import '../services/api_service.dart';
import '../services/offline_rag_service.dart';

class ChatStreamEvent {
  const ChatStreamEvent({
    required this.type,
    this.statusMessage,
    this.token,
    this.sources,
    this.payload,
  });

  final String type; // status | sources | token | done | error
  final String? statusMessage;
  final String? token;
  final List<SourceItem>? sources;
  final ChatResponsePayload? payload;
}

class ChatRepository {
  ChatRepository({
    required ApiService api,
    required OfflineRagService offlineRag,
  })  : _api = api,
        _offlineRag = offlineRag;

  final ApiService _api;
  final OfflineRagService _offlineRag;

  Future<void> warmupOffline() => _offlineRag.ensureLoaded();
  int get offlineChunkCount => _offlineRag.chunkCount;

  Future<List<ConversationThread>> loadThreads(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('codenumbj_threads_$userId');
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = (jsonDecode(raw) as List<dynamic>)
          .map((e) => ConversationThread.fromJson(e as Map<String, dynamic>))
          .toList();
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveThreads(String userId, List<ConversationThread> threads) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = threads.length > 30 ? threads.sublist(0, 30) : threads;
    await prefs.setString(
      'codenumbj_threads_$userId',
      jsonEncode(trimmed.map((t) => t.toJson()).toList()),
    );
  }

  Future<List<SourceItem>> getArticlesForLaw(String loi) =>
      _offlineRag.getArticlesForLaw(loi);

  Stream<ChatStreamEvent> ask({
    required String question,
    required ProviderMode mode,
    String? lawFilter,
    required List<ChatMessage> history,
  }) async* {
    if (mode == ProviderMode.offline) {
      yield const ChatStreamEvent(
        type: 'status',
        statusMessage: 'Recherche 100 % hors ligne sur votre appareil…',
      );
      final payload = await _offlineRag.searchAndAnswer(question, lawFilter: lawFilter);
      yield ChatStreamEvent(type: 'sources', sources: payload.sources);
      yield ChatStreamEvent(type: 'done', payload: payload);
      return;
    }

    try {
      final apiHistory = history
          .where((m) => m.content.isNotEmpty)
          .take(8)
          .map((m) => {'role': m.role, 'content': m.content})
          .toList();

      var latestSources = <SourceItem>[];
      await for (final ev in _api.streamChat(
        question: question,
        mode: mode,
        lawFilter: lawFilter,
        history: apiHistory,
      )) {
        final type = ev['type']?.toString() ?? '';
        if (type == 'status') {
          yield ChatStreamEvent(type: 'status', statusMessage: ev['message']?.toString());
        } else if (type == 'sources') {
          latestSources = (ev['sources'] as List<dynamic>? ?? [])
              .map((s) => SourceItem.fromJson(s as Map<String, dynamic>))
              .toList();
          yield ChatStreamEvent(type: 'sources', sources: latestSources);
        } else if (type == 'token') {
          yield ChatStreamEvent(type: 'token', token: ev['text']?.toString() ?? '');
        } else if (type == 'done') {
          yield ChatStreamEvent(
            type: 'done',
            payload: ChatResponsePayload(
              answer: ev['answer']?.toString() ?? '',
              sources: latestSources,
              refused: ev['refused'] == true,
              provider: ev['provider']?.toString(),
              model: ev['model']?.toString(),
              latencyS: ev['latency_s'] is num ? (ev['latency_s'] as num).toDouble() : 0.0,
            ),
          );
          return;
        } else if (type == 'error') {
          throw Exception(ev['message']?.toString() ?? 'Erreur serveur');
        }
      }
    } catch (e) {
      if (mode == ProviderMode.online) {
        yield ChatStreamEvent(
          type: 'error',
          statusMessage: 'Serveur en ligne inaccessible ($e). Basculez en mode Auto ou Hors ligne.',
        );
        return;
      }
      // Fallback automatique sur le moteur hors ligne embarqué dans l'APK
      yield const ChatStreamEvent(
        type: 'status',
        statusMessage: 'Serveur injoignable — recherche locale embarquée…',
      );
      final payload = await _offlineRag.searchAndAnswer(question, lawFilter: lawFilter);
      yield ChatStreamEvent(type: 'sources', sources: payload.sources);
      yield ChatStreamEvent(type: 'done', payload: payload);
    }
  }

  Future<SourceItem?> getFullArticle(String loi, String article) async {
    try {
      final remote = await _api.fetchArticle(loi, article);
      if (remote != null) return remote;
    } catch (_) {}
    return _offlineRag.getArticle(loi, article);
  }
}
