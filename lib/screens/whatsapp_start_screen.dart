import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';

/// Opens a WhatsApp conversation with anyone: a number (or a driver, lead or
/// rider found by name) and an approved template. Pops the conversation key
/// once the message is sent.
class WhatsAppStartScreen extends StatefulWidget {
  final String mobile;
  final String name;
  const WhatsAppStartScreen({super.key, this.mobile = '', this.name = ''});

  @override
  State<WhatsAppStartScreen> createState() => _WhatsAppStartScreenState();
}

class _WhatsAppStartScreenState extends State<WhatsAppStartScreen> {
  late final _to = TextEditingController(text: widget.mobile);
  late String _personName = widget.name;
  List<WaPerson> _people = const [];
  Timer? _debounce;
  int _seq = 0;

  List<WaTemplate>? _templates;
  String? _templatesError;
  WaTemplate? _template;
  /// One per template variable; the spare ones of a shorter template are kept.
  final List<TextEditingController> _values = [];
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _loadTemplates();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _to.dispose();
    for (final c in _values) {
      c.dispose();
    }
    super.dispose();
  }

  String _text(Object e) => e.toString().replaceFirst('Exception: ', '');

  Future<void> _loadTemplates() async {
    if (_templatesError != null) setState(() => _templatesError = null);
    try {
      final items = await Api.waTemplates();
      if (!mounted) return;
      setState(() => _templates = items);
      if (items.isNotEmpty) _select(items.first);
    } catch (e) {
      if (mounted) setState(() => _templatesError = _text(e));
    }
  }

  /// {{1}} is the name in our templates, so it starts with the chosen person's.
  void _select(WaTemplate t) => setState(() {
        _template = t;
        while (_values.length < t.variables) {
          _values.add(TextEditingController(
              text: _values.isEmpty ? _personName : ''));
        }
      });

  List<String> get _filled => [
        for (final c in _values.take(_template?.variables ?? 0)) c.text.trim(),
      ];

  void _onToChanged(String text) {
    setState(() {}); // the send button depends on it
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      final seq = ++_seq;
      final q = text.trim();
      var items = const <WaPerson>[];
      try {
        if (q.length >= 3) items = await Api.waPeople(q);
      } catch (_) {
        // The number can still be typed in full.
      }
      if (mounted && seq == _seq) setState(() => _people = items);
    });
  }

  void _pick(WaPerson p) {
    _debounce?.cancel();
    _seq++;
    setState(() {
      _to.text = p.mobile;
      _personName = p.name;
      _people = const [];
      if (_values.isNotEmpty) _values.first.text = p.name;
    });
    FocusScope.of(context).unfocus();
  }

  Future<void> _send() async {
    final t = _template;
    if (t == null || _sending) return;
    setState(() => _sending = true);
    try {
      final key = await Api.waStart(_to.text.trim(), t, _filled);
      if (mounted) Navigator.of(context).pop(key);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_text(e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _template != null &&
        _to.text.trim().isNotEmpty &&
        _filled.every((v) => v.isNotEmpty);
    return Scaffold(
      appBar: AppBar(title: const Text('محادثة واتساب جديدة')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _to,
            onChanged: _onToChanged,
            decoration: InputDecoration(
              labelText: 'إلى',
              hintText: 'رقم الهاتف أو الاسم',
              helperText: 'لرقم من خارج فلسطين اكتب مقدمة الدولة',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          for (final p in _people)
            ListTile(
              dense: true,
              title: Text(p.name.isEmpty ? '—' : p.name),
              subtitle: Text('${p.kind} • ${p.mobile}'),
              trailing: const Icon(Icons.north_west, size: 16),
              onTap: () => _pick(p),
            ),
          const SizedBox(height: 16),
          ..._templateSection(),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: ready && !_sending ? _send : null,
            icon: _sending
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send),
            label: const Text('إرسال'),
          ),
          const SizedBox(height: 8),
          const Text(
            'أول رسالة تكون من قالب معتمد من واتساب. بعد رد الشخص يمكنك الكتابة بحرية لمدة 24 ساعة.',
            style: TextStyle(fontSize: 12, color: Color(0xFF667781)),
          ),
        ],
      ),
    );
  }

  List<Widget> _templateSection() {
    if (_templatesError != null) {
      return [
        Text(_templatesError!, style: const TextStyle(color: Colors.red)),
        TextButton(
            onPressed: _loadTemplates, child: const Text('إعادة المحاولة')),
      ];
    }
    final templates = _templates;
    if (templates == null) {
      return const [Center(child: CircularProgressIndicator())];
    }
    final t = _template;
    if (t == null) return const [Text('لا يوجد قالب معتمد بعد.')];
    return [
      const Text('الرسالة', style: TextStyle(fontWeight: FontWeight.w600)),
      RadioGroup<WaTemplate>(
        groupValue: t,
        onChanged: (v) {
          if (v != null) _select(v);
        },
        child: Column(children: [
          for (final x in templates)
            RadioListTile<WaTemplate>(
              contentPadding: EdgeInsets.zero,
              value: x,
              title: Text(x.body,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14)),
            ),
        ]),
      ),
      for (var i = 0; i < t.variables; i++)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
            controller: _values[i],
            maxLength: 200,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: i == 0 ? 'الاسم' : 'النص ${i + 1}',
              counterText: '',
              isDense: true,
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: const Color(0xFFDCF8C6),
            borderRadius: BorderRadius.circular(12)),
        child: Text(t.fill(_filled)),
      ),
    ];
  }
}
