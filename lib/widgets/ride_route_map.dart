import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../core/api.dart';

/// OpenStreetMap tiles — the same base map as the /admin/rides map
/// (ol.source.OSM); no access token in the app.
const String _kTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Colours of the /admin/rides map.
const Color _kToPickup = Color(0xFF800080); // driverStatus 3 — purple
const Color _kOnTrip = Color(0xFFFF0000); // driverStatus 4 — red
const Color _kOther = Color(0xFF9E9E9E);

Color _pathColor(double status) => switch (status.round()) {
      3 => _kToPickup,
      4 => _kOnTrip,
      _ => _kOther,
    };

Color _pointColor(String label) => switch (label) {
      'R' => const Color(0xFF16A34A),
      'D' => const Color(0xFFDC2626),
      'A' => const Color(0xFF1E40AF),
      'S' => const Color(0xFF7E22CE),
      'E' => const Color(0xFFB91C1C),
      'C' => const Color(0xFF32325D),
      _ => const Color(0xFF475569),
    };

/// Ride route preview: the driven track (purple = to the rider, red = on
/// trip), the suggested routes (blue = to the rider, green = trip) and the
/// labelled stops. Tap opens [RideRouteMapPage], which can be zoomed and panned.
class RideRoutePreview extends StatelessWidget {
  final int rideId;
  final RideMapData data;
  const RideRoutePreview({super.key, required this.rideId, required this.data});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          height: 230,
          child: Stack(children: [
            RideRouteMap(data: data, interactive: false),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => RideRouteMapPage(rideId: rideId, data: data))),
                ),
              ),
            ),
            PositionedDirectional(
              top: 8,
              end: 8,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.fullscreen, size: 20, color: Color(0xFF075E54)),
                ),
              ),
            ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      RideRouteLegend(data: data),
      const SizedBox(height: 4),
    ]);
  }
}

class RideRouteMapPage extends StatelessWidget {
  final int rideId;
  final RideMapData data;
  const RideRouteMapPage({super.key, required this.rideId, required this.data});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('مسار الرحلة #$rideId', style: const TextStyle(fontSize: 17))),
      body: Column(children: [
        Expanded(child: RideRouteMap(data: data, interactive: true)),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
            child: RideRouteLegend(data: data),
          ),
        ),
      ]),
    );
  }
}

class RideRouteMap extends StatelessWidget {
  final RideMapData data;
  final bool interactive;
  const RideRouteMap({super.key, required this.data, required this.interactive});

  @override
  Widget build(BuildContext context) {
    final all = <LatLng>[
      for (final p in data.path) LatLng(p[0], p[1]),
      for (final r in data.suggestedRoutes)
        for (final p in r.points) LatLng(p[0], p[1]),
      for (final p in data.points) LatLng(p.lat, p.lng),
    ];
    if (all.isEmpty) {
      return const ColoredBox(
        color: Color(0xFFE9EDEF),
        child: Center(child: Text('لا توجد بيانات للمسار', style: TextStyle(color: Color(0xFF667781)))),
      );
    }

    final single = all.every((p) => p == all.first);
    return FlutterMap(
      options: MapOptions(
        initialCenter: all.first,
        initialZoom: 15,
        initialCameraFit: single
            ? null
            : CameraFit.bounds(
                bounds: LatLngBounds.fromPoints(all),
                padding: const EdgeInsets.all(36),
                maxZoom: 17,
              ),
        interactionOptions: InteractionOptions(
          flags: interactive
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: _kTileUrl,
          userAgentPackageName: 'ps.arttech.rocab.adminchat',
          maxNativeZoom: 19,
          maxZoom: 20,
        ),
        // Suggested routes underneath the driven track.
        PolylineLayer(polylines: [
          for (final r in data.suggestedRoutes)
            if (r.points.length >= 2)
              Polyline(
                points: [for (final p in r.points) LatLng(p[0], p[1])],
                strokeWidth: r.isInitial ? 5 : 4,
                color: r.isTrip ? const Color(0xFF16A34A) : const Color(0xFF4285F4),
                borderStrokeWidth: 1.5,
                borderColor: r.isTrip ? const Color(0xFF15803D) : const Color(0xFF1A56C4),
                pattern: r.isInitial
                    ? const StrokePattern.solid()
                    : StrokePattern.dashed(segments: const [12, 10]),
              ),
        ]),
        PolylineLayer(polylines: _trackSegments()),
        MarkerLayer(markers: [
          for (final p in data.points)
            Marker(
              point: LatLng(p.lat, p.lng),
              width: 30,
              height: 30,
              child: Tooltip(
                message: p.title,
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _pointColor(p.label),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 3)],
                  ),
                  child: Text(p.label,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                ),
              ),
            ),
        ]),
        const Align(
          alignment: AlignmentDirectional.bottomStart,
          child: Padding(
            padding: EdgeInsets.all(4),
            child: Text('© OpenStreetMap contributors',
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 9, color: Color(0xFF54656F))),
          ),
        ),
      ],
    );
  }

  /// One polyline per run of the same driver status; consecutive runs share
  /// their boundary point so the track has no gaps.
  List<Polyline> _trackSegments() {
    final path = data.path;
    final out = <Polyline>[];
    if (path.length < 2) return out;
    var run = <LatLng>[LatLng(path[0][0], path[0][1])];
    var status = path[0].length > 2 ? path[0][2] : 0.0;
    for (var i = 1; i < path.length; i++) {
      final p = path[i];
      final ll = LatLng(p[0], p[1]);
      final st = p.length > 2 ? p[2] : 0.0;
      run.add(ll);
      if (st != status || i == path.length - 1) {
        if (run.length >= 2) {
          out.add(Polyline(points: run, strokeWidth: 4, color: _pathColor(status)));
        }
        run = <LatLng>[ll];
        status = st;
      }
    }
    return out;
  }
}

class RideRouteLegend extends StatelessWidget {
  final RideMapData data;
  const RideRouteLegend({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final statuses = data.path.map((p) => p.length > 2 ? p[2].round() : 0).toSet();
    final hasPickupRoute = data.suggestedRoutes.any((r) => !r.isTrip);
    final hasTripRoute = data.suggestedRoutes.any((r) => r.isTrip);
    return Wrap(spacing: 12, runSpacing: 6, children: [
      if (statuses.contains(3)) const _LineKey(_kToPickup, 'المسار الفعلي إلى الراكب'),
      if (statuses.contains(4)) const _LineKey(_kOnTrip, 'المسار الفعلي للرحلة'),
      if (hasPickupRoute) const _LineKey(Color(0xFF4285F4), 'المسار المقترح إلى الراكب'),
      if (hasTripRoute) const _LineKey(Color(0xFF16A34A), 'المسار المقترح للرحلة'),
      for (final p in data.points) _DotKey(_pointColor(p.label), p.label, p.title),
      if (data.path.length < 2)
        const Text('لا يوجد مسار GPS مسجّل لهذه الرحلة',
            style: TextStyle(fontSize: 12, color: Color(0xFF667781))),
    ]);
  }
}

class _LineKey extends StatelessWidget {
  final Color color;
  final String text;
  const _LineKey(this.color, this.text);

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
          width: 18,
          height: 4,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
      const SizedBox(width: 5),
      Text(text, style: const TextStyle(fontSize: 12, color: Color(0xFF54656F))),
    ]);
  }
}

class _DotKey extends StatelessWidget {
  final Color color;
  final String label;
  final String text;
  const _DotKey(this.color, this.label, this.text);

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: 18,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Text(label,
            style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(width: 4),
      Text(text, style: const TextStyle(fontSize: 12, color: Color(0xFF54656F))),
    ]);
  }
}
