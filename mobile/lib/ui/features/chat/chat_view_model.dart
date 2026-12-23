import 'package:flutter/material.dart';

import '../../../data/models/app_models.dart';
import '../../../data/repositories/chat_repository.dart';

class ChatViewModel extends ChangeNotifier {
  ChatViewModel({required ChatRepository repository}) : _repository = repository;

  final ChatRepository _repository;

  List<ConversationThread> _threads = [];
  List<ConversationThread> get threads => _threads;

  String? _activeThreadId;
  String? get activeThreadId => _activeThreadId;

  List<ChatMessage> _messages = [];
  List<ChatMessage> get messages => _messages;

  bool _loading = false;
  bool get loading => _loading;

  String? _statusMessage;
  String? get statusMessage => _statusMessage;

  String? _lawFilter;
  String? get lawFilter => _lawFilter;

  String _userId = '';

  Future<void> initForUser(String userId) async {
    _userId = userId;
    await _repository.warmupOffline();
    _threads = await _repository.loadThreads(userId);
    _activeThreadId = null;
    _messages = [];
    notifyListeners();
  }

  void setLawFilter(String? law) {
    _lawFilter = (law == null || law.isEmpty) ? null : law;
    notifyListeners();
  }

  void startNewChat() {
    _activeThreadId = null;
    _messages = [];
    notifyListeners();
  }

  void openThread(ConversationThread thread) {
    _activeThreadId = thread.id;
    _messages = List<ChatMessage>.from(thread.messages);
    notifyListeners();
  }

  Future<void> deleteThread(String id) async {
    _threads = _threads.where((t) => t.id != id).toList();
    if (_activeThreadId == id) {
      _activeThreadId = null;
      _messages = [];
    }
    if (_userId.isNotEmpty) {
      await _repository.saveThreads(_userId, _threads);
    }
    notifyListeners();
  }

  Future<void> renameThread(String id, String newTitle) async {
    final clean = newTitle.trim();
    if (clean.isEmpty) return;
    _threads = [
      for (final t in _threads)
        if (t.id == id) t.copyWith(title: clean) else t,
    ];
    if (_userId.isNotEmpty) {
      await _repository.saveThreads(_userId, _threads);
    }
    notifyListeners();
  }

  Future<void> togglePinThread(String id) async {
    _threads = [
      for (final t in _threads)
        if (t.id == id) t.copyWith(pinned: !t.pinned) else t,
    ];
    _threads.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    if (_userId.isNotEmpty) {
      await _repository.saveThreads(_userId, _threads);
    }
    notifyListeners();
  }

  Future<void> _syncActiveThread(String firstQuestion) async {
    final tid = _activeThreadId;
    if (tid == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final idx = _threads.indexWhere((t) => t.id == tid);
    if (idx >= 0) {
      _threads[idx] = _threads[idx].copyWith(
        updatedAt: now,
        messages: List<ChatMessage>.from(_messages),
      );
    } else {
      final cleanTitle = firstQuestion.length > 46
          ? '${firstQuestion.substring(0, 45)}…'
          : firstQuestion;
      _threads = [
        ConversationThread(
          id: tid,
          title: cleanTitle,
          updatedAt: now,
          messages: List<ChatMessage>.from(_messages),
        ),
        ..._threads,
      ];
    }
    _threads.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
    if (_userId.isNotEmpty) {
      await _repository.saveThreads(_userId, _threads);
    }
  }

  Future<void> toggleFeedback(String messageId, String value) async {
    _messages = [
      for (final m in _messages)
        if (m.id == messageId)
          m.feedback == value
              ? m.copyWith(clearFeedback: true)
              : m.copyWith(feedback: value)
        else
          m,
    ];
    if (_messages.isNotEmpty) {
      await _syncActiveThread(_messages.first.content);
    }
    notifyListeners();
  }

  Future<void> retryTurnAt(
    int index, {
    String? overrideContent,
    String lang = 'fr',
    VoidCallback? onNetworkFailure,
    VoidCallback? onAbortedRestore,
  }) async {
    if (_loading || index < 0 || index >= _messages.length) return;
    var userIdx = index;
    if (_messages[userIdx].role == 'assistant') {
      userIdx -= 1;
      while (userIdx >= 0 && _messages[userIdx].role != 'user') {
        userIdx -= 1;
      }
    }
    if (userIdx < 0 || userIdx >= _messages.length) return;
    final userMsg = _messages[userIdx];
    final promptText = (overrideContent ?? userMsg.content).trim();
    final imgs = userMsg.allImages;
    if (promptText.isEmpty && imgs.isEmpty) return;

    final baseMessages = _messages.sublist(0, userIdx);
    await sendQuestion(
      promptText,
      lang: lang,
      imagesBase64: imgs,
      baseMessages: baseMessages,
      onNetworkFailure: onNetworkFailure,
      onAbortedRestore: onAbortedRestore,
    );
  }

  Future<void> sendQuestion(
    String rawQuestion, {
    String lang = 'fr',
    String? imageBase64,
    String? imageMime,
    List<String> imagesBase64 = const [],
    List<ChatMessage>? baseMessages,
    VoidCallback? onNetworkFailure,
    VoidCallback? onAbortedRestore,
  }) async {
    final q = rawQuestion.trim();
    final allImages = imagesBase64.isNotEmpty
        ? imagesBase64.take(10).toList()
        : (imageBase64 != null && imageBase64.isNotEmpty ? [imageBase64] : const <String>[]);
    if ((q.isEmpty && allImages.isEmpty) || _loading) return;

    _activeThreadId ??= 'conv-${DateTime.now().millisecondsSinceEpoch}';

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final userMsg = ChatMessage(
      id: 'u-$nowMs',
      role: 'user',
      content: q,
      createdAt: nowMs,
      imageBase64: allImages.isNotEmpty ? allImages.first : null,
      images: allImages,
    );
    final assistantId = 'a-${nowMs + 1}';
    final placeholder = ChatMessage(
      id: assistantId,
      role: 'assistant',
      content: '',
      createdAt: nowMs + 1,
    );

    final historySnapshot = List<ChatMessage>.from(baseMessages ?? _messages);
    _messages = [...historySnapshot, userMsg, placeholder];
    _loading = true;
    _statusMessage = lang == 'en' ? 'Analyzing legal texts…' : 'Analyse des textes…';
    notifyListeners();

    var acc = '';
    var sourcesBuf = <SourceItem>[];
    var aborted = false;

    await for (final ev in _repository.ask(
      question: q,
      mode: ProviderMode.online,
      lawFilter: _lawFilter,
      lang: lang,
      imageBase64: allImages.isNotEmpty ? allImages.first : null,
      imageMime: imageMime ?? (allImages.isNotEmpty ? 'image/jpeg' : null),
      imagesBase64: allImages,
      history: historySnapshot,
    )) {
      if (ev.type == 'status') {
        _statusMessage = lang == 'en' ? 'Drafting explanation…' : 'Rédaction de la réponse…';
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
            refused: p.refused,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      } else if (ev.type == 'cancelled') {
        aborted = true;
        if (acc.isEmpty) {
          _messages = _messages
              .where((m) => m.id != assistantId && m.id != userMsg.id)
              .toList();
          if (_messages.isEmpty && historySnapshot.isEmpty) {
            _activeThreadId = null;
          }
        } else {
          _messages = _messages.where((m) => m.id != assistantId).toList();
        }
      }
    }

    _loading = false;
    _statusMessage = null;
    if (aborted) {
      onNetworkFailure?.call();
      if (acc.isEmpty) {
        onAbortedRestore?.call();
      }
    }
    if (_messages.isNotEmpty) {
      await _syncActiveThread(q);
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

  Future<List<SourceItem>> getArticlesForLaw(String loi) =>
      _repository.getArticlesForLaw(loi);

  Future<String> createShareLink({
    required String title,
    required String lang,
    required String authorName,
    required List<ChatMessage> messages,
  }) =>
      _repository.createShareLink(
        title: title,
        lang: lang,
        authorName: authorName,
        messages: messages,
      );
}
