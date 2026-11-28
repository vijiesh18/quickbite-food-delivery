import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/geo.dart';
import '../../core/location.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/trip.dart';
import 'tracking_map.dart';

/// Real street map for an order: restaurant and customer pins, the road route
/// between them, and the rider: their phone's live GPS position in live mode,
/// or a simulated ride along the route in demo mode. Falls back to the
/// stylised [TrackingMap] when the order has no coordinates.
class LiveDeliveryMap extends StatelessWidget {
  const LiveDeliveryMap({super.key, required this.order, this.height = 260, this.riderView = false});

  final FoodOrder order;
  final double height;

  /// Shown on the rider's own phone ("You've arrived" rather than "Rider has arrived").
  final bool riderView;

  @override
  Widget build(BuildContext context) {
    if (!order.hasRoutePins) return TrackingMap(order: order, height: height);
    return _RealMap(
      // Rebuild the route only if the trip itself changes.
      key: ValueKey('${order.id}-${order.restaurantLat}-${order.address.latitude}'),
      order: order,
      height: height,
      riderView: riderView,
    );
  }
}

LatLng _ll(GeoPoint p) => LatLng(p.lat, p.lng);
GeoPoint _gp(LatLng p) => (lat: p.latitude, lng: p.longitude);

// Room for the pins around the edges, and for the chip along the bottom.
const _fitPadding = EdgeInsets.fromLTRB(44, 56, 44, 84);

class _RealMap extends StatefulWidget {
  const _RealMap({super.key, required this.order, required this.height, required this.riderView});
  final FoodOrder order;
  final double height;
  final bool riderView;

  @override
  State<_RealMap> createState() => _RealMapState();
}

class _RealMapState extends State<_RealMap> {
  final _map = MapController();
  late final GeoPoint _from = widget.order.restaurantPin!;
  late final GeoPoint _to = widget.order.dropPin!;
  List<GeoPoint>? _road; // road route, once loaded
  bool _ready = false;
  bool _userMoved = false;
  Timer? _clock;

  List<GeoPoint> get _route => _road ?? [_from, _to];

  @override
  void initState() {
    super.initState();
    _road = LocationService.cachedRoute(_from, _to);
    if (_road == null) _loadRoute();
    // Keeps "last seen 2 min ago" and the live dot honest between updates.
    _clock = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && widget.order.riderPin != null) setState(() {});
    });
  }

  Future<void> _loadRoute() async {
    final r = await LocationService.route(_from, _to);
    if (!mounted || r == null) return;
    setState(() => _road = r.points);
    if (_ready && !_userMoved) _fit();
  }

  @override
  void didUpdateWidget(_RealMap old) {
    super.didUpdateWidget(old);
    if (!_ready || _userMoved) return;
    // Next phase of the trip (e.g. picked up): frame what matters now.
    if (widget.order.status != old.order.status) {
      _fit();
      return;
    }
    // Keep a live rider in view.
    final rider = _riderPoint(widget.order);
    if (rider != null && rider != _riderPoint(old.order)) {
      final bounds = _map.camera.visibleBounds;
      if (!bounds.contains(_ll(rider))) _fit();
    }
  }

  bool get _demo => context.read<AppRepository>().isDemo;

  /// The rider's own GPS position to show (live or last seen), if any.
  GeoPoint? _riderPoint(FoodOrder o) => o.riderId != null && o.status.isActive ? o.riderPin : null;

  void _fit() {
    final rider = _riderPoint(widget.order);
    _map.fitCamera(CameraFit.coordinates(
      coordinates: [for (final p in _route) _ll(p), _ll(_from), _ll(_to), if (rider != null) _ll(rider)],
      padding: _fitPadding,
      maxZoom: 17,
    ));
    _userMoved = false;
  }

  // Built once: rebuilding the tile layer (or its provider) on every animation
  // frame would cancel tile downloads before they finish.
  late final MapOptions _options = MapOptions(
    initialCameraFit: CameraFit.coordinates(
      coordinates: [
        _ll(_from),
        _ll(_to),
        if (_riderPoint(widget.order) != null) _ll(_riderPoint(widget.order)!),
      ],
      padding: _fitPadding,
      maxZoom: 17,
    ),
    interactionOptions: const InteractionOptions(
      flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom | InteractiveFlag.flingAnimation,
    ),
    onMapReady: () => _ready = true,
    onPositionChanged: (_, hasGesture) {
      if (hasGesture && !_userMoved) setState(() => _userMoved = true);
    },
  );
  final _tileProvider = NetworkTileProvider();
  Widget? _tiles;

  Widget _tileLayer() => _tiles ??= TileLayer(
        urlTemplate: AppConfig.mapTilesUrl,
        subdomains: AppConfig.mapTilesSubdomains,
        maxNativeZoom: 19,
        userAgentPackageName: 'com.hellofood.food_delivery_app',
        tileProvider: _tileProvider,
      );

  /// Route lines and pins with the rider drawn at [rider].
  List<Widget> _layers(LatLng? rider, {required bool onTrip, required bool towardsPickup}) {
    final route = [for (final p in _route) _ll(p)];
    var travelled = <LatLng>[];
    var remaining = route;
    if (rider != null && onTrip) {
      final p = Geo.project(_route, _gp(rider));
      travelled = [...route.take(p.segment + 1), _ll(p.point)];
      remaining = [_ll(p.point), ...route.skip(p.segment + 1)];
    }
    return [
      PolylineLayer(
        polylines: [
          if (rider != null && towardsPickup)
            Polyline(
              points: [rider, _ll(_from)],
              strokeWidth: 3,
              color: AppColors.muted.withValues(alpha: 0.8),
              pattern: StrokePattern.dashed(segments: const [6, 6]),
            ),
          if (travelled.length > 1) Polyline(points: travelled, strokeWidth: 5, color: AppColors.muted.withValues(alpha: 0.55)),
          Polyline(
            points: remaining,
            strokeWidth: 5,
            color: AppColors.primary,
            borderStrokeWidth: 2,
            borderColor: Colors.white,
            pattern: _road != null ? const StrokePattern.solid() : StrokePattern.dashed(segments: const [10, 8]),
          ),
        ],
      ),
      MarkerLayer(
        markers: [
          Marker(
            point: _ll(_from),
            width: 46,
            height: 46,
            child: _PinBubble(child: Text(widget.order.restaurantEmoji, style: const TextStyle(fontSize: 22))),
          ),
          Marker(
            point: _ll(_to),
            width: 46,
            height: 46,
            child: const _PinBubble(color: AppColors.primary, child: Icon(Icons.home_rounded, color: Colors.white, size: 24)),
          ),
          if (rider != null) Marker(point: rider, width: 50, height: 50, child: const _RiderMarker()),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final demo = _demo;
    final snap = tripOf(o, route: _road);
    final pickedUp = o.status == OrderStatus.pickedUp;
    final gps = demo ? null : _riderPoint(o); // live or last-seen GPS
    final stale = gps != null && !o.hasLiveRider;
    final waitingForGps = !demo && o.riderId != null && o.status.isActive && gps == null;

    final Widget overlay;
    if (gps != null && !stale) {
      // Live GPS: glide the rider between updates.
      overlay = TweenAnimationBuilder<LatLng>(
        tween: _LatLngTween(end: _ll(gps)),
        duration: const Duration(milliseconds: 1500),
        curve: Curves.easeInOut,
        builder: (_, p, _) => Stack(children: _layers(p, onTrip: pickedUp, towardsPickup: !pickedUp)),
      );
    } else if (gps != null) {
      overlay = Stack(children: _layers(_ll(gps), onTrip: pickedUp, towardsPickup: !pickedUp));
    } else if (!waitingForGps && pickedUp) {
      // Demo: animate the simulated ride along the road.
      overlay = TweenAnimationBuilder<double>(
        tween: Tween(end: snap.progress),
        duration: const Duration(milliseconds: 950),
        curve: Curves.easeInOut,
        builder: (_, p, _) => Stack(children: _layers(_ll(pointAlong(_route, p)), onTrip: true, towardsPickup: false)),
      );
    } else {
      final rider = waitingForGps || snap.rider == null ? null : _ll(snap.rider!);
      overlay = Stack(children: _layers(rider, onTrip: o.status == OrderStatus.delivered, towardsPickup: false));
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: _options,
              children: [
                _tileLayer(),
                // Soften the street map so the route and pins stand out.
                const IgnorePointer(child: SizedBox.expand(child: ColoredBox(color: Color(0x47FFFFFF)))),
                overlay,
              ],
            ),
            Positioned(
              left: 12,
              right: 66,
              bottom: 12,
              child: Align(
                alignment: Alignment.centerLeft,
                child: _MapChip(
                  live: gps != null && !stale,
                  icon: waitingForGps ? Icons.gps_not_fixed_rounded : Icons.route_rounded,
                  text: _chipText(o, snap, gps: gps, stale: stale, waitingForGps: waitingForGps),
                ),
              ),
            ),
            Positioned(
              right: 10,
              bottom: 10,
              child: Material(
                color: Colors.white,
                shape: const CircleBorder(),
                elevation: 3,
                child: IconButton(
                  tooltip: 'Show whole route',
                  onPressed: _fit,
                  icon: Icon(Icons.center_focus_strong_rounded, color: _userMoved ? AppColors.primary : AppColors.body),
                ),
              ),
            ),
            const Positioned(
              right: 8,
              top: 6,
              child: Text(AppConfig.mapAttribution, style: TextStyle(fontSize: 9, color: Colors.black54)),
            ),
          ],
        ),
      ),
    );
  }

  String _chipText(FoodOrder o, TripSnapshot snap, {GeoPoint? gps, required bool stale, required bool waitingForGps}) {
    if (o.status == OrderStatus.delivered) return 'Delivered · ${distanceText(snap.totalMeters)} trip';
    final seen = stale && o.riderLocAge != null ? 'Last seen ${_ago(o.riderLocAge!)} · ' : '';
    if (o.status == OrderStatus.pickedUp) {
      if (waitingForGps) return "On the way · waiting for the rider's GPS";
      if (snap.arrived) return widget.riderView ? "You've arrived" : '${seen}Rider has arrived';
      final left = snap.remainingMeters;
      return '$seen${distanceText(left)} away · ~${minutesLeft(left)} min';
    }
    if (o.riderId != null && o.status.isActive && gps != null && snap.toPickupMeters != null) {
      final d = snap.toPickupMeters!;
      if (widget.riderView) return d < 100 ? "You're at the restaurant" : "You're ${distanceText(d)} from the restaurant";
      return d < 100 ? '${seen}Rider is at the restaurant' : '${seen}Rider is ${distanceText(d)} from the restaurant';
    }
    return '${distanceText(snap.totalMeters)} route · ~${DeliveryModel.travelMinutes(snap.totalMeters / 1000)} min ride';
  }

  static String _ago(Duration d) => d.inMinutes < 1 ? 'just now' : '${d.inMinutes} min ago';

  @override
  void dispose() {
    _clock?.cancel();
    // The tile layer disposes its own provider.
    _map.dispose();
    super.dispose();
  }
}

class _LatLngTween extends Tween<LatLng> {
  _LatLngTween({super.end});

  @override
  LatLng lerp(double t) {
    final a = begin ?? end!, b = end ?? begin!;
    return LatLng(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t);
  }
}

class _PinBubble extends StatelessWidget {
  const _PinBubble({required this.child, this.color = Colors.white});
  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 10, offset: Offset(0, 3))],
      ),
      child: child,
    );
  }
}

class _RiderMarker extends StatelessWidget {
  const _RiderMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.brandGradient,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: 0.45), blurRadius: 14, spreadRadius: 2)],
      ),
      child: const Icon(Icons.delivery_dining_rounded, color: Colors.white, size: 26),
    );
  }
}

class _MapChip extends StatelessWidget {
  const _MapChip({required this.icon, required this.text, this.live = false});
  final IconData icon;
  final String text;
  final bool live;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: kSoftShadow),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (live) ...[
            const _LiveDot(),
            const SizedBox(width: 6),
            const Text('LIVE', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w800, fontSize: 11, letterSpacing: 0.6)),
            const SizedBox(width: 8),
          ] else ...[
            Icon(icon, size: 16, color: AppColors.primary),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// A pulsing green dot: the rider's position is coming in live.
class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 12,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (_, _) => Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: 6 + 6 * _pulse.value,
              height: 6 + 6 * _pulse.value,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.success.withValues(alpha: 0.35 * (1 - _pulse.value)),
              ),
            ),
            Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.success),
            ),
          ],
        ),
      ),
    );
  }
}
