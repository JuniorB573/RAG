import 'package:flutter/material.dart';

import '../../../data/models/app_models.dart';
import '../../../data/repositories/chat_repository.dart';

class ChatViewModel extends ChangeNotifier {
  ChatViewModel({required ChatRepository repository}) : _repository = repository;

  final ChatRepository _repository;

  List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => _messages;

  bool _loading = false;
  bool get loading => _loading;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  ProviderMode _mode = ProviderMode.auto;
  ProviderMode get mode => _mode;

  String? _lawFilter;
  String? get lawFilter => _lawFilter;

  String _userId = '';

  Future<void> initForUser(String userId) async {
    _userId = userId;
    await _repository.warmupOffline();
    _messages = await _repository.loadHistory(userId);
    notifyListeners();
  }

  int get offlineChunkCount => _repository.offlineChunkCount;

  void setMode(ProviderMode next) {
    _mode = next;
    notifyListeners();
  }

  void setLawFilter(String? law) {
    _lawFilter = (law == null || law.isEmpty) ? null : law;
    notifyListeners();
  }

  Future<void> clearChat() async {
    _messages = [];
    if (_userId.isNotEmpty) {
      await _repository.saveHistory(_userId, _messages);
    }
    notifyListeners();
  }

  Future<void> sendQuestion(String rawQuestion) async {
    final q = rawQuestion.trim();
    if (q.isEmpty || _loading) return;

    final userMsg = ChatMessage(
      id: 'u-${DateTime.now().millisecondsSinceEpoch}',
      role: 'user',
      content: q,
    );
    final assistantId = 'a-${DateTime.now().millisecondsSinceEpoch}';
    final placeholder = ChatMessage(id: assistantId, role: 'assistant', content: '');

    final historySnapshot = List<ChatMessage>.from(_messages);
    _messages = [..._messages, userMsg, placeholder];
    _loading = true;
    _statusMessage = 'Recherche en cours…';
    notifyListeners();

    var acc = '';
    var sourcesBuf = <SourceItem>[];

    await for (final ev in _repository.ask(
      question: q,
      mode: _mode,
      lawFilter: _lawFilter,
      history: historySnapshot,
    )) {
      if (ev.type == 'status') {
        _statusMessage = ev.statusMessage;
        notifyListeners();
      } else if (ev.type == 'sources') {
        sourcesBuf = ev.sources ?? [];
        _updateAssistant(assistantId, (m) => m.copyWith(sources: sourcesBuf));
      } else if (ev.type == 'token') {
        acc += ev.token ?? '';
        _updateAssistant(assistantId, (m) => m.copyWith(content: acc));
      } else if (ev.type == 'done' && ev.payload != null) {
        final p = ev.payload!;
        _updateAssistant(
          assistantId,
          (m) => m.copyWith(
            content: p.answer.isNotEmpty ? p.answer : acc,
            sources: p.sources.isNotEmpty ? p.sources : sourcesBuf,
            provider: p.provider,
            model: p.model,
            latencyS: p.latencyS,
            refused: p.refused,
          ),
        );
      } else if (ev.type == 'error') {
        _updateAssistant(
          assistantId,
          (m) => m.copyWith(content: '⚠️ ${ev.statusMessage ?? "Erreur"}'),
        );
      }
    }

    _loading = false;
    _statusMessage = null;
    if (_userId.isNotEmpty) {
      await _repository.saveHistory(_userId, _messages);
    }
    notifyListeners();
  }

  void _updateAssistant(String id, ChatMessage Function(ChatMessage) fn) {
    _messages = [
      for (final m in _messages) (m.id == id ? fn(m) : m),
    ];
    notifyListeners();
  }

  Future<SourceItem?> getFullArticle(String loi, String article) =>
      _repository.getFullArticle(loi, article);
}
