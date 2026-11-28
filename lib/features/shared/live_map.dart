import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/config.dart';
import '../../core/location.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import 'tracking_map.dart';

/// Real street map for an order: restaurant and customer pins, the road route
/// between them, and the rider moving along it. Falls back to the stylised
/// [TrackingMap] when the order has no coordinates.
class LiveDeliveryMap extends StatelessWidget {
  const LiveDeliveryMap({super.key, required this.order, this.height = 260});

  final FoodOrder order;
  final double height;

  @override
  Widget build(BuildContext context) {
    if (!order.hasRoutePins) return TrackingMap(order: order, height: height);
    return _RealMap(
      // Rebuild the route only if the trip itself changes.
      key: ValueKey('${order.id}-${order.restaurantLat}-${order.address.latitude}'),
      order: order,
      height: height,
    );
  }
}

class _RealMap extends StatefulWidget {
  const _RealMap({super.key, required this.order, required this.height});
  final FoodOrder order;
  final double height;

  @override
  State<_RealMap> createState() => _RealMapState();
}

class _RealMapState extends State<_RealMap> {
  final _map = MapController();
  late final LatLng _from = LatLng(widget.order.restaurantLat!, widget.order.restaurantLng!);
  late final LatLng _to = LatLng(widget.order.address.latitude!, widget.order.address.longitude!);
  late List<LatLng> _route = [_from, _to];
  late List<double> _cumulative = _cumulate(_route);
  double? _routeSeconds;
  bool _roadRoute = false;
  bool _ready = false;
  bool _userMoved = false;

  static const _distance = Distance();

  @override
  void initState() {
    super.initState();
    _loadRoute();
  }

  Future<void> _loadRoute() async {
    final r = await LocationService.route((_from.latitude, _from.longitude), (_to.latitude, _to.longitude));
    if (!mounted || r == null) return;
    setState(() {
      _route = [for (final p in r.points) LatLng(p.$1, p.$2)];
      _cumulative = _cumulate(_route);
      _routeSeconds = r.seconds;
      _roadRoute = true;
    });
    if (_ready && !_userMoved) _fit();
  }

  static List<double> _cumulate(List<LatLng> pts) {
    final out = <double>[0];
    for (var i = 1; i < pts.length; i++) {
      out.add(out.last + _distance(pts[i - 1], pts[i]));
    }
    return out;
  }

  double get _totalMeters => _cumulative.last;

  /// Point [t] (0–1) of the way along the route, and the index of the
  /// route vertex just before it.
  (LatLng, int) _pointAt(double t) {
    final total = _totalMeters;
    if (total <= 0) return (_route.first, 0);
    final d = t.clamp(0.0, 1.0) * total;
    var i = 1;
    while (i < _cumulative.length - 1 && _cumulative[i] < d) {
      i++;
    }
    final a = _route[i - 1], b = _route[i];
    final seg = _cumulative[i] - _cumulative[i - 1];
    final f = seg <= 0 ? 0.0 : (d - _cumulative[i - 1]) / seg;
    return (LatLng(a.latitude + (b.latitude - a.latitude) * f, a.longitude + (b.longitude - a.longitude) * f), i - 1);
  }

  void _fit() {
    _map.fitCamera(CameraFit.coordinates(
      coordinates: [..._route, _from, _to],
      padding: const EdgeInsets.fromLTRB(48, 64, 48, 48),
      maxZoom: 17,
    ));
    _userMoved = false;
  }

  /// How far along the route the rider is, for this order status.
  double? get _riderProgress {
    final o = widget.order;
    return switch (o.status) {
      OrderStatus.pickedUp => o.riderProgress,
      OrderStatus.delivered => 1.0,
      OrderStatus.ready || OrderStatus.preparing || OrderStatus.accepted when o.riderId != null => 0.0,
      _ => null,
    };
  }

  // Built once: rebuilding the tile layer (or its provider) on every animation
  // frame would cancel tile downloads before they finish.
  late final MapOptions _options = MapOptions(
    initialCameraFit: CameraFit.coordinates(
      coordinates: [_from, _to],
      padding: const EdgeInsets.fromLTRB(48, 64, 48, 48),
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

  Widget _tileLayer(BuildContext context) => _tiles ??= TileLayer(
        urlTemplate: AppConfig.mapTilesUrl,
        subdomains: AppConfig.mapTilesSubdomains,
        maxNativeZoom: 19,
        userAgentPackageName: 'com.hellofood.food_delivery_app',
        tileProvider: _tileProvider,
      );


  /// Animates the rider between progress updates.
  Widget _animated(double? target, Widget Function(double p) builder) => TweenAnimationBuilder<double>(
        tween: Tween(end: target ?? 0),
        duration: const Duration(milliseconds: 950),
        curve: Curves.easeInOut,
        builder: (_, p, _) => builder(p),
      );

  @override
  Widget build(BuildContext context) {
    final target = _riderProgress;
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
                _tileLayer(context),
                // Soften the street map so the route and pins stand out.
                const IgnorePointer(child: SizedBox.expand(child: ColoredBox(color: Color(0x47FFFFFF)))),
                _animated(target, (p) {
                  final rider = target == null ? null : _pointAt(p);
                  final travelled = rider == null ? <LatLng>[] : [..._route.take(rider.$2 + 1), rider.$1];
                  final remaining = rider == null ? _route : [rider.$1, ..._route.skip(rider.$2 + 1)];
                  return PolylineLayer(
                    polylines: [
                      if (travelled.length > 1)
                        Polyline(points: travelled, strokeWidth: 5, color: AppColors.muted.withValues(alpha: 0.55)),
                      Polyline(
                        points: remaining,
                        strokeWidth: 5,
                        color: AppColors.primary,
                        borderStrokeWidth: 2,
                        borderColor: Colors.white,
                        pattern: _roadRoute ? const StrokePattern.solid() : StrokePattern.dashed(segments: const [10, 8]),
                      ),
                    ],
                  );
                }),
                _animated(target, (p) {
                  final rider = target == null ? null : _pointAt(p);
                  return MarkerLayer(
                    markers: [
                      Marker(
                        point: _from,
                        width: 46,
                        height: 46,
                        child: _PinBubble(child: Text(widget.order.restaurantEmoji, style: const TextStyle(fontSize: 22))),
                      ),
                      Marker(
                        point: _to,
                        width: 46,
                        height: 46,
                        child: const _PinBubble(
                          color: AppColors.primary,
                          child: Icon(Icons.home_rounded, color: Colors.white, size: 24),
                        ),
                      ),
                      if (rider != null) Marker(point: rider.$1, width: 50, height: 50, child: const _RiderMarker()),
                    ],
                  );
                }),
              ],
            ),
            // Distance / time chip.
            Positioned(
              left: 12,
              bottom: 12,
              child: _animated(
                target,
                (p) => _MapChip(
                  icon: Icons.route_rounded,
                  text: _chipText(target == null ? _totalMeters : _totalMeters * (1 - p), target),
                ),
              ),
            ),
            // Re-centre.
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

  @override
  void dispose() {
    // The tile layer disposes its own provider.
    _map.dispose();
    super.dispose();
  }

  String _chipText(double metersLeft, double? progress) {
    String km(double m) => m < 1000 ? '${m.round()} m' : '${(m / 1000).toStringAsFixed(1)} km';
    if (widget.order.status == OrderStatus.delivered) return 'Delivered · ${km(_totalMeters)} trip';
    final rideMin = _routeSeconds == null ? null : (_routeSeconds! / 60).ceil();
    if (widget.order.status == OrderStatus.pickedUp && progress != null) {
      final left = rideMin == null ? null : (rideMin * (1 - progress)).ceil().clamp(1, 999);
      return '${km(metersLeft)} away${left == null ? '' : ' · ~$left min'}';
    }
    return '${km(_totalMeters)} route${rideMin == null ? '' : ' · ~$rideMin min ride'}';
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
  const _MapChip({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: kSoftShadow),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
        ],
      ),
    );
  }
}
