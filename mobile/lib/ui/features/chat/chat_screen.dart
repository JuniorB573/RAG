import 'package:flutter/material.dart';

import '../../../data/models/app_models.dart';
import '../../core/clean_markdown.dart';
import '../../core/theme.dart';
import '../auth/auth_view_model.dart';
import '../library/law_library_screen.dart';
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
  bool _showLibrary = false;

  static const _suggestions = [
    "Ma photo a été publiée sur Facebook sans mon accord",
    "Sanction du harcèlement par message électronique",
    "Piratage d'un compte email ou système informatique",
    "Que change la loi n° 2020-35 pour l'APDP et l'ARCEP ?",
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
                  color: AppTheme.emeraldLight,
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
                    style: const TextStyle(fontSize: 14, height: 1.55),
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

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mon profil'),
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
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald),
            onPressed: () async {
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
        if (!_showLibrary) _scrollToBottom();

        final activeThreadTitle = _showLibrary
            ? 'Bibliothèque des lois'
            : vm.threads
                .cast<ConversationThread?>()
                .firstWhere((t) => t?.id == vm.activeThreadId, orElse: () => null)
                ?.title ??
                'CodeNum BJ';

        return Scaffold(
          appBar: AppBar(
            title: Text(
              activeThreadTitle,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            actions: [
              IconButton(
                icon: Icon(widget.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                onPressed: widget.onToggleTheme,
                tooltip: 'Thème',
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: StatusPill(isOnline: authVm.serverOnline),
              ),
            ],
          ),
          drawer: Drawer(
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.asset('assets/logo.png', width: 34, height: 34),
                        ),
                        const SizedBox(width: 10),
                        const Text(
                          'CodeNum BJ',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      children: [
                        ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          selected: !_showLibrary && vm.messages.isEmpty,
                          selectedTileColor: AppTheme.emerald.withValues(alpha: 0.16),
                          leading: const Icon(Icons.add_comment_outlined),
                          title: const Text('Nouvelle discussion', style: TextStyle(fontSize: 14)),
                          onTap: () {
                            setState(() => _showLibrary = false);
                            vm.startNewChat();
                            Navigator.pop(context);
                          },
                        ),
                        ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          selected: _showLibrary,
                          selectedTileColor: AppTheme.emerald.withValues(alpha: 0.16),
                          leading: const Icon(Icons.menu_book_outlined),
                          title: const Text('Bibliothèque des lois', style: TextStyle(fontSize: 14)),
                          onTap: () {
                            setState(() => _showLibrary = true);
                            Navigator.pop(context);
                          },
                        ),
                      ],
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(18, 14, 18, 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'RÉCENTS',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey),
                      ),
                    ),
                  ),
                  Expanded(
                    child: vm.threads.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: Text(
                                'Aucune discussion enregistrée',
                                style: TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: vm.threads.length,
                            itemBuilder: (_, i) {
                              final t = vm.threads[i];
                              final selected = !_showLibrary && t.id == vm.activeThreadId;
                              return ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                selected: selected,
                                selectedTileColor: Colors.grey.withValues(alpha: 0.14),
                                leading: const Icon(Icons.chat_bubble_outline, size: 17),
                                title: Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, size: 17),
                                  onPressed: () => vm.deleteThread(t.id),
                                ),
                                onTap: () {
                                  setState(() => _showLibrary = false);
                                  vm.openThread(t);
                                  Navigator.pop(context);
                                },
                              );
                            },
                          ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: AppTheme.emerald.withValues(alpha: 0.2),
                          child: const Icon(Icons.person, size: 18, color: AppTheme.emeraldLight),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${user.prenom} ${user.nom}',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                user.email,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: Colors.grey),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.settings_outlined, size: 19),
                          onPressed: () {
                            Navigator.pop(context);
                            _openProfileDialog();
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.logout, size: 19, color: Colors.redAccent),
                          onPressed: () {
                            Navigator.pop(context);
                            authVm.logout();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          body: _showLibrary
              ? LawLibraryView(
                  chatViewModel: vm,
                  onAskArticle: (law, art) {
                    setState(() => _showLibrary = false);
                    vm.setLawFilter(law.id);
                    vm.sendQuestion(
                      'Explique-moi simplement l\'article ${art.article} de la ${law.badge} (${law.title}).',
                    );
                  },
                )
              : Column(
                  children: [
                    Expanded(
                      child: vm.messages.isEmpty
                          ? ListView(
                              padding: const EdgeInsets.all(20),
                              children: [
                                const SizedBox(height: 28),
                                Center(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(18),
                                    child: Image.asset('assets/logo.png', width: 64, height: 64),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  'Bonjour ${user.prenom},\ncomment puis-je vous aider ?',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.25),
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Posez votre question sur le droit du numérique ou le Code pénal du Bénin.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 13, color: Colors.grey),
                                ),
                                const SizedBox(height: 22),
                                for (final s in _suggestions)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Card(
                                      child: ListTile(
                                        title: Text(s, style: const TextStyle(fontSize: 13.5)),
                                        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                                        onTap: () => vm.sendQuestion(s),
                                      ),
                                    ),
                                  ),
                              ],
                            )
                          : ListView.builder(
                              controller: _scrollCtrl,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                              itemCount: vm.messages.length,
                              itemBuilder: (context, index) {
                                final m = vm.messages[index];
                                final isUser = m.role == 'user';
                                if (isUser) {
                                  return Align(
                                    alignment: Alignment.centerRight,
                                    child: Container(
                                      constraints: BoxConstraints(
                                        maxWidth: MediaQuery.of(context).size.width * 0.82,
                                      ),
                                      margin: const EdgeInsets.only(bottom: 16),
                                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context).cardTheme.color,
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(
                                          color: widget.isDark
                                              ? AppTheme.nightBorder
                                              : const Color(0xFFE4E1D6),
                                        ),
                                      ),
                                      child: SelectableText(
                                        m.content,
                                        style: const TextStyle(fontSize: 14.5, height: 1.4),
                                      ),
                                    ),
                                  );
                                }

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 18),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.asset('assets/logo.png', width: 26, height: 26),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            CleanMarkdownText(
                                              text: m.content.isEmpty && vm.loading ? '…' : m.content,
                                            ),
                                            if (m.sources.isNotEmpty) ...[
                                              const SizedBox(height: 10),
                                              Wrap(
                                                spacing: 6,
                                                runSpacing: 6,
                                                children: [
                                                  for (final src in m.sources)
                                                    ActionChip(
                                                      avatar: Icon(
                                                        src.isCrossRef
                                                            ? Icons.link
                                                            : Icons.menu_book_outlined,
                                                        size: 14,
                                                        color: AppTheme.emeraldLight,
                                                      ),
                                                      label: Text(
                                                        src.isCrossRef
                                                            ? '${src.label} (renvoi)'
                                                            : src.label,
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
                                    ],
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
                                style: const TextStyle(fontSize: 12, color: AppTheme.emeraldLight),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                      child: Column(
                        children: [
                          Row(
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
                                    hintText: 'Posez votre question à CodeNum BJ…',
                                    contentPadding:
                                        EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: vm.lawFilter ?? '',
                            isDense: true,
                            decoration: const InputDecoration(
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            ),
                            items: const [
                              DropdownMenuItem(value: '', child: Text('Toutes les lois (2017-20, 2020-35, Code pénal)', style: TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'CODE-DU-NUMERIQUE', child: Text('Loi 2017-20 · Code du numérique', style: TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'LOI-2020-35-CODE-NUMERIQUE', child: Text('Loi 2020-35 · Modification Code du numérique', style: TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'le-nouveau-code-penal-2018', child: Text('Loi 2018-16 · Code pénal', style: TextStyle(fontSize: 12))),
                            ],
                            onChanged: vm.setLawFilter,
                          ),
                        ],
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(12, 2, 12, 8),
                      child: Text(
                        'Information générale uniquement — ne remplace pas un professionnel du droit.',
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
