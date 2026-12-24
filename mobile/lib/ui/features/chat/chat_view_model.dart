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

  final Map<String, String> _threadStatus = {};
  bool get loading => _activeThreadId != null && _threadStatus.containsKey(_activeThreadId);
  bool isThreadLoading(String threadId) => _threadStatus.containsKey(threadId);

  String? get statusMessage =>
      _activeThreadId != null ? _threadStatus[_activeThreadId] : null;

  String? _lawFilter;
  String? get lawFilter => _lawFilter;

  String _userId = '';

  Future<void> initForUser(String userId) async {
    _userId = userId;
    await _repository.warmupOffline();
    _threads = await _repository.loadThreads(userId);
    _activeThreadId = null;
    _messages = [];
    _threadStatus.clear();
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
    final idx = _threads.indexWhere((t) => t.id == thread.id);
    final source = idx >= 0 ? _threads[idx].messages : thread.messages;
    _messages = List<ChatMessage>.from(source);
    notifyListeners();
  }

  Future<void> deleteThread(String id) async {
    _threadStatus.remove(id);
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

  void _sortThreads() {
    _threads.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return b.updatedAt.compareTo(a.updatedAt);
    });
  }

  void _applyThreadUpdate(
    String threadId,
    String firstQuestion,
    List<ChatMessage> Function(List<ChatMessage> current) updater, {
    bool touchTimestamp = true,
  }) {
    final idx = _threads.indexWhere((t) => t.id == threadId);
    final current = idx >= 0 ? _threads[idx].messages : const <ChatMessage>[];
    final nextMsgs = updater(current);
    final now = DateTime.now().millisecondsSinceEpoch;
    if (nextMsgs.isEmpty) {
      if (idx >= 0) {
        _threads.removeAt(idx);
      }
      if (_activeThreadId == threadId) {
        _messages = [];
        _activeThreadId = null;
      }
      return;
    }
    if (idx >= 0) {
      _threads[idx] = _threads[idx].copyWith(
        updatedAt: touchTimestamp ? now : _threads[idx].updatedAt,
        messages: List<ChatMessage>.from(nextMsgs),
      );
    } else {
      final cleanTitle = firstQuestion.length > 46
          ? '${firstQuestion.substring(0, 45)}…'
          : firstQuestion;
      _threads = [
        ConversationThread(
          id: threadId,
          title: cleanTitle,
          updatedAt: now,
          messages: List<ChatMessage>.from(nextMsgs),
        ),
        ..._threads,
      ];
    }
    if (touchTimestamp) {
      _sortThreads();
    }
    if (_activeThreadId == threadId) {
      _messages = List<ChatMessage>.from(nextMsgs);
    }
  }

  Future<void> _persistThreads() async {
    if (_userId.isNotEmpty) {
      await _repository.saveThreads(_userId, _threads);
    }
  }

  Future<void> toggleFeedback(String messageId, String value) async {
    final tid = _activeThreadId;
    _messages = [
      for (final m in _messages)
        if (m.id == messageId)
          m.feedback == value
              ? m.copyWith(clearFeedback: true)
              : m.copyWith(feedback: value)
        else
          m,
    ];
    if (tid != null && _messages.isNotEmpty) {
      _applyThreadUpdate(
        tid,
        _messages.first.content,
        (_) => List<ChatMessage>.from(_messages),
      );
      await _persistThreads();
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
    if (loading || index < 0 || index >= _messages.length) return;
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
    if ((q.isEmpty && allImages.isEmpty) || loading) return;

    final targetThreadId =
        _activeThreadId ?? 'conv-${DateTime.now().millisecondsSinceEpoch}';
    _activeThreadId = targetThreadId;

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
    final initialMsgs = [...historySnapshot, userMsg, placeholder];
    final titleHint = q.isNotEmpty
        ? q
        : (lang == 'en' ? 'Photo analysis' : 'Analyse photo');

    _threadStatus[targetThreadId] =
        lang == 'en' ? 'Analyzing legal texts…' : 'Analyse des textes…';
    _applyThreadUpdate(targetThreadId, titleHint, (_) => initialMsgs);
    notifyListeners();

    var acc = '';
    var sourcesBuf = <SourceItem>[];
    var aborted = false;
    var receivedDone = false;
    var wasViewingTargetOnAbort = false;

    void cleanUpAborted() {
      wasViewingTargetOnAbort = _activeThreadId == targetThreadId;
      _applyThreadUpdate(targetThreadId, titleHint, (curr) {
        if (acc.isEmpty) {
          return curr
              .where((m) => m.id != assistantId && m.id != userMsg.id)
              .toList();
        }
        return [
          for (final m in curr)
            m.id == assistantId
                ? m.copyWith(content: acc, sources: sourcesBuf)
                : m,
        ];
      });
    }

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
        _threadStatus[targetThreadId] =
            lang == 'en' ? 'Drafting explanation…' : 'Rédaction de la réponse…';
        notifyListeners();
      } else if (ev.type == 'sources') {
        sourcesBuf = ev.sources ?? [];
        _updateThreadAssistant(
          targetThreadId,
          assistantId,
          (m) => m.copyWith(sources: sourcesBuf),
        );
      } else if (ev.type == 'token') {
        acc += ev.token ?? '';
        _updateThreadAssistant(
          targetThreadId,
          assistantId,
          (m) => m.copyWith(content: acc),
        );
      } else if (ev.type == 'done' && ev.payload != null) {
        receivedDone = true;
        final p = ev.payload!;
        _updateThreadAssistant(
          targetThreadId,
          assistantId,
          (m) => m.copyWith(
            content: p.answer.isNotEmpty ? p.answer : acc,
            sources: p.sources.isNotEmpty ? p.sources : sourcesBuf,
            refused: p.refused,
            createdAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      } else if (ev.type == 'cancelled') {
        receivedDone = true;
        aborted = true;
        cleanUpAborted();
      }
    }

    if (!receivedDone) {
      aborted = true;
      cleanUpAborted();
    }

    _threadStatus.remove(targetThreadId);
    if (aborted) {
      onNetworkFailure?.call();
      if (acc.isEmpty && wasViewingTargetOnAbort) {
        onAbortedRestore?.call();
      }
    }
    await _persistThreads();
    notifyListeners();
  }

  void _updateThreadAssistant(
    String threadId,
    String msgId,
    ChatMessage Function(ChatMessage) fn,
  ) {
    final idx = _threads.indexWhere((t) => t.id == threadId);
    if (idx >= 0) {
      final updatedMsgs = [
        for (final m in _threads[idx].messages) (m.id == msgId ? fn(m) : m),
      ];
      _threads[idx] = _threads[idx].copyWith(messages: updatedMsgs);
      if (_activeThreadId == threadId) {
        _messages = List<ChatMessage>.from(updatedMsgs);
      }
    } else if (_activeThreadId == threadId) {
      _messages = [
        for (final m in _messages) (m.id == msgId ? fn(m) : m),
      ];
    }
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
