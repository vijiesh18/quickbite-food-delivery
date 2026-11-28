import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/live.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';

/// Where the orders are: restaurants glow by how many orders they had in
/// the last 3 hours (plus how busy they usually are), so riders can wait
/// where the next job is likely to come from.
class DemandMapCard extends StatelessWidget {
  const DemandMapCard({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.read<AppRepository>();
    return Live<List<FoodOrder>>(
      stream: repo.watchRecentOrders,
      loading: const SizedBox(height: 260, child: Center(child: CircularProgressIndicator())),
      builder: (context, recent) {
        final catalog = context.watch<Catalog>();
        final counts = <String, int>{};
        for (final o in recent) {
          counts[o.restaurantId] = (counts[o.restaurantId] ?? 0) + 1;
        }
        final spots = <({Restaurant r, int orders, double heat})>[
          for (final r in catalog.restaurants)
            if (r.hasPin)
              (
                r: r,
                orders: counts[r.id] ?? 0,
                // Recent orders count most; popularity hints at what's usual.
                heat: (counts[r.id] ?? 0) + math.min(1.5, r.ratingCount / 2000),
              ),
        ]..sort((a, b) => b.heat.compareTo(a.heat));
        if (spots.isEmpty) return const SizedBox.shrink();
        final total = counts.values.fold(0, (a, b) => a + b);
        final hot = spots.where((s) => s.orders > 0).take(3).toList();
        return AppCard(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.local_fire_department_rounded, color: AppColors.primary),
                  const SizedBox(width: 6),
                  const Expanded(child: Text('Demand near you', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                  Text('${total == 0 ? 'No' : total} orders · last 3 h', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ],
              ),
              const SizedBox(height: 10),
              _HeatMap(spots: spots),
              const SizedBox(height: 10),
              if (hot.isEmpty)
                const Text('Quiet right now. Brighter circles are places that are usually busy.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12.5))
              else
                for (final s in hot)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Text(s.r.emoji, style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(s.r.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                        Text('${s.orders} order${s.orders == 1 ? '' : 's'}',
                            style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ],
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _HeatMap extends StatefulWidget {
  const _HeatMap({required this.spots});
  final List<({Restaurant r, int orders, double heat})> spots;

  @override
  State<_HeatMap> createState() => _HeatMapState();
}

class _HeatMapState extends State<_HeatMap> {
  // Tiles and options are built once so tile downloads aren't cancelled.
  late final Widget _tiles = TileLayer(
    urlTemplate: AppConfig.mapTilesUrl,
    subdomains: AppConfig.mapTilesSubdomains,
    maxNativeZoom: 19,
    userAgentPackageName: 'com.hellofood.food_delivery_app',
  );

  late final MapOptions _options = MapOptions(
    initialCameraFit: CameraFit.coordinates(
      coordinates: [for (final s in _focus) LatLng(s.r.latitude!, s.r.longitude!)],
      padding: const EdgeInsets.all(36),
      maxZoom: 14.5,
    ),
    interactionOptions: const InteractionOptions(
      flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom | InteractiveFlag.doubleTapZoom,
    ),
  );

  /// Frame the busy places (or, when it's quiet, the nearest restaurants).
  List<({Restaurant r, int orders, double heat})> get _focus {
    final busy = widget.spots.where((s) => s.orders > 0).toList();
    final pool = busy.length >= 2 ? busy : widget.spots.where((s) => !s.r.tooFar).toList();
    return (pool.isEmpty ? widget.spots : pool).take(12).toList();
  }

  @override
  Widget build(BuildContext context) {
    final maxHeat = widget.spots.fold<double>(0.1, (m, s) => math.max(m, s.heat));
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 210,
        child: FlutterMap(
          options: _options,
          children: [
            _tiles,
            const IgnorePointer(child: SizedBox.expand(child: ColoredBox(color: Color(0x40FFFFFF)))),
            CircleLayer(
              circles: [
                for (final s in widget.spots)
                  for (final ring in const [1.0, 0.6, 0.3])
                    CircleMarker(
                      point: LatLng(s.r.latitude!, s.r.longitude!),
                      useRadiusInMeter: true,
                      radius: (220 + 650 * (s.heat / maxHeat)) * ring,
                      color: Color.lerp(const Color(0xFFFFB020), AppColors.primary, s.heat / maxHeat)!
                          .withValues(alpha: (0.10 + 0.22 * (s.heat / maxHeat)) * (ring == 1.0 ? 0.7 : 1)),
                    ),
              ],
            ),
            MarkerLayer(
              markers: [
                for (final s in widget.spots)
                  Marker(
                    point: LatLng(s.r.latitude!, s.r.longitude!),
                    width: 30,
                    height: 30,
                    child: Container(
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: kSoftShadow),
                      child: Text(s.r.emoji, style: const TextStyle(fontSize: 15)),
                    ),
                  ),
              ],
            ),
            const Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: EdgeInsets.all(6),
                child: Text(AppConfig.mapAttribution, style: TextStyle(fontSize: 9, color: Colors.black54)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
