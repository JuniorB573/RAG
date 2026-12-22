import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../../../data/models/app_models.dart';
import '../../core/birth_date_field.dart';
import '../../core/clean_markdown.dart';
import '../../core/export_pdf.dart';
import '../../core/i18n.dart';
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
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final ImagePicker _picker = ImagePicker();

  bool _showLibrary = false;
  bool _profileMenuOpen = false;
  bool _langSubmenuOpen = false;
  bool _speechAvailable = false;
  bool _isListening = false;
  String? _speakingMessageId;
  String _dictationBase = '';
  String? _pendingPhotoBase64;
  Uint8List? _pendingPhotoBytes;

  @override
  void initState() {
    super.initState();
    final uid = widget.authViewModel.session?.user.id ?? 'guest';
    widget.chatViewModel.initForUser(uid);
    _initVoice();
    widget.authViewModel.refreshServerStatus();
  }

  Future<void> _initVoice() async {
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _speakingMessageId = null);
    });
    _tts.setCancelHandler(() {
      if (mounted) setState(() => _speakingMessageId = null);
    });
    _tts.setErrorHandler((_) {
      if (mounted) setState(() => _speakingMessageId = null);
    });
    try {
      await _tts.setVolume(1.0);
      await _tts.setSpeechRate(0.48);
    } catch (_) {}
  }

  @override
  void dispose() {
    _speech.stop();
    _tts.stop();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _takePhoto() async {
    if (!widget.authViewModel.serverOnline) return;
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 78,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        _pendingPhotoBytes = bytes;
        _pendingPhotoBase64 = base64Encode(bytes);
      });
    } catch (_) {}
  }

  Future<void> _toggleDictation() async {
    final lang = widget.authViewModel.lang;
    final t = AppStrings.of(lang);

    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }

    if (!_speechAvailable) {
      _speechAvailable = await _speech.initialize(
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') && mounted) {
            setState(() => _isListening = false);
          }
        },
        onError: (_) {
          if (mounted) setState(() => _isListening = false);
        },
      );
    }

    if (!_speechAvailable) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t.micUnavailable)),
      );
      return;
    }

    _dictationBase = _inputCtrl.text.trim();
    final localeId = lang == 'en' ? 'en_US' : 'fr_FR';
    setState(() => _isListening = true);
    await _speech.listen(
      localeId: localeId,
      onResult: (result) {
        final spoken = result.recognizedWords.trim();
        final combined = _dictationBase.isEmpty
            ? spoken
            : '$_dictationBase $spoken';
        _inputCtrl.value = TextEditingValue(
          text: combined,
          selection: TextSelection.collapsed(offset: combined.length),
        );
        if (result.finalResult && mounted) {
          setState(() => _isListening = false);
        }
      },
    );
  }

  Future<void> _toggleSpeakMessage(ChatMessage msg) async {
    if (_speakingMessageId == msg.id) {
      await _tts.stop();
      if (mounted) setState(() => _speakingMessageId = null);
      return;
    }
    await _tts.stop();
    final lang = widget.authViewModel.lang;
    final clean = stripMarkdownForSpeech(msg.content, lang: lang);
    if (clean.isEmpty) return;

    await _tts.setLanguage(lang == 'en' ? 'en-US' : 'fr-FR');
    await _tts.setVolume(1.0);
    await _tts.setSpeechRate(0.48);
    await _tts.setPitch(1.0);
    if (mounted) setState(() => _speakingMessageId = msg.id);
    await _tts.speak(clean);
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

  Future<void> _openRenameDialog(ConversationThread thread) async {
    final lang = widget.authViewModel.lang;
    final t = AppStrings.of(lang);
    final ctrl = TextEditingController(text: thread.title);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.renameTitle),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(labelText: t.renameHint),
          onSubmitted: (_) async {
            await widget.chatViewModel.renameThread(thread.id, ctrl.text);
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t.close)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald),
            onPressed: () async {
              await widget.chatViewModel.renameThread(thread.id, ctrl.text);
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(t.save),
          ),
        ],
      ),
    );
  }

  Future<void> _openProfileDialog() async {
    final user = widget.authViewModel.session!.user;
    final nomCtrl = TextEditingController(text: user.nom);
    final prenomCtrl = TextEditingController(text: user.prenom);
    final dobCtrl = TextEditingController(text: user.dateNaissance);
    var selectedLang = widget.authViewModel.lang;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final t = AppStrings.of(selectedLang);
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            title: Text(t.myProfile),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                  TextField(controller: nomCtrl, decoration: InputDecoration(labelText: t.lastName)),
                  const SizedBox(height: 10),
                  TextField(controller: prenomCtrl, decoration: InputDecoration(labelText: t.firstName)),
                  const SizedBox(height: 12),
                  BirthDateField(
                    value: dobCtrl.text,
                    onChanged: (v) => setDialogState(() => dobCtrl.text = v),
                    lang: selectedLang,
                    label: t.birthDate,
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: selectedLang,
                    decoration: InputDecoration(labelText: t.languageLabel),
                    items: const [
                      DropdownMenuItem(value: 'fr', child: Text('Français')),
                      DropdownMenuItem(value: 'en', child: Text('English')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedLang = v);
                    },
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 10),
                    Text(dialogError!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ],
                ],
              ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t.close)),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald),
                onPressed: () async {
                  await widget.authViewModel.completeOrUpdateProfile(
                    nom: nomCtrl.text,
                    prenom: prenomCtrl.text,
                    dateNaissance: dobCtrl.text,
                    lang: selectedLang,
                  );
                  if (widget.authViewModel.error != null) {
                    setDialogState(() => dialogError = widget.authViewModel.error);
                    return;
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(t.save),
              ),
            ],
          );
        },
      ),
    );
  }

  void _sendCurrentQuestion() {
    if (!widget.authViewModel.serverOnline) return;
    if (_isListening) {
      _speech.stop();
      setState(() => _isListening = false);
    }
    final lang = widget.authViewModel.lang;
    final t = AppStrings.of(lang);
    final raw = _inputCtrl.text.trim();
    final photoB64 = _pendingPhotoBase64;
    if (raw.isEmpty && (photoB64 == null || photoB64.isEmpty)) return;

    final question = raw.isNotEmpty ? raw : t.photoDefaultPrompt;
    _inputCtrl.clear();
    setState(() {
      _pendingPhotoBase64 = null;
      _pendingPhotoBytes = null;
    });
    widget.chatViewModel.sendQuestion(
      question,
      lang: lang,
      imageBase64: photoB64,
      imageMime: photoB64 != null ? 'image/jpeg' : null,
      onNetworkFailure: () => widget.authViewModel.setServerOnline(false),
      onAbortedRestore: () {
        if (!mounted) return;
        if (raw.isNotEmpty && _inputCtrl.text.isEmpty) {
          _inputCtrl.text = raw;
        }
        if (photoB64 != null && _pendingPhotoBase64 == null) {
          setState(() {
            _pendingPhotoBase64 = photoB64;
            _pendingPhotoBytes = base64Decode(photoB64);
          });
        }
      },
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
        final lang = authVm.lang;
        final t = AppStrings.of(lang);
        if (!_showLibrary) _scrollToBottom();

        final activeThread = _showLibrary
            ? null
            : vm.threads
                .cast<ConversationThread?>()
                .firstWhere((th) => th?.id == vm.activeThreadId, orElse: () => null);
        final activeThreadTitle =
            _showLibrary ? t.lawLibrary : (activeThread?.title ?? 'CodeNum BJ');

        return Scaffold(
          appBar: AppBar(
            title: GestureDetector(
              onTap: activeThread == null ? null : () => _openRenameDialog(activeThread),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      activeThreadTitle,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (activeThread != null) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.edit_outlined, size: 15, color: Colors.grey),
                  ],
                ],
              ),
            ),
            actions: [
              IconButton(
                icon: Icon(widget.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                onPressed: widget.onToggleTheme,
                tooltip: t.themeTooltip,
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: StatusPill(isOnline: authVm.serverOnline, lang: lang),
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
                          title: Text(t.newChat, style: const TextStyle(fontSize: 14)),
                          onTap: () {
                            _tts.stop();
                            setState(() {
                              _showLibrary = false;
                              _speakingMessageId = null;
                            });
                            vm.startNewChat();
                            Navigator.pop(context);
                          },
                        ),
                        ListTile(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          selected: _showLibrary,
                          selectedTileColor: AppTheme.emerald.withValues(alpha: 0.16),
                          leading: const Icon(Icons.menu_book_outlined),
                          title: Text(t.lawLibrary, style: const TextStyle(fontSize: 14)),
                          onTap: () {
                            _tts.stop();
                            setState(() {
                              _showLibrary = true;
                              _speakingMessageId = null;
                            });
                            Navigator.pop(context);
                          },
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        t.recents,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey),
                      ),
                    ),
                  ),
                  Expanded(
                    child: vm.threads.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: Text(
                                t.noThreads,
                                style: const TextStyle(fontSize: 12, color: Colors.grey),
                              ),
                            ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: vm.threads.length,
                            itemBuilder: (_, i) {
                              final th = vm.threads[i];
                              final selected = !_showLibrary && th.id == vm.activeThreadId;
                              return ListTile(
                                dense: true,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                selected: selected,
                                selectedTileColor: Colors.grey.withValues(alpha: 0.14),
                                leading: Icon(
                                  th.pinned
                                      ? Icons.push_pin_outlined
                                      : Icons.chat_bubble_outline,
                                  size: 17,
                                  color: th.pinned ? AppTheme.emeraldLight : null,
                                ),
                                title: Text(
                                  th.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13),
                                ),
                                trailing: PopupMenuButton<String>(
                                  icon: const Icon(Icons.more_horiz, size: 18),
                                  onSelected: (action) async {
                                    if (action == 'pin') {
                                      await vm.togglePinThread(th.id);
                                    } else if (action == 'rename') {
                                      Navigator.pop(context);
                                      await Future<void>.delayed(const Duration(milliseconds: 120));
                                      if (mounted) _openRenameDialog(th);
                                    } else if (action == 'export') {
                                      Navigator.pop(context);
                                      await Future<void>.delayed(const Duration(milliseconds: 120));
                                      try {
                                        await exportThreadAsPdf(
                                          th,
                                          '${user.prenom} ${user.nom}'.trim(),
                                          lang,
                                        );
                                      } catch (_) {}
                                    } else if (action == 'delete') {
                                      await vm.deleteThread(th.id);
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    PopupMenuItem(
                                      value: 'pin',
                                      child: Row(
                                        children: [
                                          const Icon(Icons.push_pin_outlined, size: 17),
                                          const SizedBox(width: 10),
                                          Text(th.pinned ? t.unpin : t.pin),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'rename',
                                      child: Row(
                                        children: [
                                          const Icon(Icons.edit_outlined, size: 17),
                                          const SizedBox(width: 10),
                                          Text(t.rename),
                                        ],
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'export',
                                      child: Row(
                                        children: [
                                          const Icon(Icons.picture_as_pdf_outlined, size: 17),
                                          const SizedBox(width: 10),
                                          Text(t.exportPdf),
                                        ],
                                      ),
                                    ),
                                    const PopupMenuDivider(),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Row(
                                        children: [
                                          const Icon(Icons.delete_outline, size: 17, color: Colors.redAccent),
                                          const SizedBox(width: 10),
                                          Text(
                                            t.deleteChat,
                                            style: const TextStyle(color: Colors.redAccent),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                onTap: () {
                                  _tts.stop();
                                  setState(() {
                                    _showLibrary = false;
                                    _speakingMessageId = null;
                                  });
                                  vm.openThread(th);
                                  Navigator.pop(context);
                                },
                              );
                            },
                          ),
                  ),
                  if (_profileMenuOpen)
                    Container(
                      margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardTheme.color,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.settings_outlined, size: 19),
                            title: Text(t.settings, style: const TextStyle(fontSize: 13.5)),
                            onTap: () {
                              setState(() {
                                _profileMenuOpen = false;
                                _langSubmenuOpen = false;
                              });
                              Navigator.pop(context);
                              _openProfileDialog();
                            },
                          ),
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.language, size: 19),
                            title: Text(t.languageLabel, style: const TextStyle(fontSize: 13.5)),
                            trailing: Icon(
                              _langSubmenuOpen ? Icons.keyboard_arrow_down : Icons.chevron_right,
                              size: 18,
                            ),
                            onTap: () {
                              setState(() => _langSubmenuOpen = !_langSubmenuOpen);
                            },
                          ),
                          if (_langSubmenuOpen)
                            Padding(
                              padding: const EdgeInsets.only(left: 24, right: 8, bottom: 6),
                              child: Column(
                                children: [
                                  ListTile(
                                    dense: true,
                                    visualDensity: VisualDensity.compact,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    selected: lang == 'fr',
                                    selectedTileColor: AppTheme.emerald.withValues(alpha: 0.16),
                                    title: const Text('Français', style: TextStyle(fontSize: 13)),
                                    trailing: lang == 'fr'
                                        ? const Icon(Icons.check, size: 16, color: AppTheme.emeraldLight)
                                        : null,
                                    onTap: () {
                                      _tts.stop();
                                      setState(() {
                                        _speakingMessageId = null;
                                        _langSubmenuOpen = false;
                                        _profileMenuOpen = false;
                                      });
                                      authVm.setLang('fr');
                                    },
                                  ),
                                  ListTile(
                                    dense: true,
                                    visualDensity: VisualDensity.compact,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    selected: lang == 'en',
                                    selectedTileColor: AppTheme.emerald.withValues(alpha: 0.16),
                                    title: const Text('English', style: TextStyle(fontSize: 13)),
                                    trailing: lang == 'en'
                                        ? const Icon(Icons.check, size: 16, color: AppTheme.emeraldLight)
                                        : null,
                                    onTap: () {
                                      _tts.stop();
                                      setState(() {
                                        _speakingMessageId = null;
                                        _langSubmenuOpen = false;
                                        _profileMenuOpen = false;
                                      });
                                      authVm.setLang('en');
                                    },
                                  ),
                                ],
                              ),
                            ),
                          const Divider(height: 1),
                          ListTile(
                            dense: true,
                            leading: const Icon(Icons.logout, size: 19, color: Colors.redAccent),
                            title: Text(
                              t.logout,
                              style: const TextStyle(fontSize: 13.5, color: Colors.redAccent),
                            ),
                            onTap: () {
                              _tts.stop();
                              setState(() {
                                _profileMenuOpen = false;
                                _langSubmenuOpen = false;
                              });
                              Navigator.pop(context);
                              authVm.logout();
                            },
                          ),
                        ],
                      ),
                    ),
                  const Divider(height: 1),
                  InkWell(
                    onTap: () {
                      setState(() {
                        _profileMenuOpen = !_profileMenuOpen;
                        _langSubmenuOpen = false;
                      });
                    },
                    child: Padding(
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
                          Icon(
                            _profileMenuOpen ? Icons.keyboard_arrow_down : Icons.unfold_more,
                            size: 19,
                            color: Colors.grey,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          body: _showLibrary
              ? LawLibraryView(
                  chatViewModel: vm,
                  lang: lang,
                  canAsk: authVm.serverOnline,
                  onAskArticle: (law, art) {
                    if (!authVm.serverOnline) return;
                    setState(() => _showLibrary = false);
                    vm.setLawFilter(law.id);
                    final prompt = lang == 'en'
                        ? 'Simply explain Article ${art.article} of ${law.badge} (${law.title}).'
                        : 'Explique-moi simplement l\'article ${art.article} de la ${law.badge} (${law.title}).';
                    vm.sendQuestion(
                      prompt,
                      lang: lang,
                      onNetworkFailure: () => authVm.setServerOnline(false),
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
                                  t.welcomeTitle(user.prenom),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600, height: 1.25),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  t.welcomeSubtitle,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                                ),
                                const SizedBox(height: 22),
                                for (final s in t.suggestions)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Card(
                                      child: ListTile(
                                        title: Text(s, style: const TextStyle(fontSize: 13.5)),
                                        trailing: const Icon(Icons.arrow_forward_ios, size: 14),
                                        enabled: authVm.serverOnline,
                                        onTap: authVm.serverOnline
                                            ? () {
                                                vm.sendQuestion(
                                                  s,
                                                  lang: lang,
                                                  onNetworkFailure: () => authVm.setServerOnline(false),
                                                );
                                              }
                                            : null,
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
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (m.imageBase64 != null && m.imageBase64!.isNotEmpty) ...[
                                            ClipRRect(
                                              borderRadius: BorderRadius.circular(10),
                                              child: Image.memory(
                                                base64Decode(m.imageBase64!),
                                                height: 150,
                                                fit: BoxFit.cover,
                                              ),
                                            ),
                                            const SizedBox(height: 8),
                                          ],
                                          SelectableText(
                                            m.content,
                                            style: const TextStyle(fontSize: 14.5, height: 1.4),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }

                                final isSpeaking = _speakingMessageId == m.id;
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
                                            if (m.content.isNotEmpty) ...[
                                              const SizedBox(height: 8),
                                              ActionChip(
                                                avatar: Icon(
                                                  isSpeaking
                                                      ? Icons.stop_circle_outlined
                                                      : Icons.volume_up_outlined,
                                                  size: 16,
                                                  color: isSpeaking ? Colors.redAccent : AppTheme.emeraldLight,
                                                ),
                                                label: Text(
                                                  isSpeaking ? t.stopListen : t.listen,
                                                  style: const TextStyle(fontSize: 11.5),
                                                ),
                                                onPressed: () => _toggleSpeakMessage(m),
                                              ),
                                            ],
                                            if (m.sources.isNotEmpty) ...[
                                              const SizedBox(height: 8),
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
                                                            ? '${src.label} (${t.crossRefTag})'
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
                          if (_pendingPhotoBytes != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: Image.memory(
                                        _pendingPhotoBytes!,
                                        width: 68,
                                        height: 68,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                    Positioned(
                                      top: -6,
                                      right: -6,
                                      child: GestureDetector(
                                        onTap: () => setState(() {
                                          _pendingPhotoBytes = null;
                                          _pendingPhotoBase64 = null;
                                        }),
                                        child: Container(
                                          width: 22,
                                          height: 22,
                                          decoration: const BoxDecoration(
                                            color: Colors.black87,
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.close, size: 14, color: Colors.white),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _inputCtrl,
                                  enabled: authVm.serverOnline,
                                  textInputAction: TextInputAction.send,
                                  onSubmitted: authVm.serverOnline ? (_) => _sendCurrentQuestion() : null,
                                  decoration: InputDecoration(
                                    hintText: authVm.serverOnline ? t.inputHint : t.offlineInputHint,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 12,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              IconButton.outlined(
                                tooltip: t.takePhoto,
                                onPressed: (vm.loading || !authVm.serverOnline) ? null : _takePhoto,
                                icon: const Icon(Icons.photo_camera_outlined),
                              ),
                              const SizedBox(width: 6),
                              IconButton.outlined(
                                tooltip: _isListening ? t.stopDictate : t.dictate,
                                style: _isListening
                                    ? IconButton.styleFrom(
                                        backgroundColor: Colors.redAccent.withValues(alpha: 0.16),
                                        foregroundColor: Colors.redAccent,
                                      )
                                    : null,
                                onPressed: (vm.loading || !authVm.serverOnline) ? null : _toggleDictation,
                                icon: Icon(_isListening ? Icons.mic_off : Icons.mic),
                              ),
                              const SizedBox(width: 6),
                              IconButton.filled(
                                style: IconButton.styleFrom(backgroundColor: AppTheme.emerald),
                                onPressed: (vm.loading || !authVm.serverOnline) ? null : _sendCurrentQuestion,
                                icon: const Icon(Icons.send, color: Colors.white),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: vm.lawFilter ?? '',
                            isExpanded: true,
                            isDense: true,
                            decoration: const InputDecoration(
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            ),
                            items: [
                              DropdownMenuItem(value: '', child: Text(t.allLaws, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'CODE-DU-NUMERIQUE', child: Text(t.law2017, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'LOI-2020-35-CODE-NUMERIQUE', child: Text(t.law2020, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
                              DropdownMenuItem(value: 'le-nouveau-code-penal-2018', child: Text(t.law2018, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12))),
                            ],
                            onChanged: vm.setLawFilter,
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
                      child: Text(
                        t.footerDisclaimer,
                        style: const TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ),
                  ],
                ),
        );
      },
    );
  }
}
