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

  final String type; // status | sources | token | done | cancelled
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
      list.sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.updatedAt.compareTo(a.updatedAt);
      });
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
    String lang = 'fr',
    String? imageBase64,
    String? imageMime,
    List<String> imagesBase64 = const [],
    required List<ChatMessage> history,
  }) async* {
    try {
      final nonEmpty = history
          .where((m) => m.content.isNotEmpty)
          .map((m) => {'role': m.role, 'content': m.content})
          .toList();
      final apiHistory =
          nonEmpty.length > 8 ? nonEmpty.sublist(nonEmpty.length - 8) : nonEmpty;

      var latestSources = <SourceItem>[];
      var finished = false;
      await for (final ev in _api.streamChat(
        question: question,
        mode: ProviderMode.online,
        lawFilter: lawFilter,
        lang: lang,
        imageBase64: imageBase64,
        imageMime: imageMime,
        imagesBase64: imagesBase64,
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
          finished = true;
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
          finished = true;
          yield const ChatStreamEvent(type: 'cancelled');
          return;
        }
      }
      if (!finished) {
        yield const ChatStreamEvent(type: 'cancelled');
      }
    } catch (_) {
      yield const ChatStreamEvent(type: 'cancelled');
    }
  }

  Future<SourceItem?> getFullArticle(String loi, String article) async {
    try {
      final remote = await _api.fetchArticle(loi, article);
      if (remote != null) return remote;
    } catch (_) {}
    return _offlineRag.getArticle(loi, article);
  }

  Future<String> createShareLink({
    required String title,
    required String lang,
    required String authorName,
    required List<ChatMessage> messages,
  }) =>
      _api.createShareLink(
        title: title,
        lang: lang,
        authorName: authorName,
        messages: messages,
      );
}
