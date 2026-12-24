import 'dart:async';

import 'package:codenum_bj/data/models/app_models.dart';
import 'package:codenum_bj/data/repositories/auth_repository.dart';
import 'package:codenum_bj/data/repositories/chat_repository.dart';
import 'package:codenum_bj/data/services/api_service.dart';
import 'package:codenum_bj/data/services/offline_auth_service.dart';
import 'package:codenum_bj/data/services/offline_rag_service.dart';
import 'package:codenum_bj/main.dart';
import 'package:codenum_bj/ui/core/i18n.dart';
import 'package:codenum_bj/ui/features/auth/auth_view_model.dart';
import 'package:codenum_bj/ui/features/chat/chat_screen.dart';
import 'package:codenum_bj/ui/features/chat/chat_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _OfflineFailingChatRepo extends ChatRepository {
  _OfflineFailingChatRepo()
      : super(api: ApiService(), offlineRag: OfflineRagService());

  @override
  Future<void> warmupOffline() async {}

  @override
  Future<List<ConversationThread>> loadThreads(String userId) async => [];

  @override
  Future<void> saveThreads(String userId, List<ConversationThread> threads) async {}

  @override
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
    yield const ChatStreamEvent(type: 'cancelled');
  }
}

void main() {
  testWidgets('CodeNumBjApp renders auth screen when logged out', (WidgetTester tester) async {
    final api = ApiService();
    final offlineAuth = OfflineAuthService();
    final offlineRag = OfflineRagService();
    final authVm = AuthViewModel(
      repository: AuthRepository(api: api, offlineAuth: offlineAuth),
    );
    final chatVm = ChatViewModel(
      repository: ChatRepository(api: api, offlineRag: offlineRag),
    );

    await tester.pumpWidget(
      CodeNumBjApp(authViewModel: authVm, chatViewModel: chatVm),
    );
    await tester.pump();

    expect(find.byType(CodeNumBjApp), findsOneWidget);
  });

  testWidgets('StatusPill updates immediately and disables sending offline', (WidgetTester tester) async {
    final chatVm = ChatViewModel(repository: _OfflineFailingChatRepo());
    final testAuthVm = _FakeAuthViewModel();
    testAuthVm.setServerOnline(true);

    await tester.pumpWidget(
      MaterialApp(
        home: ChatScreen(
          authViewModel: testAuthVm,
          chatViewModel: chatVm,
          isDark: true,
          onToggleTheme: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('En ligne'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isTrue);

    testAuthVm.setServerOnline(false);
    await tester.pump();

    expect(find.text('Hors ligne'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  test('sendQuestion removes orphaned message when cancelled offline', () async {
    final chatVm = ChatViewModel(repository: _OfflineFailingChatRepo());
    var networkFailed = false;
    var restored = false;

    await chatVm.sendQuestion(
      'Article 1',
      onNetworkFailure: () => networkFailed = true,
      onAbortedRestore: () => restored = true,
    );

    expect(networkFailed, isTrue);
    expect(restored, isTrue);
    expect(chatVm.messages, isEmpty);
    expect(chatVm.activeThreadId, isNull);
  });

  test('stripMarkdownForSpeech formats francs and removes parenthetical number repetition', () {
    final fr = stripMarkdownForSpeech(
      '### Sanction\nLoi n° 2017-20, Art. 610 : amende de cinq cent mille (500 000) francs CFA à un million (1 000 000) F CFA et trois (3) ans, ou 250 000 F et 1 F.',
      lang: 'fr',
    );
    expect(fr, contains('numéro 2017 20'));
    expect(fr, contains('article 610'));
    expect(fr, contains('cinq cent mille francs CFA'));
    expect(fr, contains('un million francs CFA'));
    expect(fr, contains('trois ans'));
    expect(fr, contains('250000 francs'));
    expect(fr, contains('1 franc.'));
    expect(fr.contains('(500000)'), isFalse);
    expect(fr.contains('(3)'), isFalse);
    expect(fr.contains(RegExp(r'\bF\b', caseSensitive: false)), isFalse);

    final en = stripMarkdownForSpeech(
      'Art. 548: fine of 250 000 F CFA or 1 FCFA.',
      lang: 'en',
    );
    expect(en, contains('Article 548'));
    expect(en, contains('250000 CFA francs'));
    expect(en, contains('1 CFA franc.'));
  });

  test('per-thread loading stays isolated when switching conversations', () async {
    final repo = _ControlledChatRepo();
    final vm = ChatViewModel(repository: repo);
    await vm.initForUser('u1');

    final sendFuture = vm.sendQuestion('Question discussion A');
    await Future<void>.delayed(Duration.zero);

    final threadAId = vm.activeThreadId!;
    expect(vm.loading, isTrue);
    expect(vm.isThreadLoading(threadAId), isTrue);

    vm.openThread(
      const ConversationThread(
        id: 'conv-B',
        title: 'Discussion B',
        updatedAt: 1000,
        messages: [
          ChatMessage(id: 'b1', role: 'user', content: 'Salut B'),
        ],
      ),
    );
    expect(vm.activeThreadId, 'conv-B');
    expect(vm.loading, isFalse);
    expect(vm.statusMessage, isNull);
    expect(vm.messages.length, 1);

    repo.completeWith('Réponse pour A');
    await sendFuture;

    expect(vm.activeThreadId, 'conv-B');
    expect(vm.messages.length, 1);
    expect(vm.isThreadLoading(threadAId), isFalse);

    final threadA = vm.threads.firstWhere((t) => t.id == threadAId);
    expect(threadA.messages.last.content, 'Réponse pour A');
  });
}

class _ControlledChatRepo extends ChatRepository {
  _ControlledChatRepo()
      : super(api: ApiService(), offlineRag: OfflineRagService());

  final _ctrl = StreamController<ChatStreamEvent>();

  @override
  Future<void> warmupOffline() async {}

  @override
  Future<List<ConversationThread>> loadThreads(String userId) async => [];

  @override
  Future<void> saveThreads(String userId, List<ConversationThread> threads) async {}

  @override
  Stream<ChatStreamEvent> ask({
    required String question,
    required ProviderMode mode,
    String? lawFilter,
    String lang = 'fr',
    String? imageBase64,
    String? imageMime,
    List<String> imagesBase64 = const [],
    required List<ChatMessage> history,
  }) =>
      _ctrl.stream;

  void completeWith(String answer) {
    _ctrl.add(ChatStreamEvent(
      type: 'done',
      payload: ChatResponsePayload(answer: answer, sources: const [], refused: false),
    ));
    _ctrl.close();
  }
}

class _FakeAuthViewModel extends AuthViewModel {
  _FakeAuthViewModel()
      : super(
          repository: AuthRepository(
            api: ApiService(),
            offlineAuth: OfflineAuthService(),
          ),
        );

  final AuthSession _fakeSession = const AuthSession(
    token: 'tok',
    user: UserProfile(
      id: 'u1',
      email: 'test@codenum.bj',
      nom: 'BIAHOU',
      prenom: 'Junior',
      dateNaissance: '2000-01-01',
      authProvider: 'local',
      profileComplete: true,
    ),
  );

  @override
  AuthSession? get session => _fakeSession;

  @override
  Future<void> refreshServerStatus() async {}
}
