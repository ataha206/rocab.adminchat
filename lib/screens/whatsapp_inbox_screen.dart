import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api.dart';
import '../core/realtime.dart';
import 'whatsapp_chat_screen.dart';
import 'whatsapp_start_screen.dart';

const _muted = Color(0xFF667781);
const _unreadGreen = Color(0xFF25D366);

/// The WhatsApp inbox (/admin/whatsapp): every conversation on our number,
/// search, filters and starting a conversation with a template.
class WhatsAppInboxScreen extends StatefulWidget {
  const WhatsAppInboxScreen({super.key});

  @override
  State<WhatsAppInboxScreen> createState() => _WhatsAppInboxScreenState();
}

class _WhatsAppInboxScreenState extends State<WhatsAppInboxScreen>
    with WidgetsBindingObserver {
  static const int _pageSize = 50;

  final _search = TextEditingController();
  List<WaConversation> _items = const [];
  int _total = 0;
  int _take = _pageSize;
  bool _unreadOnly = false;
  /// The contact wrote last and we have not answered.
  bool _unansweredOnly = false;
  bool _loading = true;
  String? _error;
  /// Bumped on each load so a slow older response is dropped.
  int _gen = 0;
  Timer? _debounce;
  Timer? _poll;
  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _subs.add(Realtime.instance.onWhatsApp.listen((_) => _load()));
    _subs.add(Realtime.instance.onResync.listen((_) => _load()));
    // Safety net when the socket is down.
    _poll = Timer.periodic(const Duration(seconds: 30), (_) => _load());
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
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    _debounce?.cancel();
    _poll?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final gen = ++_gen;
    try {
      final (total, items) = await Api.waConversations(
          query: _search.text.trim(),
          unread: _unreadOnly,
          unanswered: _unansweredOnly,
          take: _take);
      if (!mounted || gen != _gen) return;
      setState(() {
        _total = total;
        _items = items;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || gen != _gen) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  void _reset() {
    _take = _pageSize;
    _load();
  }

  Future<void> _open(String key, String title) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WhatsAppChatScreen(chatKey: key, title: title)));
    if (mounted) _load();
  }

  Future<void> _startNew() async {
    final key = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const WhatsAppStartScreen()));
    if (key != null && mounted) await _open(key, 'واتساب');
  }

  /// Today: the time. Otherwise the date.
  String _when(DateTime? d) {
    if (d == null) return '';
    final now = DateTime.now();
    final today = d.year == now.year && d.month == now.month && d.day == now.day;
    return DateFormat(today ? 'HH:mm' : 'yyyy/MM/dd').format(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('واتساب')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _startNew,
        icon: const Icon(Icons.add_comment_outlined),
        label: const Text('محادثة جديدة'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (_) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 400), _reset);
              },
              decoration: InputDecoration(
                hintText: 'بحث بالاسم أو الرقم',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(spacing: 8, children: [
              FilterChip(
                label: const Text('غير مقروء'),
                selected: _unreadOnly,
                onSelected: (v) {
                  setState(() => _unreadOnly = v);
                  _reset();
                },
              ),
              FilterChip(
                label: const Text('لم يُرد عليها'),
                selected: _unansweredOnly,
                onSelected: (v) {
                  setState(() => _unansweredOnly = v);
                  _reset();
                },
              ),
            ]),
          ]),
        ),
        // A failed refresh keeps the list and says so.
        if (_error != null && _items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(_error!,
                style: const TextStyle(color: Colors.red, fontSize: 12)),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(onRefresh: _load, child: _list()),
        ),
      ]),
    );
  }

  Widget _list() {
    if (_items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 120),
          Center(
            child: Text(
                _error ??
                    (_unansweredOnly
                        ? 'لا محادثات بانتظار رد'
                        : _unreadOnly
                            ? 'لا رسائل غير مقروءة'
                            : 'لا توجد محادثات'),
                style: const TextStyle(color: _muted)),
          ),
        ],
      );
    }
    final more = _total > _items.length;
    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 90),
      itemCount: _items.length + (more ? 1 : 0),
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        if (i == _items.length) {
          return TextButton(
            onPressed: () {
              _take += _pageSize;
              _load();
            },
            child: const Text('عرض المزيد'),
          );
        }
        final c = _items[i];
        final unread = c.unread > 0;
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: c.contact.driverId != null
                ? Colors.indigo.shade100
                : Colors.teal.shade100,
            child: Icon(
                c.contact.driverId != null || c.contact.leadId != null
                    ? Icons.local_taxi
                    : Icons.person,
                size: 20),
          ),
          title: Text(c.contact.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(c.contact.info,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      const TextStyle(fontSize: 12, color: Color(0xFF128C7E))),
              Text('${c.lastFromUs ? 'أنت: ' : ''}${c.lastBody}',
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
          isThreeLine: true,
          trailing: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(_when(c.lastAt),
                  style: TextStyle(
                      fontSize: 12,
                      color: unread ? _unreadGreen : Colors.grey)),
              const SizedBox(height: 4),
              if (unread)
                Badge(
                    backgroundColor: _unreadGreen, label: Text('${c.unread}')),
            ],
          ),
          onTap: () => _open(c.key, c.contact.title),
        );
      },
    );
  }
}
