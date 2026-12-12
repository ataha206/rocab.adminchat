import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../core/api.dart';
import '../core/copy.dart';
import '../widgets/ride_route_map.dart';
import 'user_profile_screen.dart';

/// One ride in full — the same sections as the ride details modal on
/// /admin/rides: summary, route map, timeline, trip, rider, driver, invoice,
/// dispatch attempts and the rider/driver chat.
class RideDetailsScreen extends StatefulWidget {
  final int rideId;
  const RideDetailsScreen({super.key, required this.rideId});

  @override
  State<RideDetailsScreen> createState() => _RideDetailsScreenState();
}

class _RideDetailsScreenState extends State<RideDetailsScreen> {
  RideDetails? _d;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await Api.rideDetails(widget.rideId);
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openProfile(int id, String userType, String? name) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => UserProfileScreen(userId: id, userType: userType, name: name ?? '#$id'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF2F4F5),
      appBar: AppBar(
        title: Text('تفاصيل الرحلة #${widget.rideId}', style: const TextStyle(fontSize: 17)),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_rounded),
            tooltip: 'نسخ رقم الرحلة',
            onPressed: () => copyToClipboard(context, '${widget.rideId}', what: 'رقم الرحلة'),
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    final d = _d;
    if (d == null) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.error_outline, size: 40, color: Color(0xFF667781)),
            const SizedBox(height: 8),
            Text(_error.toString().replaceFirst('Exception: ', ''), textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton.icon(
                onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('إعادة المحاولة')),
          ]),
        ),
      );
    }

    final t = d.trip, r = d.rider, dr = d.driver, i = d.invoice;
    String? tx(Map<String, dynamic> m, String k) => RideDetails.text(m, k);
    final riderId = (r['id'] as num?)?.toInt() ?? 0;
    final driverId = (dr['id'] as num?)?.toInt() ?? 0;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          // ---- summary
          _Card(children: [
            Row(children: [
              Expanded(
                child: Text(
                  [tx(t, 'date'), tx(t, 'city'), tx(t, 'paymentLabel') ?? tx(t, 'payment')]
                      .whereType<String>()
                      .join(' — '),
                  style: const TextStyle(fontSize: 13, color: Color(0xFF667781)),
                ),
              ),
              _StatusChip(tx(t, 'status') ?? '—', _statusColor(tx(t, 'statusKey'))),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              _Stat('الإجمالي', tx(i, 'total')),
              _Stat('المطلوب', tx(i, 'toPay')),
              _Stat('المسافة', tx(i, 'distance')),
              _Stat('المدة', tx(i, 'duration')),
            ]),
            const SizedBox(height: 6),
          ]),

          // ---- map: route as on the /admin/rides map tab
          if (!d.map.isEmpty)
            _Card(title: 'مسار الرحلة', children: [
              RideRoutePreview(rideId: widget.rideId, data: d.map),
            ]),

          // ---- timeline
          _Card(title: 'المراحل', children: [
            for (final e in const [
              ('createdAt', 'إنشاء الطلب'),
              ('acceptedAt', 'قبول السائق'),
              ('arrivedAt', 'وصول السائق'),
              ('startedAt', 'بدء الرحلة'),
              ('endedAt', 'انتهاء الرحلة'),
              ('cancelledAt', 'الإلغاء'),
            ])
              _TimelineRow(e.$2, tx(t, e.$1)),
          ]),

          // ---- trip
          _Card(title: 'الرحلة', children: [
            _Row('المصدر', tx(t, 'bookedFromLabel') ?? tx(t, 'bookedFrom')),
            _Row('الدفع', tx(t, 'paymentLabel') ?? tx(t, 'payment')),
            _Row('الانطلاق', tx(t, 'pickup')),
            _Row('الوجهة', tx(t, 'destination')),
            _Row('كود الخصم', tx(t, 'promoCode')),
            _Row('النقاط المكتسبة', tx(t, 'earnedPoints')),
            _Row('السبب', tx(t, 'reason'), valueColor: Colors.red.shade700),
            _Row('تقييم الراكب', _stars(tx(t, 'ratingByRider'))),
            _Row('تقييم السائق', _stars(tx(t, 'ratingByDriver'))),
            _Row('ملاحظة التقييم', tx(t, 'review')),
          ]),

          // ---- rider
          _Card(
            title: 'الراكب',
            action: riderId > 0
                ? TextButton(
                    onPressed: () => _openProfile(riderId, 'rider', tx(r, 'name')),
                    child: const Text('فتح الملف'))
                : null,
            children: [
              _Row('الاسم', tx(r, 'name')),
              _Row('الهاتف', tx(r, 'mobile'), copyable: true),
              _Row('المدينة', tx(r, 'city')),
              _Row('رصيد المحفظة', tx(r, 'walletBalance')),
              _Row('عدد الرحلات', tx(r, 'rideCount')),
              _Row('الحالة', tx(r, 'status')),
              _Row('الجهاز',
                  [tx(r, 'deviceType'), tx(r, 'devicePlatform')].whereType<String>().join(' / ')),
              _Row('إصدار التطبيق', tx(r, 'appVersion')),
            ],
          ),

          // ---- driver
          if (tx(dr, 'name') != null || driverId > 0)
            _Card(
              title: 'السائق',
              action: driverId > 0
                  ? TextButton(
                      onPressed: () => _openProfile(driverId, 'driver', tx(dr, 'name')),
                      child: const Text('فتح الملف'))
                  : null,
              children: [
                _Row('الاسم', tx(dr, 'name')),
                _Row('الهاتف', tx(dr, 'phone'), copyable: true),
                _Row('المكتب', tx(dr, 'partner')),
                _Row('رصيد المحفظة', tx(dr, 'walletBalance')),
                _Row('المركبة', tx(dr, 'vehicle')),
                _Row('رقم اللوحة', tx(dr, 'plateNumber'), copyable: true),
                _Row('شريحة البيانات', tx(dr, 'dataSim')),
                _Row('إصدار التطبيق', tx(dr, 'appVersion')),
              ],
            ),

          // ---- invoice
          _Card(title: 'الفاتورة', children: [
            _Row('المسافة', tx(i, 'distance')),
            _Row('المدة', tx(i, 'duration')),
            _Row('وقت الانتظار', tx(i, 'waitTime')),
            _Row('كود الخصم', tx(i, 'promoCode')),
            _Row('الأجرة الأساسية', tx(i, 'baseFare')),
            _Row('أجرة المسافة', tx(i, 'distanceFare')),
            _Row('أجرة الوقت', tx(i, 'timeFare')),
            _Row('أجرة الانتظار', tx(i, 'waitFare')),
            _Row('رسوم إضافية', tx(i, 'surgeFee')),
            _Row('الخصم', tx(i, 'discount')),
            _Row('الضريبة', tx(i, 'tax')),
            _Row('العمولة', tx(i, 'commission')),
            _Row('رسوم التطبيق', tx(i, 'appFees')),
            const Divider(height: 14),
            _Row('الإجمالي', tx(i, 'total'), bold: true),
            _Row('دين سابق', tx(i, 'previousDebt')),
            _Row('المدفوع فعلياً', tx(i, 'actualPaid')),
            _Row('المطلوب', tx(i, 'toPay'), bold: true),
          ]),

          // ---- dispatch attempts
          _Card(title: 'محاولات الإرسال (${d.dispatching.length})', children: [
            if (d.dispatching.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('لا توجد بيانات', style: TextStyle(color: Color(0xFF667781))),
              ),
            for (final x in d.dispatching)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${x.driverName ?? '—'}  #${x.driverId}',
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                      if (x.time != null)
                        Text(x.time!,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF667781))),
                    ]),
                  ),
                  _StatusChip(x.status, _dispatchColor(x.statusCode)),
                ]),
              ),
          ]),

          // ---- rider/driver chat
          if (d.chat.isNotEmpty)
            _Card(title: 'المحادثة بين الراكب والسائق', children: [
              for (final m in d.chat) _ChatLine(m),
              const SizedBox(height: 4),
            ]),
        ],
      ),
    );
  }

  static String? _stars(String? v) {
    if (v == null) return null;
    final n = double.tryParse(v);
    return n == null || n <= 0 ? (n == null ? v : null) : '${n.toStringAsFixed(n % 1 == 0 ? 0 : 1)} ★';
  }

  /// Same palette as the dashboard modal (rideDetailStatusColors).
  static Color _statusColor(String? key) => switch (key) {
        'ended' || 'inquiry' => const Color(0xFF2DCE89),
        'cancelled' => const Color(0xFF11CDEF),
        'rejected' => const Color(0xFF32325D),
        'started' => const Color(0xFFF5365C),
        'accepted' => const Color(0xFF8965E0),
        'assigned' => const Color(0xFFE0B800),
        _ => const Color(0xFF8898AA),
      };

  static Color _dispatchColor(String code) => switch (code) {
        '1' => Colors.orange.shade800,
        '2' => Colors.blueGrey,
        '3' => const Color(0xFF5E72E4),
        '4' => Colors.red.shade700,
        '5' || '6' => const Color(0xFF11A3C7),
        '7' => const Color(0xFF32325D),
        '8' => const Color(0xFF2E7D32),
        _ => Colors.grey,
      };
}

// ---------------------------------------------------------------- widgets

class _Card extends StatelessWidget {
  final String? title;
  final Widget? action;
  final List<Widget> children;
  const _Card({this.title, this.action, required this.children});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 1, offset: Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null)
            Row(children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(title!,
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF075E54))),
                ),
              ),
              ?action,
            ]),
          ...children,
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final String label;
  final String? value;
  final bool copyable;
  final bool bold;
  final Color? valueColor;
  const _Row(this.label, this.value, {this.copyable = false, this.bold = false, this.valueColor});

  @override
  Widget build(BuildContext context) {
    final v = value;
    if (v == null || v.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 120, child: Text(label, style: const TextStyle(color: Color(0xFF667781)))),
          Expanded(
            child: Text(v,
                style: TextStyle(
                    fontWeight: bold ? FontWeight.bold : FontWeight.w600,
                    color: valueColor ?? const Color(0xFF111B21))),
          ),
          if (copyable) CopyButton(v, what: label),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String? value;
  const _Stat(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(children: [
        Text(value ?? '—',
            textAlign: TextAlign.center,
            style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF075E54))),
        Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF667781))),
      ]),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String text;
  final Color color;
  const _StatusChip(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
          color: color.withValues(alpha: 0.13), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  final String label;
  final String? time;
  const _TimelineRow(this.label, this.time);

  @override
  Widget build(BuildContext context) {
    final done = time != null;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
            size: 16, color: done ? const Color(0xFF128C7E) : Colors.grey.shade400),
        const SizedBox(width: 8),
        Expanded(
            child: Text(label,
                style: TextStyle(color: done ? const Color(0xFF111B21) : Colors.grey))),
        Text(time ?? '—',
            textDirection: TextDirection.ltr,
            style: TextStyle(fontSize: 12.5, color: done ? const Color(0xFF54656F) : Colors.grey)),
      ]),
    );
  }
}

class _ChatLine extends StatelessWidget {
  final RideChatLine m;
  const _ChatLine(this.m);

  static final _time = DateFormat('HH:mm');

  @override
  Widget build(BuildContext context) {
    // Driver on one side, rider on the other.
    final bg = m.fromDriver ? const Color(0xFFDCF8C6) : const Color(0xFFF0F2F5);
    return Align(
      alignment: m.fromDriver ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.7),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m.fromDriver ? 'السائق' : 'الراكب',
              style: const TextStyle(fontSize: 11, color: Color(0xFF128C7E), fontWeight: FontWeight.w600)),
          Text(m.message),
          if (m.time != null)
            Text(_time.format(m.time!),
                style: const TextStyle(fontSize: 10.5, color: Color(0xFF667781))),
        ]),
      ),
    );
  }
}
