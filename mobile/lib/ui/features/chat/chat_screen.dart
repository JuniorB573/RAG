import 'package:flutter/material.dart';

import '../../../data/models/app_models.dart';
import '../../core/theme.dart';
import '../auth/auth_view_model.dart';
import 'chat_view_model.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({
    super.key,
    required this.authViewModel,
    required this.chatViewModel,
    required this.isDark,
    required this.onToggleTheme,
  });

  final AuthViewModel authViewModel;
  final ChatViewModel chatViewModel;
  final bool isDark;
  final VoidCallback onToggleTheme;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _inputCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  static const _suggestions = [
    "Quelqu'un a publié ma photo sur Facebook sans mon accord. Que dit la loi ?",
    "Quelle est la sanction du harcèlement par message électronique ?",
    "Est-ce puni de pirater le compte email de quelqu'un ?",
    "Que dit la loi sur l'usurpation d'identité en ligne ?",
  ];

  @override
  void initState() {
    super.initState();
    final uid = widget.authViewModel.session?.user.id ?? 'guest';
    widget.chatViewModel.initForUser(uid);
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _showArticleSheet(SourceItem src) async {
    final full = src.article != null
        ? await widget.chatViewModel.getFullArticle(src.loi, src.article!)
        : src;
    final item = full ?? src;
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        builder: (_, ctrl) => Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.label,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.emerald,
                ),
              ),
              if (item.ctx.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(item.ctx, style: const TextStyle(fontSize: 12, color: Colors.grey)),
              ],
              const Divider(height: 20),
              Expanded(
                child: SingleChildScrollView(
                  controller: ctrl,
                  child: SelectableText(
                    item.text,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openProfileDialog() async {
    final user = widget.authViewModel.session!.user;
    final nomCtrl = TextEditingController(text: user.nom);
    final prenomCtrl = TextEditingController(text: user.prenom);
    final dobCtrl = TextEditingController(text: user.dateNaissance);
    final urlCtrl = TextEditingController(text: widget.authViewModel.apiUrl);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Profil & Serveur API'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nomCtrl, decoration: const InputDecoration(labelText: 'Nom')),
              const SizedBox(height: 10),
              TextField(controller: prenomCtrl, decoration: const InputDecoration(labelText: 'Prénom')),
              const SizedBox(height: 10),
              TextField(
                controller: dobCtrl,
                decoration: const InputDecoration(labelText: 'Date de naissance (AAAA-MM-JJ)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(labelText: 'URL Backend FastAPI'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
          FilledButton(
            onPressed: () async {
              await widget.authViewModel.setApiUrl(urlCtrl.text);
              await widget.authViewModel.completeOrUpdateProfile(
                nom: nomCtrl.text,
                prenom: prenomCtrl.text,
                dateNaissance: dobCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.authViewModel, widget.chatViewModel]),
      builder: (context, _) {
        final vm = widget.chatViewModel;
        final authVm = widget.authViewModel;
        final user = authVm.session!.user;
        _scrollToBottom();

        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('CodeNum BJ', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                Text(
                  vm.mode == ProviderMode.offline
                      ? '100 % Hors ligne (${vm.offlineChunkCount} articles)'
                      : (authVm.serverOnline ? 'En ligne + Secours hors ligne' : 'Hors ligne embarqué'),
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
            actions: [
              IconButton(
                icon: Icon(widget.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                onPressed: widget.onToggleTheme,
                tooltip: 'Changer de thème',
              ),
              IconButton(
                icon: const Icon(Icons.add_comment_outlined),
                onPressed: vm.clearChat,
                tooltip: 'Nouvelle discussion',
              ),
            ],
          ),
          drawer: Drawer(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: AppTheme.emerald.withValues(alpha: 0.2),
                        child: const Icon(Icons.person, color: AppTheme.gold),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${user.prenom} ${user.nom}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                            Text(user.email, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  const Text('Mode de fonctionnement', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<ProviderMode>(
                    initialValue: vm.mode,
                    items: const [
                      DropdownMenuItem(value: ProviderMode.auto, child: Text('Auto (En ligne + Hors ligne)')),
                      DropdownMenuItem(value: ProviderMode.online, child: Text('En ligne (Gemini)')),
                      DropdownMenuItem(value: ProviderMode.offline, child: Text('100 % Hors ligne')),
                    ],
                    onChanged: (v) {
                      if (v != null) vm.setMode(v);
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text('Filtrer par loi', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: vm.lawFilter ?? '',
                    items: const [
                      DropdownMenuItem(value: '', child: Text('Toutes les lois')),
                      DropdownMenuItem(value: 'CODE-DU-NUMERIQUE', child: Text('Code du numérique (2017-20)')),
                      DropdownMenuItem(value: 'LOI-2020-35-CODE-NUMERIQUE', child: Text('Loi n° 2020-35 (2021)')),
                      DropdownMenuItem(value: 'le-nouveau-code-penal-2018', child: Text('Code pénal (2018-16)')),
                    ],
                    onChanged: vm.setLawFilter,
                  ),
                  const SizedBox(height: 20),
                  ListTile(
                    leading: const Icon(Icons.settings_outlined),
                    title: const Text('Profil & Serveur API'),
                    onTap: () {
                      Navigator.pop(context);
                      _openProfileDialog();
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.logout, color: Colors.redAccent),
                    title: const Text('Se déconnecter', style: TextStyle(color: Colors.redAccent)),
                    onTap: () {
                      Navigator.pop(context);
                      authVm.logout();
                    },
                  ),
                ],
              ),
            ),
          ),
          body: Column(
            children: [
              Expanded(
                child: vm.messages.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.all(18),
                        children: [
                          const SizedBox(height: 16),
                          Center(
                            child: Container(
                              width: 58,
                              height: 58,
                              decoration: BoxDecoration(
                                color: AppTheme.emerald.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppTheme.gold.withValues(alpha: 0.4)),
                              ),
                              child: const Icon(Icons.balance, color: AppTheme.gold, size: 30),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Bonjour ${user.prenom} !',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Posez vos questions sur le droit du numérique au Bénin. Disponible en ligne et 100 % hors ligne.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: Colors.grey),
                          ),
                          const SizedBox(height: 20),
                          for (final s in _suggestions)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Card(
                                child: ListTile(
                                  title: Text(s, style: const TextStyle(fontSize: 13)),
                                  trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                                  onTap: () => vm.sendQuestion(s),
                                ),
                              ),
                            ),
                        ],
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.all(14),
                        itemCount: vm.messages.length,
                        itemBuilder: (context, index) {
                          final m = vm.messages[index];
                          final isUser = m.role == 'user';
                          return Align(
                            alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.of(context).size.width * 0.88,
                              ),
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isUser
                                    ? AppTheme.emerald
                                    : Theme.of(context).cardTheme.color,
                                borderRadius: BorderRadius.circular(16),
                                border: isUser
                                    ? null
                                    : Border.all(
                                        color: widget.isDark
                                            ? AppTheme.nightBorder
                                            : const Color(0xFFE2E8F0),
                                      ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SelectableText(
                                    m.content.isEmpty && vm.loading ? '…' : m.content,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.45,
                                      color: isUser ? Colors.white : null,
                                    ),
                                  ),
                                  if (!isUser && m.provider != null) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      '${m.provider} · ${m.model ?? ""} · ${(m.latencyS ?? 0).toStringAsFixed(2)}s',
                                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                                    ),
                                  ],
                                  if (!isUser && m.sources.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        for (final src in m.sources)
                                          ActionChip(
                                            avatar: Icon(
                                              src.isCrossRef ? Icons.link : Icons.menu_book_outlined,
                                              size: 14,
                                              color: AppTheme.goldDark,
                                            ),
                                            label: Text(
                                              src.isCrossRef ? '${src.label} (renvoi)' : src.label,
                                              style: const TextStyle(fontSize: 11),
                                            ),
                                            onPressed: () => _showArticleSheet(src),
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (vm.statusMessage != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Row(
                    children: [
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          vm.statusMessage!,
                          style: const TextStyle(fontSize: 12, color: AppTheme.emerald),
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _inputCtrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (v) {
                          _inputCtrl.clear();
                          vm.sendQuestion(v);
                        },
                        decoration: const InputDecoration(
                          hintText: 'Posez votre question juridique…',
                          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      style: IconButton.styleFrom(backgroundColor: AppTheme.emerald),
                      onPressed: vm.loading
                          ? null
                          : () {
                              final txt = _inputCtrl.text;
                              _inputCtrl.clear();
                              vm.sendQuestion(txt);
                            },
                      icon: const Icon(Icons.send, color: Colors.white),
                    ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(12, 2, 12, 8),
                child: Text(
                  'Information générale uniquement — ne remplace pas un avocat.',
                  style: TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
