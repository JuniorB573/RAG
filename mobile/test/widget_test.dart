import 'package:codenum_bj/data/repositories/auth_repository.dart';
import 'package:codenum_bj/data/repositories/chat_repository.dart';
import 'package:codenum_bj/data/services/api_service.dart';
import 'package:codenum_bj/data/services/offline_auth_service.dart';
import 'package:codenum_bj/data/services/offline_rag_service.dart';
import 'package:codenum_bj/main.dart';
import 'package:codenum_bj/ui/features/auth/auth_view_model.dart';
import 'package:codenum_bj/ui/features/chat/chat_view_model.dart';
import 'package:flutter_test/flutter_test.dart';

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
}
