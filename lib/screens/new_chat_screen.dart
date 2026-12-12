import 'dart:async';

import 'package:flutter/material.dart';

import '../core/api.dart';
import 'chat_screen.dart';

/// "رسالة جديدة": find a rider or driver by mobile, name, plate or id and open
/// a chat with them — also when they never wrote to support. Sending the first
/// message creates the conversation (it then shows in the list).
class NewChatScreen extends StatefulWidget {
  /// Picker mode: pops the chosen user instead of opening a chat.
  final bool pickOnly;
  /// Restricts the search to 'driver' or 'rider' (hides the filter chips).
  final String? fixedUserType;
  final String title;
  const NewChatScreen({
    super.key,
    this.pickOnly = false,
    this.fixedUserType,
    this.title = 'رسالة جديدة',
  });

  @override
  State<NewChatScreen> createState() => _NewChatScreenState();
}

class _NewChatScreenState extends State<NewChatScreen> {
  final _query = TextEditingController();
  Timer? _debounce;
  late String? _userType = widget.fixedUserType; // null = all, 'driver', 'rider'
  List<UserSearchResult> _results = const [];
  bool _loading = false;
  String? _error;
  int _seq = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  void _onChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _search);
  }

  Future<void> _search() async {
    final q = _query.text.trim();
    final seq = ++_seq;
    if (q.length < 2) {
      setState(() {
        _results = const [];
        _error = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final r = await Api.searchUsers(q, userType: _userType);
      if (!mounted || seq != _seq) return;
      setState(() {
        _results = r;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted && seq == _seq) setState(() => _loading = false);
    }
  }

  void _open(UserSearchResult u) {
    if (widget.pickOnly) {
      Navigator.of(context).pop(u);
      return;
    }
    Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) => ChatScreen(conversation: Conversation.start(u))));
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim();
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _query,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: _onChanged,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'رقم الهاتف، الاسم، رقم اللوحة أو الرقم التعريفي',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: q.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _query.clear();
                        _search();
                      }),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              isDense: true,
            ),
          ),
        ),
        if (widget.fixedUserType == null)
          Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final (type, label) in const [
              (null, 'الكل'),
              ('driver', 'السائقون'),
              ('rider', 'الركاب'),
            ])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _userType == type,
                  onSelected: (_) {
                    setState(() => _userType = type);
                    _search();
                  },
                ),
              ),
          ]),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2) else const SizedBox(height: 2),
        Expanded(child: _list(q)),
      ]),
    );
  }

  Widget _list(String q) {
    if (_error != null) {
      return Center(child: Text(_error!, style: const TextStyle(color: Colors.red)));
    }
    if (_results.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            q.length < 2
                ? (widget.pickOnly ? 'ابحث بالرقم أو الاسم' : 'ابحث عن راكب أو سائق لبدء محادثة معه') : (_loading ? '' : 'لا توجد نتائج'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF667781)),
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: _results.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final u = _results[i];
        final details = [
          if (u.mobile != null && u.mobile!.isNotEmpty) u.mobile!,
          if (u.city != null && u.city!.isNotEmpty) u.city!,
          if (u.extra != null && u.extra!.isNotEmpty) u.extra!,
          '#${u.userId}',
        ].join(' • ');
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: u.isDriver ? Colors.indigo.shade100 : Colors.teal.shade100,
            child: Icon(u.isDriver ? Icons.local_taxi : Icons.person, size: 20),
          ),
          title: Text(u.name, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text(details, style: const TextStyle(fontSize: 12, color: Color(0xFF128C7E))),
          trailing: Text(u.isDriver ? 'سائق' : 'راكب',
              style: const TextStyle(fontSize: 12, color: Color(0xFF667781))),
          onTap: () => _open(u),
        );
      },
    );
  }
}
