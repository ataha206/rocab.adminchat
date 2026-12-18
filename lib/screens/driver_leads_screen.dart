import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/api.dart';
import '../core/copy.dart';
import 'signups_screen.dart';
import 'user_profile_screen.dart';
import 'whatsapp_chat_screen.dart';

final _dateTime = DateFormat('yyyy/MM/dd HH:mm');
String _fmtDate(DateTime? d) => d == null ? '—' : _dateTime.format(d);
String _errText(Object e) => e.toString().replaceFirst('Exception: ', '');

const _muted = Color(0xFF667781);
const _green = Color(0xFF128C7E);

Color leadStatusColor(String s) => switch (s) {
      'lead' => Colors.blueGrey,
      'contacted' => Colors.blue,
      'interested' => Colors.orange.shade800,
      'acquired' => Colors.green.shade700,
      'lost' => Colors.red.shade700,
      'not_applicable' => Colors.grey.shade600,
      _ => Colors.blueGrey,
    };

IconData leadTypeIcon(String t) => switch (t) {
      'private' => Icons.directions_car,
      'vespa' => Icons.two_wheeler,
      _ => Icons.local_taxi,
    };

IconData _channelIcon(String c) => switch (c) {
      'call' => Icons.call,
      'whatsapp' => Icons.chat,
      'sms' => Icons.sms_outlined,
      'visit' => Icons.directions_walk,
      'status' => Icons.swap_horiz,
      'system' => Icons.auto_awesome,
      _ => Icons.sticky_note_2_outlined,
    };

/// السائقون المحتملون: the /admin/driver-leads list — search, status chips
/// with counts, type/city/source filters, pull-to-refresh and paging.
class DriverLeadsScreen extends StatefulWidget {
  const DriverLeadsScreen({super.key});

  @override
  State<DriverLeadsScreen> createState() => _DriverLeadsScreenState();
}

class _DriverLeadsScreenState extends State<DriverLeadsScreen> {
  static const int _pageSize = 30;

  final List<DriverLead> _items = [];
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;
  DriverLeadFilter _filter = const DriverLeadFilter();
  DriverLeadOptions? _options;
  Map<String, int> _counts = const {};
  int _total = 0;
  int _page = 1;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  /// Bumped on each reload so a slow older response is dropped.
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 200) {
        _loadMore();
      }
    });
    _reload();
    _loadOptions();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final o = await Api.driverLeadOptions();
      if (mounted) setState(() => _options = o);
    } catch (_) {
      // The filter sheet retries.
    }
  }

  void _onSearchChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _setFilter(DriverLeadFilter(
        query: text.trim(),
        status: _filter.status,
        type: _filter.type,
        cityId: _filter.cityId,
        source: _filter.source,
      ));
    });
  }

  void _setFilter(DriverLeadFilter f) {
    setState(() {
      _filter = f;
      _items.clear(); // show the spinner, not the old filter's rows
    });
    _reload();
  }

  Future<void> _reload() async {
    final gen = ++_gen;
    setState(() {
      _loading = _items.isEmpty;
      _error = null;
    });
    try {
      final page = await Api.driverLeads(_filter, page: 1, pageSize: _pageSize);
      if (!mounted || gen != _gen) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _counts = page.counts;
        _total = page.total;
        _page = 1;
        _hasMore = _items.length < page.total;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (e) {
      if (mounted && gen == _gen) {
        if (_items.isEmpty) {
          setState(() => _error = e);
        } else {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(_errText(e))));
        }
      }
    } finally {
      if (mounted && gen == _gen) setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    final gen = _gen;
    setState(() => _loadingMore = true);
    try {
      final page =
          await Api.driverLeads(_filter, page: _page + 1, pageSize: _pageSize);
      if (!mounted || gen != _gen) return;
      setState(() {
        final seen = _items.map((x) => x.id).toSet();
        _items.addAll(page.items.where((x) => !seen.contains(x.id)));
        _total = page.total;
        _page++;
        _hasMore = page.items.isNotEmpty && _items.length < page.total;
      });
    } catch (_) {
      // Keep the page; scrolling again retries.
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _open(DriverLead l) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => DriverLeadDetailScreen(id: l.id, title: l.name, city: l.city),
    ));
    if (changed == true && mounted) _reload();
  }

  Future<void> _openFilters() async {
    if (_options == null) await _loadOptions();
    if (!mounted) return;
    final f = await showModalBottomSheet<DriverLeadFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(filter: _filter, options: _options),
    );
    if (f != null) _setFilter(f);
  }

  @override
  Widget build(BuildContext context) {
    final extra = _filter.extraCount;
    return Scaffold(
      backgroundColor: const Color(0xFFF2F4F5),
      appBar: AppBar(
        title: Text(_total > 0 ? 'السائقون المحتملون ($_total)' : 'السائقون المحتملون'),
        actions: [
          IconButton(
            tooltip: 'فلترة',
            onPressed: _openFilters,
            icon: Badge(
              isLabelVisible: extra > 0,
              label: Text('$extra'),
              child: const Icon(Icons.filter_list),
            ),
          ),
          IconButton(
              tooltip: 'تحديث', icon: const Icon(Icons.refresh), onPressed: _reload),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(104),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: TextField(
                  controller: _search,
                  onChanged: (t) {
                    setState(() {}); // clear button
                    _onSearchChanged(t);
                  },
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'بحث بالاسم، الهاتف أو الملاحظات',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _search.clear();
                              _onSearchChanged('');
                            }),
                    filled: true,
                    fillColor: Colors.white,
                    isDense: true,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none),
                  ),
                ),
              ),
              SizedBox(height: 44, child: _statusChips()),
            ],
          ),
        ),
      ),
      body: _buildBody(),
    );
  }

  Widget _statusChips() {
    final all = _counts.values.fold<int>(0, (a, b) => a + b);
    final entries = <(String?, String, int)>[
      (null, 'الكل', all),
      ...leadStatusLabels.entries.map((e) => (e.key, e.value, _counts[e.key] ?? 0)),
    ];
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(width: 6),
      itemBuilder: (_, i) {
        final (status, label, n) = entries[i];
        final selected = _filter.status == status;
        return ChoiceChip(
          label: Text('$label ($n)'),
          selected: selected,
          visualDensity: VisualDensity.compact,
          labelStyle: TextStyle(
              fontSize: 12.5,
              color: selected ? Colors.white : Colors.black87,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal),
          selectedColor: status == null ? _green : leadStatusColor(status),
          backgroundColor: Colors.white,
          showCheckmark: false,
          onSelected: (_) => _setFilter(DriverLeadFilter(
            query: _filter.query,
            status: status,
            type: _filter.type,
            cityId: _filter.cityId,
            source: _filter.source,
          )),
        );
      },
    );
  }

  Widget _buildBody() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 40, color: _muted),
              const SizedBox(height: 8),
              Text(_errText(_error!), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                  onPressed: _reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: _items.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: const [
                SizedBox(height: 120),
                Center(
                    child: Text('لا يوجد سائقون محتملون بهذا الفلتر',
                        style: TextStyle(color: _muted))),
              ],
            )
          : ListView.builder(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(12),
              itemCount: _items.length + (_hasMore ? 1 : 0),
              itemBuilder: (context, i) {
                if (i == _items.length) {
                  return const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                  );
                }
                final l = _items[i];
                return _LeadTile(lead: l, onTap: () => _open(l));
              },
            ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    final c = leadStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(leadStatusLabels[status] ?? status,
          style: TextStyle(fontSize: 11.5, color: c, fontWeight: FontWeight.w600)),
    );
  }
}

class _LeadTile extends StatelessWidget {
  final DriverLead lead;
  final VoidCallback onTap;
  const _LeadTile({required this.lead, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l = lead;
    final line2 = [
      if (l.city != null && l.city!.isNotEmpty) l.city!,
      l.mobile,
      l.typeLabel,
    ].join(' • ');
    final last = l.lastContact;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: leadStatusColor(l.status),
          child: Icon(leadTypeIcon(l.driverType), color: Colors.white),
        ),
        title: Row(
          children: [
            Expanded(
                child: Text(l.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            const SizedBox(width: 6),
            if (l.unreadWhatsApp > 0) ...[
              Badge(
                backgroundColor: const Color(0xFF25D366),
                label: Text('${l.unreadWhatsApp}'),
                child: const Icon(Icons.chat,
                    size: 18, color: _green, semanticLabel: 'رسائل واتساب جديدة'),
              ),
              const SizedBox(width: 10),
            ],
            _StatusChip(l.status),
          ],
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(line2, style: const TextStyle(fontSize: 12.5)),
            if (l.source != null && l.source!.isNotEmpty)
              Text('المصدر: ${l.source}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: _muted)),
            if (last != null)
              Text(
                  '${leadChannelLabel(last.channel)} • ${_fmtDate(last.createdAt)}'
                  '${l.contacts > 0 ? ' • ${l.contacts} تواصل' : ''}'
                  '${last.note != null && last.note!.isNotEmpty ? '\n${last.note}' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: _muted)),
          ],
        ),
        isThreeLine: true,
      ),
    );
  }
}

// ================================================================ filters

class _FilterSheet extends StatefulWidget {
  final DriverLeadFilter filter;
  final DriverLeadOptions? options;
  const _FilterSheet({required this.filter, required this.options});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late String? _type = widget.filter.type;
  late int? _cityId = widget.filter.cityId;
  late String? _source = widget.filter.source;

  @override
  Widget build(BuildContext context) {
    final o = widget.options;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('فلترة السائقين المحتملين',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 14),
          const Text('النوع', style: TextStyle(color: _muted)),
          const SizedBox(height: 6),
          SegmentedButton<String?>(
            segments: const [
              ButtonSegment(value: null, label: Text('الكل')),
              ButtonSegment(value: 'taxi', label: Text('عمومي')),
              ButtonSegment(value: 'private', label: Text('خصوصي')),
              ButtonSegment(value: 'vespa', label: Text('فيزبا')),
            ],
            selected: {_type},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<int?>(
            initialValue: _cityId,
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'المدينة', border: OutlineInputBorder(), isDense: true),
            items: [
              const DropdownMenuItem<int?>(value: null, child: Text('كل المدن')),
              ...?o?.cities.map((c) =>
                  DropdownMenuItem<int?>(value: c.id, child: Text(c.name))),
            ],
            onChanged: (v) => setState(() => _cityId = v),
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            initialValue: _source,
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'المصدر', border: OutlineInputBorder(), isDense: true),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('كل المصادر')),
              ...?o?.sources.map((s) => DropdownMenuItem<String?>(
                  value: s, child: Text(s, overflow: TextOverflow.ellipsis))),
            ],
            onChanged: (v) => setState(() => _source = v),
          ),
          if (o == null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('تعذّر تحميل المدن والمصادر، حاول مرة أخرى.',
                  style: TextStyle(color: Colors.red, fontSize: 12)),
            ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(DriverLeadFilter(
                      query: widget.filter.query, status: widget.filter.status)),
                  child: const Text('مسح الفلاتر'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _green),
                  onPressed: () => Navigator.of(context).pop(DriverLeadFilter(
                    query: widget.filter.query,
                    status: widget.filter.status,
                    type: _type,
                    cityId: _cityId,
                    source: _source,
                  )),
                  child: const Text('تطبيق'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ================================================================ detail

/// One lead: details, status change, contact log and "log a contact".
/// Pops with `true` when something changed so the list refreshes.
class DriverLeadDetailScreen extends StatefulWidget {
  final int id;
  final String title;
  final String? city;
  const DriverLeadDetailScreen(
      {super.key, required this.id, required this.title, this.city});

  @override
  State<DriverLeadDetailScreen> createState() => _DriverLeadDetailScreenState();
}

class _DriverLeadDetailScreenState extends State<DriverLeadDetailScreen> {
  DriverLead? _lead;
  List<LeadContact> _contacts = const [];
  Object? _error;
  bool _loading = true;
  bool _busy = false;
  bool _changed = false;
  late String? _cityName = widget.city;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final (lead, contacts) = await Api.driverLead(widget.id, cityName: _cityName);
      if (!mounted) return;
      setState(() {
        _lead = lead;
        _contacts = contacts;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _setStatus(String status) async {
    if (_busy || _lead == null || _lead!.status == status) return;
    setState(() => _busy = true);
    try {
      await Api.setDriverLeadStatus(widget.id, status);
      _changed = true;
      _snack('تم تغيير الحالة إلى «${leadStatusLabels[status]}»');
      await _load();
    } catch (e) {
      _snack(_errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addContact() async {
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (_) => const _ContactDialog(),
    );
    if (result == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await Api.addDriverLeadContact(widget.id, result.$1, result.$2);
      _changed = true;
      _snack('تم تسجيل التواصل');
      await _load();
    } catch (e) {
      _snack(_errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Edit the vehicle type and the city together (one dialog).
  Future<void> _editTypeCity() async {
    final l = _lead;
    if (l == null || _busy) return;
    setState(() => _busy = true);
    DriverLeadOptions? options;
    try {
      options = await Api.driverLeadOptions();
    } catch (e) {
      _snack(_errText(e));
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (options == null) return;

    final result = await showDialog<(String, int)>(
      context: context,
      builder: (_) => _TypeCityDialog(
          type: l.driverType, cityId: l.cityId, cities: options!.cities),
    );
    if (result == null || !mounted) return;
    final (type, cityId) = result;
    if (type == l.driverType && cityId == (l.cityId ?? 0)) return;

    setState(() => _busy = true);
    try {
      await Api.setDriverLeadTypeCity(widget.id, type: type, cityId: cityId);
      _changed = true;
      _snack('تم الحفظ');
      // GET /driver-leads/{id} has no city name: take it from the options.
      _cityName = cityId == 0
          ? null
          : options.cities.where((c) => c.id == cityId).firstOrNull?.name;
      await _load();
    } catch (e) {
      _snack(_errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openWhatsApp(String key) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WhatsAppChatScreen(
            chatKey: key, title: _lead?.name ?? widget.title)));
    if (!mounted) return;
    // Writing to them, or their reply, may have changed the status and the log.
    _changed = true;
    _load();
  }

  void _openProfile(int driverId) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => UserProfileScreen(
          userId: driverId, userType: 'driver', name: _lead?.name ?? widget.title),
    ));
  }

  void _openSignup(int signupId) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          SignupDetailScreen(id: signupId, title: _lead?.name ?? widget.title),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<bool>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF2F4F5),
        appBar: AppBar(
          title: Text(_lead?.name ?? widget.title),
          actions: [
            IconButton(
                tooltip: 'تحديث', icon: const Icon(Icons.refresh), onPressed: _load),
          ],
        ),
        floatingActionButton: _lead == null
            ? null
            : FloatingActionButton.extended(
                backgroundColor: _green,
                foregroundColor: Colors.white,
                onPressed: _busy ? null : _addContact,
                icon: const Icon(Icons.add_comment_outlined),
                label: const Text('تسجيل تواصل'),
              ),
        body: _body(),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_lead == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_errText(_error ?? 'تعذّر التحميل')),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('إعادة المحاولة')),
          ],
        ),
      );
    }
    final l = _lead!;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          _card([
            Row(
              children: [
                Expanded(
                    child: Text(l.name,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w600))),
                _StatusChip(l.status),
              ],
            ),
            const SizedBox(height: 8),
            _row('الهاتف', l.mobile, copy: true),
            _row('النوع', l.typeLabel, onEdit: _busy ? null : _editTypeCity),
            _row('المدينة', l.city ?? 'بدون', onEdit: _busy ? null : _editTypeCity),
            _row('المصدر', l.source),
            _row('أُضيف', _fmtDate(l.createdAt)),
            _row('آخر تواصل', l.lastContactAt == null ? null : _fmtDate(l.lastContactAt)),
            if (l.acquiredAt != null) _row('سجّل في', _fmtDate(l.acquiredAt)),
            if (l.notes != null && l.notes!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(l.notes!, style: const TextStyle(color: _muted)),
            ],
            if (l.whatsAppKey != null) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _green),
                onPressed: () => _openWhatsApp(l.whatsAppKey!),
                icon: const Icon(Icons.chat, size: 18),
                label: const Text('محادثة واتساب'),
              ),
            ],
            if (l.acquiredDriverId != null || l.acquiredSignupId != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  if (l.acquiredDriverId != null)
                    OutlinedButton.icon(
                      onPressed: () => _openProfile(l.acquiredDriverId!),
                      icon: const Icon(Icons.person_outline, size: 18),
                      label: Text('حساب السائق #${l.acquiredDriverId}'),
                    ),
                  if (l.acquiredSignupId != null)
                    OutlinedButton.icon(
                      onPressed: () => _openSignup(l.acquiredSignupId!),
                      icon: const Icon(Icons.assignment_outlined, size: 18),
                      label: Text('طلب التسجيل #${l.acquiredSignupId}'),
                    ),
                ],
              ),
            ],
          ]),
          _card([
            const Text('الحالة', style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: leadStatusLabels.entries.map((e) {
                final selected = l.status == e.key;
                return ChoiceChip(
                  label: Text(e.value),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: leadStatusColor(e.key),
                  labelStyle: TextStyle(
                      color: selected ? Colors.white : Colors.black87,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.normal),
                  onSelected: _busy ? null : (_) => _setStatus(e.key),
                );
              }).toList(),
            ),
          ]),
          _card([
            Text('سجل التواصل (${_contacts.length})',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            if (_contacts.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('لا يوجد تواصل بعد', style: TextStyle(color: _muted)),
              ),
            for (final c in _contacts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: Icon(_channelIcon(c.channel), color: _green),
                title: Text(c.note == null || c.note!.isEmpty
                    ? leadChannelLabel(c.channel)
                    : c.note!),
                subtitle: Text([
                  leadChannelLabel(c.channel),
                  _fmtDate(c.createdAt),
                  if (c.createdBy != null && c.createdBy!.isNotEmpty) c.createdBy!,
                ].join(' • ')),
              ),
          ]),
        ],
      ),
    );
  }

  Widget _card(List<Widget> children) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: children),
        ),
      );

  Widget _row(String label, String? value,
      {bool copy = false, VoidCallback? onEdit}) {
    if (value == null || value.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          SizedBox(
              width: 80,
              child: Text(label, style: const TextStyle(color: _muted))),
          Expanded(child: Text(value)),
          if (copy) CopyButton(value, what: label),
          if (onEdit != null)
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 18, color: _green),
              tooltip: 'تعديل',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 26),
              onPressed: onEdit,
            ),
        ],
      ),
    );
  }
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog();

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  String _channel = 'call';
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final needsNote = _channel == 'note' && _note.text.trim().isEmpty;
    return AlertDialog(
      title: const Text('تسجيل تواصل'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: leadChannelLabels.entries
                .map((e) => ChoiceChip(
                      avatar: Icon(_channelIcon(e.key), size: 16),
                      label: Text(e.value),
                      selected: _channel == e.key,
                      onSelected: (_) => setState(() => _channel = e.key),
                    ))
                .toList(),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: 5,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'ملاحظة (مثلاً: ما ردّ، سيسجّل الأسبوع القادم…)',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _green),
          onPressed: needsNote
              ? null
              : () => Navigator.of(context).pop((_channel, _note.text.trim())),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

class _TypeCityDialog extends StatefulWidget {
  final String type;
  final int? cityId;
  final List<IdName> cities;
  const _TypeCityDialog(
      {required this.type, required this.cityId, required this.cities});

  @override
  State<_TypeCityDialog> createState() => _TypeCityDialogState();
}

class _TypeCityDialogState extends State<_TypeCityDialog> {
  late String _type =
      leadTypeLabels.containsKey(widget.type) ? widget.type : 'taxi';
  /// 0 = no city.
  late int _cityId = widget.cities.any((c) => c.id == widget.cityId)
      ? widget.cityId!
      : 0;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('نوع المركبة والمدينة'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<String>(
            segments: leadTypeLabels.entries
                .map((e) => ButtonSegment(
                    value: e.key,
                    icon: Icon(leadTypeIcon(e.key), size: 18),
                    label: Text(e.value)))
                .toList(),
            selected: {_type},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _cityId,
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'المدينة', border: OutlineInputBorder(), isDense: true),
            items: [
              const DropdownMenuItem(value: 0, child: Text('بدون مدينة')),
              ...widget.cities
                  .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))),
            ],
            onChanged: (v) => setState(() => _cityId = v ?? 0),
          ),
        ],
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _green),
          onPressed: () => Navigator.of(context).pop((_type, _cityId)),
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}
