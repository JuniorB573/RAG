import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  static const _shareChannel = MethodChannel('bj.codenum.codenum_bj/share');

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
  String? _copiedMsgId;
  int _speechRunId = 0;
  int _dictationRunId = 0;
  String _dictationBase = '';
  final List<({String base64, Uint8List bytes})> _pendingPhotos = [];
  final Map<String, String> _shareCache = {};

  @override
  void initState() {
    super.initState();
    final uid = widget.authViewModel.session?.user.id ?? 'guest';
    widget.chatViewModel.initForUser(uid);
    _initVoice();
    widget.authViewModel.refreshServerStatus();
  }

  Future<void> _initVoice() async {
    _tts.setCompletionHandler(() {});
    _tts.setCancelHandler(() {
      if (mounted) setState(() => _speakingMessageId = null);
    });
    _tts.setErrorHandler((_) {
      if (mounted) setState(() => _speakingMessageId = null);
    });
    try {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setVolume(1.0);
      await _tts.setSpeechRate(0.47);
    } catch (_) {}
  }

  @override
  void dispose() {
    _speechRunId += 1;
    _dictationRunId += 1;
    _speech.stop();
    _tts.stop();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (!widget.authViewModel.serverOnline || _pendingPhotos.length >= 10) return;
    try {
      if (source == ImageSource.gallery) {
        final remaining = 10 - _pendingPhotos.length;
        final pickedList = await _picker.pickMultiImage(
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 78,
          limit: remaining,
        );
        if (pickedList.isEmpty) return;
        final added = <({String base64, Uint8List bytes})>[];
        for (final xf in pickedList.take(remaining)) {
          final bytes = await xf.readAsBytes();
          added.add((base64: base64Encode(bytes), bytes: bytes));
        }
        if (!mounted || added.isEmpty) return;
        setState(() {
          _pendingPhotos.addAll(added);
          if (_pendingPhotos.length > 10) {
            _pendingPhotos.removeRange(10, _pendingPhotos.length);
          }
        });
        return;
      }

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
        if (_pendingPhotos.length < 10) {
          _pendingPhotos.add((base64: base64Encode(bytes), bytes: bytes));
        }
      });
    } catch (_) {}
  }

  Future<Uint8List?> _rotateImageBytes90(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final src = frame.image;
      final newW = src.height.toDouble();
      final newH = src.width.toDouble();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, newW, newH));
      canvas.translate(newW / 2, newH / 2);
      canvas.rotate(math.pi / 2);
      canvas.drawImage(
        src,
        Offset(-src.width / 2, -src.height / 2),
        Paint()..filterQuality = FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final outImg = await picture.toImage(src.height, src.width);
      final data = await outImg.toByteData(format: ui.ImageByteFormat.png);
      src.dispose();
      outImg.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> _rotatePendingPhoto(int index) async {
    if (index < 0 || index >= _pendingPhotos.length) return null;
    final rotated = await _rotateImageBytes90(_pendingPhotos[index].bytes);
    if (rotated == null || !mounted) return null;
    setState(() {
      if (index < _pendingPhotos.length) {
        _pendingPhotos[index] = (base64: base64Encode(rotated), bytes: rotated);
      }
    });
    return rotated;
  }

  void _openPhotoViewer(
    List<Uint8List> images,
    int initialIndex, {
    bool isPending = false,
  }) {
    if (images.isEmpty) return;
    final list = List<Uint8List>.from(images);
    final turns = List<int>.filled(list.length, 0);
    var currentIdx = initialIndex.clamp(0, list.length - 1);
    final t = AppStrings.of(widget.authViewModel.lang);
    showDialog<void>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.92),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Dialog.fullscreen(
          backgroundColor: Colors.black,
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: RotatedBox(
                      quarterTurns: turns[currentIdx],
                      child: Image.memory(list[currentIdx], fit: BoxFit.contain),
                    ),
                  ),
                ),
                Positioned(
                  top: 12,
                  right: 12,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: t.rotatePhoto,
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        onPressed: () async {
                          if (isPending) {
                            final updated = await _rotatePendingPhoto(currentIdx);
                            if (updated != null && ctx.mounted) {
                              setModalState(() => list[currentIdx] = updated);
                            }
                          } else {
                            setModalState(() {
                              turns[currentIdx] = (turns[currentIdx] + 1) % 4;
                            });
                          }
                        },
                        icon: const Icon(Icons.rotate_right, color: Colors.white),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        style: IconButton.styleFrom(backgroundColor: Colors.black54),
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                if (list.length > 1) ...[
                  Positioned(
                    bottom: 20,
                    left: 0,
                    right: 0,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          style: IconButton.styleFrom(backgroundColor: Colors.black54),
                          onPressed: () => setModalState(() {
                            currentIdx = (currentIdx - 1 + list.length) % list.length;
                          }),
                          icon: const Icon(Icons.chevron_left, color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${currentIdx + 1} / ${list.length}',
                            style: const TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          style: IconButton.styleFrom(backgroundColor: Colors.black54),
                          onPressed: () => setModalState(() {
                            currentIdx = (currentIdx + 1) % list.length;
                          }),
                          icon: const Icon(Icons.chevron_right, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatMsgTime(int? ts, AppStrings t) {
    if (ts == null) return '';
    final now = DateTime.now();
    final diff = now.millisecondsSinceEpoch - ts;
    if (diff < 60000) return t.justNow;
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    final yest = now.subtract(const Duration(days: 1));
    if (dt.year == yest.year && dt.month == yest.month && dt.day == yest.day) {
      return t.yesterday;
    }
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }

  Future<void> _copyMessage(String msgId, String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copiedMsgId = msgId);
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted && _copiedMsgId == msgId) {
        setState(() => _copiedMsgId = null);
      }
    });
  }

  Future<void> _openEditMessageDialog(int msgIndex, ChatMessage msg) async {
    final lang = widget.authViewModel.lang;
    final t = AppStrings.of(lang);
    final ctrl = TextEditingController(text: msg.content);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.editMessage),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: t.inputHint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(t.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald),
            onPressed: () {
              final next = ctrl.text.trim();
              Navigator.pop(ctx);
              if (next.isNotEmpty && widget.authViewModel.serverOnline) {
                widget.chatViewModel.retryTurnAt(
                  msgIndex,
                  overrideContent: next,
                  lang: lang,
                  onNetworkFailure: () => widget.authViewModel.setServerOnline(false),
                );
              }
            },
            child: Text(t.send),
          ),
        ],
      ),
    );
  }

  Future<void> _openPhotoPicker() async {
    if (!widget.authViewModel.serverOnline) return;
    final t = AppStrings.of(widget.authViewModel.lang);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    t.photoSourceTitle,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined, color: AppTheme.emeraldLight),
                title: Text(t.takePhoto),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: AppTheme.emeraldLight),
                title: Text(t.importPhoto),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickPhoto(ImageSource.gallery);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _stopDictationCleanly() async {
    _dictationRunId += 1;
    _dictationBase = '';
    try {
      await _speech.cancel();
    } catch (_) {
      try {
        await _speech.stop();
      } catch (_) {}
    }
    if (mounted) setState(() => _isListening = false);
  }

  Future<void> _toggleDictation() async {
    final lang = widget.authViewModel.lang;
    final t = AppStrings.of(lang);

    if (_isListening) {
      await _stopDictationCleanly();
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
    final runId = ++_dictationRunId;
    final localeId = lang == 'en' ? 'en_US' : 'fr_FR';
    setState(() => _isListening = true);
    await _speech.listen(
      localeId: localeId,
      onResult: (result) {
        if (!mounted || runId != _dictationRunId) return;
        final spoken = result.recognizedWords.trim();
        final combined = (_dictationBase.isEmpty ? spoken : '$_dictationBase $spoken').trimLeft();
        final formatted = combined.isNotEmpty
            ? '${combined[0].toUpperCase()}${combined.substring(1)}'
            : '';
        _inputCtrl.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
        if (result.finalResult && mounted) {
          setState(() => _isListening = false);
        }
      },
    );
  }

  Future<void> _selectBestTtsVoice(String lang) async {
    final prefix = lang == 'en' ? 'en' : 'fr';
    try {
      await _tts.setLanguage(lang == 'en' ? 'en-US' : 'fr-FR');
      final voices = await _tts.getVoices;
      if (voices is List) {
        Map<String, String>? best;
        for (final v in voices) {
          if (v is! Map) continue;
          final locale = (v['locale'] ?? '').toString().toLowerCase();
          final name = (v['name'] ?? '').toString().toLowerCase();
          if (!locale.startsWith(prefix)) continue;
          if (locale == 'fr-fr' || locale == 'fr_fr' || name.contains('network') || name.contains('local')) {
            best = v.map((k, val) => MapEntry(k.toString(), val.toString()));
            if (name.contains('fra') || name.contains('fr-fr')) break;
          }
          best ??= v.map((k, val) => MapEntry(k.toString(), val.toString()));
        }
        if (best != null) {
          await _tts.setVoice(best);
        }
      }
    } catch (_) {}
  }

  Future<void> _stopSpeechCleanly() async {
    _speechRunId += 1;
    await _tts.stop();
    if (mounted) setState(() => _speakingMessageId = null);
  }

  Future<void> _toggleSpeakMessage(ChatMessage msg) async {
    if (_speakingMessageId == msg.id) {
      await _stopSpeechCleanly();
      return;
    }
    final runId = ++_speechRunId;
    await _tts.stop();
    final lang = widget.authViewModel.lang;
    final clean = stripMarkdownForSpeech(msg.content, lang: lang);
    final chunks = splitSpeechChunks(clean, maxLen: 220);
    if (chunks.isEmpty) return;

    await _selectBestTtsVoice(lang);
    await _tts.setVolume(1.0);
    await _tts.setSpeechRate(0.47);
    await _tts.setPitch(1.0);
    if (mounted) setState(() => _speakingMessageId = msg.id);

    for (final chunk in chunks) {
      if (!mounted || runId != _speechRunId) return;
      await _tts.speak(chunk);
    }
    if (mounted && runId == _speechRunId) {
      setState(() => _speakingMessageId = null);
    }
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
          textCapitalization: TextCapitalization.sentences,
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
    final currentLang = widget.authViewModel.lang;
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final t = AppStrings.of(currentLang);
          return AlertDialog(
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            title: Text(t.myProfile),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                  TextField(
                    controller: nomCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: t.lastName),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: prenomCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(labelText: t.firstName),
                  ),
                  const SizedBox(height: 12),
                  BirthDateField(
                    value: dobCtrl.text,
                    onChanged: (v) => setDialogState(() => dobCtrl.text = v),
                    lang: currentLang,
                    label: t.birthDate,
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
                    lang: currentLang,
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

  Future<void> _shareConversation(String title, List<ChatMessage> msgs) async {
    if (msgs.isEmpty) return;
    final authVm = widget.authViewModel;
    final lang = authVm.lang;
    final t = AppStrings.of(lang);
    if (!authVm.serverOnline) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t.shareOfflineErr)),
      );
      return;
    }

    final user = authVm.session!.user;
    final cacheKey =
        '$title::$lang::${msgs.map((m) => '${m.id}:${m.content.length}').join('|')}';
    var resolvedLink = _shareCache[cacheKey];
    var loading = resolvedLink == null;
    String? errorMsg;
    var copied = false;
    var dialogOpen = true;
    void Function(void Function())? refreshDialog;

    if (loading) {
      widget.chatViewModel
          .createShareLink(
            title: title,
            lang: lang,
            authorName: '${user.prenom} ${user.nom}'.trim(),
            messages: msgs,
          )
          .then((url) {
            _shareCache[cacheKey] = url;
            if (!dialogOpen || !mounted) return;
            refreshDialog?.call(() {
              resolvedLink = url;
              loading = false;
            });
          })
          .catchError((_) {
            if (!dialogOpen || !mounted) return;
            refreshDialog?.call(() {
              loading = false;
              errorMsg = t.shareUnavailable;
            });
          });
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          refreshDialog = setDialogState;
          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.share_outlined, size: 20, color: AppTheme.emeraldLight),
                const SizedBox(width: 8),
                Expanded(child: Text(t.shareTitle, style: const TextStyle(fontSize: 16))),
              ],
            ),
            content: loading
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(t.shareGenerating, style: const TextStyle(fontSize: 13))),
                    ],
                  )
                : errorMsg != null
                    ? Text(
                        errorMsg!,
                        style: const TextStyle(fontSize: 12.5, color: Colors.amber),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.shareDesc, style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                            ),
                            child: SelectableText(
                              resolvedLink!,
                              maxLines: 2,
                              style: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ),
            actions: [
              TextButton(
                onPressed: () {
                  dialogOpen = false;
                  Navigator.pop(ctx);
                },
                child: Text(t.close),
              ),
              if (!loading && resolvedLink != null) ...[
                OutlinedButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: resolvedLink!));
                    setDialogState(() => copied = true);
                  },
                  icon: Icon(copied ? Icons.check : Icons.copy, size: 16),
                  label: Text(copied ? t.linkCopied : t.copyLink),
                ),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppTheme.emerald),
                  onPressed: () async {
                    final link = resolvedLink!;
                    dialogOpen = false;
                    Navigator.pop(ctx);
                    try {
                      await _shareChannel.invokeMethod('shareText', {
                        'title': title,
                        'text': '$title\n$link',
                      });
                    } catch (_) {
                      await Clipboard.setData(ClipboardData(text: link));
                    }
                  },
                  icon: const Icon(Icons.send_outlined, size: 16),
                  label: Text(t.shareVia),
                ),
              ],
            ],
          );
        },
      ),
    );
    dialogOpen = false;
  }

  Future<void> _sendCurrentQuestion() async {
    if (!widget.authViewModel.serverOnline) return;
    if (_isListening) {
      await _stopDictationCleanly();
    }
    final lang = widget.authViewModel.lang;
    final t = AppStrings.of(lang);
    final raw = _inputCtrl.text.trim();
    final photosSnapshot = List<({String base64, Uint8List bytes})>.from(_pendingPhotos);
    if (raw.isEmpty && photosSnapshot.isEmpty) return;

    final question = raw.isNotEmpty ? raw : t.photoDefaultPrompt;
    _inputCtrl.clear();
    if (mounted) {
      setState(() {
        _pendingPhotos.clear();
      });
    }
    await widget.chatViewModel.sendQuestion(
      question,
      lang: lang,
      imagesBase64: [for (final p in photosSnapshot) p.base64],
      imageMime: photosSnapshot.isNotEmpty ? 'image/jpeg' : null,
      onNetworkFailure: () => widget.authViewModel.setServerOnline(false),
      onAbortedRestore: () {
        if (!mounted) return;
        if (raw.isNotEmpty && _inputCtrl.text.isEmpty) {
          _inputCtrl.text = raw;
        }
        if (photosSnapshot.isNotEmpty && _pendingPhotos.isEmpty) {
          setState(() {
            _pendingPhotos.addAll(photosSnapshot);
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
              if (!_showLibrary && vm.messages.isNotEmpty && authVm.serverOnline)
                IconButton(
                  icon: const Icon(Icons.share_outlined, size: 20),
                  tooltip: t.shareChat,
                  onPressed: () => _shareConversation(activeThreadTitle, vm.messages),
                ),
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
                                leading: vm.isThreadLoading(th.id)
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Icon(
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
                                    } else if (action == 'share') {
                                      Navigator.pop(context);
                                      await Future<void>.delayed(const Duration(milliseconds: 120));
                                      if (mounted) {
                                        await _shareConversation(th.title, th.messages);
                                      }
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
                                      value: 'share',
                                      enabled: authVm.serverOnline,
                                      child: Row(
                                        children: [
                                          const Icon(Icons.share_outlined, size: 17),
                                          const SizedBox(width: 10),
                                          Text(t.shareChat),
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
                                  final msgImgs = [
                                    for (final b64 in m.allImages) base64Decode(b64),
                                  ];
                                  final timeStr = _formatMsgTime(m.createdAt, t);
                                  return Align(
                                    alignment: Alignment.centerRight,
                                    child: Padding(
                                      padding: const EdgeInsets.only(bottom: 16),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            constraints: BoxConstraints(
                                              maxWidth: MediaQuery.of(context).size.width * 0.82,
                                            ),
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
                                                if (msgImgs.isNotEmpty) ...[
                                                  Wrap(
                                                    spacing: 8,
                                                    runSpacing: 8,
                                                    alignment: WrapAlignment.end,
                                                    children: [
                                                      for (var i = 0; i < msgImgs.length; i++)
                                                        GestureDetector(
                                                          onTap: () => _openPhotoViewer(msgImgs, i),
                                                          child: ClipRRect(
                                                            borderRadius: BorderRadius.circular(10),
                                                            child: Image.memory(
                                                              msgImgs[i],
                                                              width: msgImgs.length == 1 ? 150 : 96,
                                                              height: msgImgs.length == 1 ? 150 : 96,
                                                              fit: BoxFit.cover,
                                                            ),
                                                          ),
                                                        ),
                                                    ],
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
                                          const SizedBox(height: 4),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              if (timeStr.isNotEmpty)
                                                Padding(
                                                  padding: const EdgeInsets.only(right: 6),
                                                  child: Text(
                                                    timeStr,
                                                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                                                  ),
                                                ),
                                              InkWell(
                                                borderRadius: BorderRadius.circular(6),
                                                onTap: (vm.loading || !authVm.serverOnline)
                                                    ? null
                                                    : () => vm.retryTurnAt(
                                                          index,
                                                          lang: lang,
                                                          onNetworkFailure: () => authVm.setServerOnline(false),
                                                        ),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(5),
                                                  child: Icon(
                                                    Icons.refresh,
                                                    size: 16,
                                                    color: (vm.loading || !authVm.serverOnline)
                                                        ? Colors.grey.withValues(alpha: 0.4)
                                                        : Colors.grey,
                                                  ),
                                                ),
                                              ),
                                              InkWell(
                                                borderRadius: BorderRadius.circular(6),
                                                onTap: (vm.loading || !authVm.serverOnline)
                                                    ? null
                                                    : () => _openEditMessageDialog(index, m),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(5),
                                                  child: Icon(
                                                    Icons.edit_outlined,
                                                    size: 15.5,
                                                    color: (vm.loading || !authVm.serverOnline)
                                                        ? Colors.grey.withValues(alpha: 0.4)
                                                        : Colors.grey,
                                                  ),
                                                ),
                                              ),
                                              InkWell(
                                                borderRadius: BorderRadius.circular(6),
                                                onTap: () => _copyMessage(m.id, m.content),
                                                child: Padding(
                                                  padding: const EdgeInsets.all(5),
                                                  child: Icon(
                                                    _copiedMsgId == m.id ? Icons.check : Icons.copy_outlined,
                                                    size: 15.5,
                                                    color: _copiedMsgId == m.id
                                                        ? AppTheme.emeraldLight
                                                        : Colors.grey,
                                                  ),
                                                ),
                                              ),
                                            ],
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
                                              const SizedBox(height: 6),
                                              Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    tooltip: _copiedMsgId == m.id ? t.copiedMessage : t.copyMessage,
                                                    visualDensity: VisualDensity.compact,
                                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                    padding: const EdgeInsets.all(4),
                                                    icon: Icon(
                                                      _copiedMsgId == m.id ? Icons.check : Icons.copy_outlined,
                                                      size: 17,
                                                      color: _copiedMsgId == m.id
                                                          ? AppTheme.emeraldLight
                                                          : Colors.grey,
                                                    ),
                                                    onPressed: () => _copyMessage(m.id, m.content),
                                                  ),
                                                  IconButton(
                                                    tooltip: isSpeaking ? t.stopListen : t.listen,
                                                    visualDensity: VisualDensity.compact,
                                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                    padding: const EdgeInsets.all(4),
                                                    icon: Icon(
                                                      isSpeaking
                                                          ? Icons.stop_circle_outlined
                                                          : Icons.volume_up_outlined,
                                                      size: 18,
                                                      color: isSpeaking ? AppTheme.emeraldLight : Colors.grey,
                                                    ),
                                                    onPressed: () => _toggleSpeakMessage(m),
                                                  ),
                                                  IconButton(
                                                    tooltip: t.likeResponse,
                                                    visualDensity: VisualDensity.compact,
                                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                    padding: const EdgeInsets.all(4),
                                                    icon: Icon(
                                                      m.feedback == 'up'
                                                          ? Icons.thumb_up
                                                          : Icons.thumb_up_outlined,
                                                      size: 16.5,
                                                      color: m.feedback == 'up'
                                                          ? AppTheme.emeraldLight
                                                          : Colors.grey,
                                                    ),
                                                    onPressed: () => vm.toggleFeedback(m.id, 'up'),
                                                  ),
                                                  IconButton(
                                                    tooltip: t.dislikeResponse,
                                                    visualDensity: VisualDensity.compact,
                                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                    padding: const EdgeInsets.all(4),
                                                    icon: Icon(
                                                      m.feedback == 'down'
                                                          ? Icons.thumb_down
                                                          : Icons.thumb_down_outlined,
                                                      size: 16.5,
                                                      color: m.feedback == 'down'
                                                          ? Colors.redAccent
                                                          : Colors.grey,
                                                    ),
                                                    onPressed: () => vm.toggleFeedback(m.id, 'down'),
                                                  ),
                                                  IconButton(
                                                    tooltip: t.retryMessage,
                                                    visualDensity: VisualDensity.compact,
                                                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                                    padding: const EdgeInsets.all(4),
                                                    icon: Icon(
                                                      Icons.refresh,
                                                      size: 17.5,
                                                      color: (vm.loading || !authVm.serverOnline)
                                                          ? Colors.grey.withValues(alpha: 0.4)
                                                          : Colors.grey,
                                                    ),
                                                    onPressed: (vm.loading || !authVm.serverOnline)
                                                        ? null
                                                        : () => vm.retryTurnAt(
                                                              index,
                                                              lang: lang,
                                                              onNetworkFailure: () => authVm.setServerOnline(false),
                                                            ),
                                                  ),
                                                ],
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
                          if (_pendingPhotos.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    height: 82,
                                    child: ListView.separated(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: _pendingPhotos.length,
                                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                                      itemBuilder: (_, idx) {
                                        final ph = _pendingPhotos[idx];
                                        return Padding(
                                          padding: const EdgeInsets.only(top: 6, right: 6, bottom: 4),
                                          child: Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              GestureDetector(
                                                onTap: () => _openPhotoViewer(
                                                  [for (final p in _pendingPhotos) p.bytes],
                                                  idx,
                                                  isPending: true,
                                                ),
                                                child: ClipRRect(
                                                  borderRadius: BorderRadius.circular(12),
                                                  child: Image.memory(
                                                    ph.bytes,
                                                    width: 66,
                                                    height: 66,
                                                    fit: BoxFit.cover,
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                bottom: -5,
                                                right: -5,
                                                child: GestureDetector(
                                                  onTap: () => _rotatePendingPhoto(idx),
                                                  child: Container(
                                                    width: 22,
                                                    height: 22,
                                                    decoration: const BoxDecoration(
                                                      color: AppTheme.emerald,
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: const Icon(Icons.rotate_right, size: 13, color: Colors.white),
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                top: -6,
                                                right: -6,
                                                child: GestureDetector(
                                                  onTap: () => setState(() {
                                                    _pendingPhotos.removeAt(idx);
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
                                        );
                                      },
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2, left: 2),
                                    child: Text(
                                      t.maxPhotosHint(_pendingPhotos.length),
                                      style: const TextStyle(fontSize: 11, color: Colors.grey),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Container(
                            decoration: BoxDecoration(
                              color: Theme.of(context).inputDecorationTheme.fillColor,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: widget.isDark
                                    ? AppTheme.nightBorder
                                    : const Color(0xFFD9D6CA),
                              ),
                            ),
                            padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextField(
                                  controller: _inputCtrl,
                                  enabled: authVm.serverOnline,
                                  minLines: 1,
                                  maxLines: 6,
                                  keyboardType: TextInputType.multiline,
                                  textCapitalization: TextCapitalization.sentences,
                                  textInputAction: TextInputAction.newline,
                                  decoration: InputDecoration(
                                    hintText: authVm.serverOnline ? t.inputHint : t.offlineInputHint,
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 6,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    IconButton.outlined(
                                      tooltip: t.photoSourceTitle,
                                      visualDensity: VisualDensity.compact,
                                      onPressed: (vm.loading || !authVm.serverOnline || _pendingPhotos.length >= 10)
                                          ? null
                                          : _openPhotoPicker,
                                      icon: const Icon(Icons.add, size: 20),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: DropdownButtonFormField<String>(
                                        initialValue: vm.lawFilter ?? '',
                                        isExpanded: true,
                                        isDense: true,
                                        decoration: const InputDecoration(
                                          contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        ),
                                        items: [
                                          DropdownMenuItem(value: '', child: Text(t.allLaws, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5))),
                                          DropdownMenuItem(value: 'CODE-DU-NUMERIQUE', child: Text(t.law2017, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5))),
                                          DropdownMenuItem(value: 'LOI-2020-35-CODE-NUMERIQUE', child: Text(t.law2020, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5))),
                                          DropdownMenuItem(value: 'le-nouveau-code-penal-2018', child: Text(t.law2018, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5))),
                                        ],
                                        onChanged: vm.setLawFilter,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    IconButton.outlined(
                                      tooltip: _isListening ? t.stopDictate : t.dictate,
                                      visualDensity: VisualDensity.compact,
                                      style: _isListening
                                          ? IconButton.styleFrom(
                                              backgroundColor: Colors.redAccent.withValues(alpha: 0.16),
                                              foregroundColor: Colors.redAccent,
                                            )
                                          : null,
                                      onPressed: (vm.loading || !authVm.serverOnline) ? null : _toggleDictation,
                                      icon: Icon(_isListening ? Icons.mic_off : Icons.mic, size: 20),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton.filled(
                                      visualDensity: VisualDensity.compact,
                                      style: IconButton.styleFrom(backgroundColor: AppTheme.emerald),
                                      onPressed: (vm.loading || !authVm.serverOnline) ? null : _sendCurrentQuestion,
                                      icon: const Icon(Icons.send, size: 19, color: Colors.white),
                                    ),
                                  ],
                                ),
                              ],
                            ),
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
