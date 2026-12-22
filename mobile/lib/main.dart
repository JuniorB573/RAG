import 'package:flutter/material.dart';

import 'data/repositories/auth_repository.dart';
import 'data/repositories/chat_repository.dart';
import 'data/services/api_service.dart';
import 'data/services/offline_auth_service.dart';
import 'data/services/offline_rag_service.dart';
import 'ui/core/theme.dart';
import 'ui/features/auth/auth_screen.dart';
import 'ui/features/auth/auth_view_model.dart';
import 'ui/features/chat/chat_screen.dart';
import 'ui/features/chat/chat_view_model.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final apiService = ApiService();
  final offlineAuth = OfflineAuthService();
  final offlineRag = OfflineRagService();

  final authRepo = AuthRepository(api: apiService, offlineAuth: offlineAuth);
  final chatRepo = ChatRepository(api: apiService, offlineRag: offlineRag);

  final authViewModel = AuthViewModel(repository: authRepo)..init();
  final chatViewModel = ChatViewModel(repository: chatRepo);

  runApp(CodeNumBjApp(
    authViewModel: authViewModel,
    chatViewModel: chatViewModel,
  ));
}

class CodeNumBjApp extends StatefulWidget {
  const CodeNumBjApp({
    super.key,
    required this.authViewModel,
    required this.chatViewModel,
  });

  final AuthViewModel authViewModel;
  final ChatViewModel chatViewModel;

  @override
  State<CodeNumBjApp> createState() => _CodeNumBjAppState();
}

class _CodeNumBjAppState extends State<CodeNumBjApp> with WidgetsBindingObserver {
  bool _isDark = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.authViewModel.refreshServerStatus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CodeNum BJ',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      darkTheme: AppTheme.darkTheme(),
      themeMode: _isDark ? ThemeMode.dark : ThemeMode.light,
      home: ListenableBuilder(
        listenable: widget.authViewModel,
        builder: (context, _) {
          if (widget.authViewModel.initializing) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final session = widget.authViewModel.session;
          if (session == null || !session.user.profileComplete) {
            return AuthScreen(viewModel: widget.authViewModel);
          }
          return ChatScreen(
            authViewModel: widget.authViewModel,
            chatViewModel: widget.chatViewModel,
            isDark: _isDark,
            onToggleTheme: () => setState(() => _isDark = !_isDark),
          );
        },
      ),
    );
  }
}
