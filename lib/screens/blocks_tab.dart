import 'package:flutter/material.dart';

import '../core/api.dart';
import 'new_chat_screen.dart';

/// "المحظورون" tab of the user profile. Driver profile → riders who blocked
/// him (their rides are never offered to him); rider profile → drivers he
/// blocked. Add picks the other side with the user search; remove asks first.
class BlocksTab extends StatefulWidget {
  final int userId;
  final String userType;
  const BlocksTab({super.key, required this.userId, required this.userType});

  @override
  State<BlocksTab> createState() => _BlocksTabState();
}

class _BlocksTabState extends State<BlocksTab> {
  List<BlockEntry>? _items;
  Object? _error;
  bool _busy = false;

  bool get _isDriver => widget.userType == 'driver';
  String get _other => _isDriver ? 'راكب' : 'سائق';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await Api.blocks(widget.userId, widget.userType);
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? Colors.red.shade700 : null,
    ));
  }

  String _msg(Object e) => e.toString().replaceFirst('Exception: ', '');

  Future<void> _add() async {
    final picked = await Navigator.of(context).push<UserSearchResult>(MaterialPageRoute(
      builder: (_) => NewChatScreen(
        pickOnly: true,
        fixedUserType: _isDriver ? 'rider' : 'driver',
        title: 'حظر $_other',
      ),
    ));
    if (picked == null || !mounted) return;

    final ok = await _confirm(
      _isDriver
          ? 'لن تصل طلبات الراكب ${picked.name} لهذا السائق.'
          : 'لن تصل طلبات هذا الراكب للسائق ${picked.name}.',
      'حظر',
    );
    if (!ok) return;

    setState(() => _busy = true);
    try {
      await Api.addBlock(
        _isDriver ? picked.userId : widget.userId,
        _isDriver ? widget.userId : picked.userId,
      );
      _snack('تم الحظر');
      await _load();
    } catch (e) {
      _snack(_msg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(BlockEntry b) async {
    if (!await _confirm('إزالة الحظر عن ${b.name}؟', 'إزالة الحظر')) return;
    setState(() => _busy = true);
    try {
      await Api.removeBlock(b.riderId, b.driverId);
      _snack('تمت إزالة الحظر');
      await _load();
    } catch (e) {
      _snack(_msg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String text, String action) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(action)),
        ],
      ),
    );
    return r == true;
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add-block',
        onPressed: _busy ? null : _add,
        backgroundColor: Colors.red.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.block),
        label: Text('حظر $_other'),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                  color: const Color(0xFFE7F3F1), borderRadius: BorderRadius.circular(10)),
              child: Text(
                _isDriver
                    ? 'الركاب في هذه القائمة حظروا هذا السائق: طلباتهم لا تُرسل له.'
                    : 'السائقون في هذه القائمة محظورون لهذا الراكب: طلباته لا تُرسل لهم.',
                style: const TextStyle(fontSize: 12.5, color: Color(0xFF075E54)),
              ),
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            if (items == null && _error == null)
              const Padding(
                  padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(children: [
                  Text(_msg(_error!), textAlign: TextAlign.center),
                  TextButton(onPressed: _load, child: const Text('إعادة المحاولة')),
                ]),
              ),
            if (items != null && items.isEmpty)
              Padding(
                padding: const EdgeInsets.all(40),
                child: Center(
                  child: Text(_isDriver ? 'لا يوجد ركاب حظروا هذا السائق' : 'لا يوجد سائقون محظورون',
                      style: const TextStyle(color: Color(0xFF667781))),
                ),
              ),
            for (final b in items ?? const <BlockEntry>[]) _tile(b),
          ],
        ),
      ),
    );
  }

  Widget _tile(BlockEntry b) {
    final details = [
      if (b.mobile != null && b.mobile!.isNotEmpty) b.mobile!,
      if (b.plate != null && b.plate!.isNotEmpty) b.plate!,
      if (b.partner != null && b.partner!.isNotEmpty) b.partner!,
      if (b.city != null && b.city!.isNotEmpty) b.city!,
      '#${_isDriver ? b.riderId : b.driverId}',
    ].join(' • ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 1, offset: Offset(0, 1))],
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: _isDriver ? Colors.teal.shade100 : Colors.indigo.shade100,
          child: Icon(_isDriver ? Icons.person : Icons.local_taxi, size: 20),
        ),
        title: Text(b.name, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Text(details, style: const TextStyle(fontSize: 12, color: Color(0xFF128C7E))),
        trailing: TextButton(
          onPressed: _busy ? null : () => _remove(b),
          child: const Text('إزالة الحظر'),
        ),
      ),
    );
  }
}
