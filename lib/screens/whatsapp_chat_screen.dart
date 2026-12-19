import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show Bidi, DateFormat;
import 'package:just_audio/just_audio.dart';
import 'package:open_filex/open_filex.dart';

import '../core/api.dart';
import '../core/copy.dart';
import '../core/realtime.dart';
import '../widgets/image_attach.dart';
import 'driver_leads_screen.dart';
import 'user_profile_screen.dart';
import 'whatsapp_start_screen.dart';

const _muted = Color(0xFF667781);
const _green = Color(0xFF128C7E);
final _stamp = DateFormat('yyyy/MM/dd HH:mm');

/// Above the reply box; the first two open the right store for the phone.
/// Also on the dashboard: LINKS in whatsapp-chat.js.
const _quickLinks = {
  'تطبيق السائق': 'https://rocab.arttech.ps/driver',
  'تطبيق الراكب': 'https://rocab.arttech.ps/app',
  'موقع رُكّاب': 'https://rocab.arttech.ps',
};

String _errText(Object e) => e.toString().replaceFirst('Exception: ', '');

/// One WhatsApp conversation. Free text within 24 hours of the contact's last
/// message; after that only an approved template can be sent.
class WhatsAppChatScreen extends StatefulWidget {
  final String chatKey;
  final String title;
  const WhatsAppChatScreen(
      {super.key, required this.chatKey, required this.title});

  /// Conversations on the navigation stack, the visible one last, so a tapped
  /// notification does not open the same one twice.
  static final List<String> openKeys = [];

  @override
  State<WhatsAppChatScreen> createState() => _WhatsAppChatScreenState();
}

class _WhatsAppChatScreenState extends State<WhatsAppChatScreen>
    with WidgetsBindingObserver {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  /// Created by the first voice note played.
  AudioPlayer? _player;
  WaChat? _chat;
  String? _error;
  bool _sending = false;
  /// Bumped on each load so a slow older response is dropped.
  int _gen = 0;
  Timer? _poll;
  final List<StreamSubscription> _subs = [];
  /// The voice note loaded in [_player].
  int? _playingId;
  /// The file being downloaded.
  int? _fetchingId;

  String get _key => widget.chatKey;

  @override
  void initState() {
    super.initState();
    WhatsAppChatScreen.openKeys.add(_key);
    WidgetsBinding.instance.addObserver(this);
    _load();
    _subs.add(Realtime.instance.onWhatsApp.listen((_) => _load()));
    _subs.add(Realtime.instance.onResync.listen((_) => _load()));
    // Safety net when the socket is down.
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Realtime.instance.ensureConnected();
      _load();
    }
  }

  @override
  void dispose() {
    WhatsAppChatScreen.openKeys.remove(_key);
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    _poll?.cancel();
    _player?.dispose().ignore();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Someone is really looking: app in front and no other screen on top.
  bool get _visible {
    final state = WidgetsBinding.instance.lifecycleState;
    return (state == null || state == AppLifecycleState.resumed) &&
        (ModalRoute.of(context)?.isCurrent ?? true);
  }

  Future<void> _load() async {
    final gen = ++_gen;
    try {
      final chat = await Api.waChat(_key);
      if (!mounted || gen != _gen) return;
      setState(() {
        _chat = chat;
        _error = null;
      });
      if (_visible && chat.messages.any((m) => m.unseen)) {
        Api.waSeen(_key).ignore();
      }
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() => _error = _errText(e));
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  /// Runs one request, then reloads: a message Meta refused is in the chat with
  /// its reason.
  Future<bool> _run(Future<void> Function() request) async {
    if (_sending) return false;
    setState(() => _sending = true);
    var ok = false;
    try {
      await request();
      ok = true;
    } catch (e) {
      _snack(_errText(e));
    }
    if (mounted) {
      setState(() => _sending = false);
      await _load();
      if (mounted && _scroll.hasClients) _scroll.jumpTo(0);
    }
    return ok;
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    await _run(() async {
      await Api.waSend(_key, text);
      // Only what was sent: they may already be typing the next one.
      if (mounted && _input.text.trim() == text) _input.clear();
    });
  }

  Future<void> _sendImage() async {
    if (_sending) return;
    final typed = _input.text;
    final (File, String)? picked;
    try {
      picked = await pickImageWithCaption(context, typed,
          maxCaptionLength: Api.waMaxCaption);
    } catch (_) {
      _snack('تعذر الوصول إلى الصور، تحقق من الأذونات');
      return;
    }
    if (picked == null || !mounted) return;
    final (file, caption) = picked;
    await _run(() async {
      await Api.waSendImage(_key, file, caption);
      // The typed text went out as the caption.
      if (mounted && _input.text == typed) _input.clear();
    });
  }

  Future<void> _chooseTemplate() async {
    final c = _chat?.contact;
    if (c == null) return;
    final key = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) =>
            WhatsAppStartScreen(mobile: '+${c.waId}', name: c.name ?? '')));
    if (key == null || !mounted) return;
    // The number can be changed in that screen.
    if (key == _key) {
      _load();
    } else {
      Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => WhatsAppChatScreen(chatKey: key, title: 'واتساب')));
    }
  }

  Future<void> _addLead() async {
    final c = _chat?.contact;
    if (c == null) return;
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => _AddLeadDialog(name: c.name ?? ''),
    );
    if (result == null || !mounted) return;
    if (await _run(() => Api.waAddLead(_key, result.$1, result.$2))) {
      _snack('أُضيف إلى السائقين المحتملين');
    }
  }

  // ------------------------------------------------------------ files

  /// What may be handed to another app. Strangers send these files, so
  /// anything else (an apk, a web page) is not opened.
  static const _types = {
    'audio/ogg': 'ogg', 'audio/mpeg': 'mp3', 'audio/mp4': 'm4a',
    'audio/aac': 'aac', 'audio/amr': 'amr', 'video/mp4': 'mp4',
    'video/3gpp': '3gp', 'image/jpeg': 'jpg', 'image/png': 'png',
    'image/webp': 'webp',
  };
  static const _documents = {
    'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'txt', 'csv',
  };

  /// Downloads a message's file into the app's cache; null when its type is
  /// not one we open.
  Future<File?> _fetch(WaMessage m) async {
    final dir = Directory('${Directory.systemTemp.path}/whatsapp');
    await dir.create(recursive: true);
    final base = '${Uri.parse(Api.waMediaUrl(m.id)).host}-${m.id}';
    for (final ext in {..._types.values, ..._documents}) {
      final cached = File('${dir.path}/$base.$ext');
      if (await cached.exists()) return cached;
    }
    final r = await Api.waMedia(m.id);
    final type = (r.headers['content-type'] ?? '').split(';').first.trim();
    final name = (m.fileName ?? '').toLowerCase();
    final ext = _types[type] ??
        _documents.where((e) => name.endsWith('.$e')).firstOrNull;
    if (ext == null) return null;
    // Renamed when complete, so a cut write is never taken for the file.
    final part =
        await File('${dir.path}/$base.part').writeAsBytes(r.bodyBytes);
    return part.rename('${dir.path}/$base.$ext');
  }

  Future<void> _withFile(WaMessage m, Future<void> Function(File) use) async {
    if (_fetchingId != null) return;
    setState(() => _fetchingId = m.id);
    try {
      final file = await _fetch(m);
      if (!mounted) return;
      if (file == null) {
        _snack('هذا النوع من الملفات يُفتح من لوحة التحكم فقط');
      } else {
        await use(file);
      }
    } on SessionExpiredException catch (e) {
      _snack(e.toString());
    } catch (_) {
      _snack('تعذر فتح الملف');
    } finally {
      if (mounted) setState(() => _fetchingId = null);
    }
  }

  AudioPlayer _createPlayer() {
    final player = AudioPlayer();
    _subs.add(player.playerStateStream.listen((s) {
      if (s.processingState == ProcessingState.completed) {
        player.pause();
        player.seek(Duration.zero);
      }
      if (mounted) setState(() {});
    }, onError: (_) {}));
    return player;
  }

  Future<void> _toggleVoice(WaMessage m) async {
    final current = _player;
    if (current != null && _playingId == m.id) {
      if (current.playing) {
        await current.pause();
      } else {
        current.play().ignore();
      }
      return;
    }
    await _withFile(m, (file) async {
      final player = _player ??= _createPlayer();
      await player.setFilePath(file.path);
      if (!mounted) return;
      setState(() => _playingId = m.id);
      player.play().ignore(); // completes only when the note ends
    });
  }

  Future<void> _openFile(WaMessage m) => _withFile(m, (file) async {
        final r = await OpenFilex.open(file.path);
        if (r.type != ResultType.done) _snack('لا يوجد تطبيق لفتح هذا الملف');
      });

  void _openImage(WaMessage m) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black),
        body: Center(
          child: InteractiveViewer(
            maxScale: 5,
            child: Image.network(Api.waMediaUrl(m.id), headers: Api.authHeader),
          ),
        ),
      ),
    ));
  }

  // ------------------------------------------------------------ build

  void _onMenu(String v) {
    final c = _chat!.contact;
    switch (v) {
      case 'copy':
        copyToClipboard(context, '+${c.waId}', what: 'الرقم');
      case 'driver' || 'rider':
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => UserProfileScreen(
                userId: v == 'driver' ? c.driverId! : c.riderId!,
                userType: v,
                name: c.title)));
      case 'lead':
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) =>
                DriverLeadDetailScreen(id: c.leadId!, title: c.title)));
      case 'add':
        _addLead();
    }
  }

  @override
  Widget build(BuildContext context) {
    final chat = _chat;
    final c = chat?.contact;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(c?.title ?? widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17)),
            if (c != null)
              Text(
                  [
                    if ((c.name ?? '').isNotEmpty) c.number,
                    c.info,
                  ].join(' • '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
          if (c != null)
            PopupMenuButton<String>(
              onSelected: _onMenu,
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'copy', child: Text('نسخ الرقم')),
                if (c.driverId != null)
                  const PopupMenuItem(
                      value: 'driver', child: Text('ملف السائق')),
                if (c.riderId != null)
                  const PopupMenuItem(
                      value: 'rider', child: Text('ملف الراكب')),
                if (c.leadId != null)
                  const PopupMenuItem(
                      value: 'lead', child: Text('السائق المحتمل')),
                if (c.canAddLead)
                  const PopupMenuItem(
                      value: 'add', child: Text('إضافة كسائق محتمل')),
              ],
            ),
        ],
      ),
      body: Container(
        color: const Color(0xFFECE5DD),
        child: Column(children: [
          if (_error != null && chat != null)
            Container(
              width: double.infinity,
              color: Colors.red.shade50,
              padding: const EdgeInsets.all(6),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.red, fontSize: 12)),
            ),
          Expanded(child: _messages(chat)),
          if (chat != null)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: chat.canSendText
                    ? Column(mainAxisSize: MainAxisSize.min, children: [
                        _links(),
                        _composer(),
                      ])
                    : _closedWindow(chat),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _messages(WaChat? chat) {
    if (chat == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Text(_error!),
                TextButton(
                    onPressed: () {
                      setState(() => _error = null);
                      _load();
                    },
                    child: const Text('إعادة المحاولة')),
              ]),
      );
    }
    if (chat.messages.isEmpty) {
      return const Center(
          child: Text('لا توجد رسائل بعد', style: TextStyle(color: _muted)));
    }
    final items = chat.messages.reversed.toList();
    // Reversed: opens on the newest message and keeps its place on refresh.
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      padding: const EdgeInsets.all(10),
      itemCount: items.length,
      itemBuilder: (context, i) => _bubble(items[i]),
    );
  }

  Widget _bubble(WaMessage m) {
    final maxWidth = MediaQuery.of(context).size.width * 0.78;
    return Align(
      key: ValueKey(m.id),
      alignment: m.fromUs ? Alignment.centerLeft : Alignment.centerRight,
      child: GestureDetector(
        onLongPress:
            m.body.isEmpty ? null : () => copyToClipboard(context, m.body),
        child: Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
          constraints: BoxConstraints(maxWidth: maxWidth),
          decoration: BoxDecoration(
            color: m.fromUs ? const Color(0xFFDCF8C6) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: const [
              BoxShadow(
                  color: Colors.black12, blurRadius: 1, offset: Offset(0, 1)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (m.hasMedia) _media(m, maxWidth - 20),
              if (m.body.isNotEmpty)
                Text(m.body,
                    textDirection: Bidi.detectRtlDirectionality(m.body)
                        ? TextDirection.rtl
                        : TextDirection.ltr,
                    style: const TextStyle(
                        fontSize: 15, color: Color(0xFF111B21))),
              const SizedBox(height: 2),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  Text(
                      [
                        if (m.createdAt != null) _stamp.format(m.createdAt!),
                        if (m.fromUs && (m.createdBy ?? '').isNotEmpty)
                          m.createdBy!,
                      ].join(' • '),
                      style: const TextStyle(fontSize: 10.5, color: _muted)),
                  if (m.fromUs) _tick(m.status),
                ],
              ),
              if ((m.error ?? '').isNotEmpty)
                Text(m.error!,
                    style: const TextStyle(fontSize: 12, color: Colors.red)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tick(String status) {
    final (icon, color, label) = switch (status) {
      'read' => (Icons.done_all, const Color(0xFF53BDEB), 'قُرئت'),
      'delivered' => (Icons.done_all, const Color(0xFF8696A0), 'وصلت'),
      'failed' => (Icons.error_outline, Colors.red, 'فشلت'),
      'sending' => (Icons.schedule, const Color(0xFF8696A0), 'جارِ الإرسال'),
      _ => (Icons.done, const Color(0xFF8696A0), 'أُرسلت'),
    };
    return Icon(icon, size: 14, color: color, semanticLabel: label);
  }

  Widget _media(WaMessage m, double width) {
    if (m.isImage) {
      final size = m.type == 'sticker' ? 130.0 : width;
      return GestureDetector(
        onTap: () => _openImage(m),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Image.network(
            Api.waMediaUrl(m.id),
            headers: Api.authHeader,
            width: size,
            fit: BoxFit.cover,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : SizedBox(
                    width: size,
                    height: size * 0.75,
                    child: const Center(
                        child: CircularProgressIndicator(strokeWidth: 2))),
            errorBuilder: (_, _, _) => SizedBox(
                width: size,
                height: 100,
                child: const Center(
                    child: Icon(Icons.broken_image_outlined, color: _muted))),
          ),
        ),
      );
    }
    final fetching = _fetchingId == m.id;
    if (m.isAudio) return _voice(m, fetching);
    final video = m.type == 'video';
    return InkWell(
      onTap: () => _openFile(m),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (fetching)
            const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(
                video
                    ? Icons.play_circle_outline
                    : Icons.insert_drive_file_outlined,
                size: 26,
                color: _green),
          const SizedBox(width: 8),
          Flexible(
              child: Text(m.fileName ?? (video ? 'فيديو' : 'ملف'),
                  maxLines: 2, overflow: TextOverflow.ellipsis)),
        ]),
      ),
    );
  }

  Widget _voice(WaMessage m, bool fetching) {
    final player = _playingId == m.id ? _player : null;
    final playing = player?.playing ?? false;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(
        tooltip: playing ? 'إيقاف' : 'تشغيل',
        onPressed: fetching ? null : () => _toggleVoice(m),
        icon: fetching
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(playing ? Icons.pause_circle : Icons.play_circle,
                size: 34, color: _green),
      ),
      if (player == null)
        const Text('رسالة صوتية')
      else
        Flexible(
          child: StreamBuilder<Duration>(
            stream: player.positionStream,
            builder: (_, snap) {
              final total = player.duration ?? Duration.zero;
              final at = snap.data ?? Duration.zero;
              final max = total.inMilliseconds.toDouble();
              return Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: SizedBox(
                    width: 150,
                    child: Slider(
                      max: max > 0 ? max : 1,
                      value: max > 0
                          ? at.inMilliseconds.toDouble().clamp(0, max)
                          : 0,
                      onChanged: max > 0
                          ? (v) =>
                              player.seek(Duration(milliseconds: v.round()))
                          : null,
                    ),
                  ),
                ),
                Text(_mmss(total > at ? total - at : Duration.zero),
                    style: const TextStyle(fontSize: 12, color: _muted)),
              ]);
            },
          ),
        ),
    ]);
  }

  static String _mmss(Duration d) =>
      '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  /// Puts a link in the reply box, not sent, so some words can be added.
  void _insertLink(String url) {
    final value = _input.value;
    final at = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final before = at.textBefore(value.text), after = at.textAfter(value.text);
    final start = before.isEmpty || before.trimRight() != before
        ? '$before$url'
        : '$before\n$url';
    _input.value = TextEditingValue(
      text: after.isEmpty || after.trimLeft() != after
          ? '$start$after'
          : '$start\n$after',
      selection: TextSelection.collapsed(offset: start.length),
    );
  }

  Widget _links() => Align(
        alignment: AlignmentDirectional.centerStart,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final MapEntry(key: label, value: url) in _quickLinks.entries)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ActionChip(
                  label: Text(label),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: Colors.white,
                  onPressed: () => _insertLink(url),
                ),
              ),
          ]),
        ),
      );

  Widget _composer() => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Material(
              color: Colors.white,
              elevation: 1,
              borderRadius: BorderRadius.circular(24),
              child: TextField(
                controller: _input,
                minLines: 1,
                maxLines: 5,
                maxLength: 4096,
                decoration: InputDecoration(
                  suffixIcon: IconButton(
                    tooltip: 'إرسال صورة',
                    onPressed: _sending ? null : _sendImage,
                    icon: const Icon(Icons.photo_camera_outlined, color: _muted),
                  ),
                  hintText: 'اكتب ردك…',
                  counterText: '',
                  border: InputBorder.none,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          FloatingActionButton.small(
            heroTag: 'wa-send',
            tooltip: 'إرسال',
            onPressed: _sending ? null : _send,
            shape: const CircleBorder(),
            child: _sending
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.send),
          ),
        ],
      );

  /// More than 24 hours since the contact wrote (or they never did).
  Widget _closedWindow(WaChat chat) {
    final opening = chat.template;
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'الكتابة الحرة تُفتح لمدة 24 ساعة بعد رد الشخص. ابدأ بقالب معتمد:',
                style: TextStyle(fontSize: 12.5, color: _muted)),
            const SizedBox(height: 8),
            if (opening != null) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 130),
                child: SingleChildScrollView(child: Text(opening)),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _sending
                    ? null
                    : () => _run(() => Api.waSendLeadTemplate(_key)),
                child: const Text('إرسال رسالة البداية'),
              ),
            ],
            OutlinedButton(
                onPressed: _sending ? null : _chooseTemplate,
                child: Text(opening == null ? 'اختيار قالب' : 'قالب آخر')),
          ],
        ),
      ),
    );
  }
}

/// Name and vehicle type of a new driver lead.
class _AddLeadDialog extends StatefulWidget {
  final String name;
  const _AddLeadDialog({required this.name});

  @override
  State<_AddLeadDialog> createState() => _AddLeadDialogState();
}

class _AddLeadDialogState extends State<_AddLeadDialog> {
  late final _name = TextEditingController(text: widget.name);
  String _type = 'taxi';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = _name.text.trim();
    return AlertDialog(
      title: const Text('إضافة كسائق محتمل'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(
          controller: _name,
          maxLength: 150,
          onChanged: (_) => setState(() {}),
          decoration:
              const InputDecoration(labelText: 'الاسم', counterText: ''),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, children: [
          for (final e in leadTypeLabels.entries)
            ChoiceChip(
              label: Text(e.value),
              selected: _type == e.key,
              onSelected: (_) => setState(() => _type = e.key),
            ),
        ]),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء')),
        FilledButton(
            onPressed: name.isEmpty
                ? null
                : () => Navigator.pop(context, (name, _type)),
            child: const Text('إضافة')),
      ],
    );
  }
}
