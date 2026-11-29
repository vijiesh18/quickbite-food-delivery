import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/batching.dart';
import '../../core/format.dart';
import '../../core/location.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/rider_tracker.dart';
import '../../core/routes.dart';
import '../shared/chat_page.dart';
import '../shared/handover.dart';
import '../shared/live_map.dart';
import '../shared/order_widgets.dart';
import 'rider_shell.dart';

class RiderActivePage extends StatefulWidget {
  const RiderActivePage({super.key, required this.orders, required this.loading, required this.onFindJobs});

  /// The rider's active trip, oldest job first (several when batched).
  final List<FoodOrder> orders;
  final bool loading;
  final VoidCallback onFindJobs;

  @override
  State<RiderActivePage> createState() => _RiderActivePageState();
}

class _RiderActivePageState extends State<RiderActivePage> {
  bool _busy = false;

  /// The order shown below the trip plan (a batched trip has several).
  String? _selectedId;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Opens turn-by-turn directions in Google Maps (app or browser).
  Future<void> _navigate(double? lat, double? lng, String address) async {
    final destination = lat != null && lng != null ? '$lat,$lng' : address;
    final uri = Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': destination, 'travelmode': 'driving'});
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) showSnack(context, "Couldn't open maps on this device.", error: true);
  }

  Future<void> _pickup(FoodOrder o) => _run(() async {
        final repo = context.read<AppRepository>();
        final trip = context.read<TripController>();
        await repo.updateOrderStatus(o.id, OrderStatus.pickedUp);
        await repo.updateRiderProgress(o.id, 0);
        // Demo: one phone can't ride the route, so simulate the trip.
        // Live: the phone's GPS moves the rider on the customer's map.
        if (repo.isDemo) trip.start(o);
      });

  Future<void> _deliver(FoodOrder o) async {
    if (tripOf(o).progress < 0.95 && o.riderProgress < 0.95) {
      final ok = await confirmDialog(
        context,
        title: 'Mark as delivered?',
        message: 'You are still on the way. Only confirm once the customer has the order.',
        confirm: 'Delivered',
      );
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    final demo = context.read<AppRepository>().isDemo;
    final how = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Hand over the order', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(
                'Ask ${o.customerName} for the 4-digit delivery code in their app.'
                '${demo && o.handoverCode.isNotEmpty ? '\nDemo hint: the code is ${o.handoverCode}.' : ''}',
                style: const TextStyle(color: AppColors.body, height: 1.4),
              ),
              const SizedBox(height: 16),
              GradientButton(label: 'Enter delivery code', icon: Icons.pin_rounded, onPressed: () => Navigator.pop(ctx, 'otp')),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'photo'),
                icon: const Icon(Icons.photo_camera_rounded),
                label: const Text('Customer not answering? Leave it and take a photo'),
              ),
            ],
          ),
        ),
      ),
    );
    if (how == null || !mounted) return;
    String? photo;
    if (how == 'otp') {
      final ok = await askHandoverCode(context, expected: o.handoverCode, title: 'Delivery code');
      if (!ok) return;
    } else {
      photo = await takeProofPhoto(context);
      if (photo == null) return;
    }
    if (!mounted) return;
    final trip = context.read<TripController>();
    await _run(() async {
      trip.stop(o.id);
      await context.read<AppRepository>().completeHandover(o.id, handover: how, photo: photo);
    });
    if (mounted) {
      setState(() => _selectedId = null); // on to the next stop
      showSnack(context, '🎉 Delivered! ${money(o.riderPayout)} added to your earnings.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final orders = widget.orders;
    final trip = context.watch<TripController>();
    if (widget.loading) return const Center(child: CircularProgressIndicator());
    final plan = Batching.plan(orders);
    final o = orders.where((x) => x.id == _selectedId).firstOrNull ?? plan.firstOrNull?.order ?? orders.firstOrNull;
    if (o == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Active delivery'), automaticallyImplyLeading: false),
        body: EmptyState(
          emoji: '🛵',
          title: 'No active delivery',
          message: 'Accept a request from the Jobs tab to start delivering.',
          actionLabel: 'Find jobs',
          onAction: widget.onFindJobs,
        ),
      );
    }

    final pickedUp = o.status == OrderStatus.pickedUp;
    final running = trip.isRunning(o.id);
    final demo = context.read<AppRepository>().isDemo;
    final snap = tripOf(o);
    final arrived = pickedUp && (o.riderProgress >= 1 || (snap.live && snap.arrived));

    return Scaffold(
      appBar: AppBar(
        title: Text(orders.length > 1 ? 'Eco trip · ${orders.length} orders' : 'Delivery #${o.id}'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (orders.length > 1) _TripPlan(plan: plan, selected: o.id, onSelect: (id) => setState(() => _selectedId = id)),
          Stack(
            children: [
              LiveDeliveryMap(order: o, height: 300, riderView: true),
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: kSoftShadow),
                  child: Text(
                    !pickedUp
                        ? (snap.toPickupMeters == null
                            ? 'Head to pickup'
                            : snap.toPickupMeters! < 100
                                ? 'At the restaurant'
                                : '${distanceText(snap.toPickupMeters!)} to pickup')
                        : arrived
                            ? "You've arrived"
                            : '${etaMinutes(o)} min to drop',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => pickedUp
                  ? _navigate(o.address.latitude, o.address.longitude, o.address.full)
                  : _navigate(o.restaurantLat, o.restaurantLng, o.restaurantAddress),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              icon: const Icon(Icons.navigation_rounded),
              label: Text(pickedUp ? 'Navigate to customer' : 'Navigate to ${o.restaurantName}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 14),
          if (!demo) const _GpsStatus(),
          if (o.payment == PaymentMethod.cod)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: InfoBanner(
                icon: Icons.payments_rounded,
                color: AppColors.accent,
                text: 'Cash order — collect ${money(o.total)} from the customer.',
              ),
            ),
          AppCard(
            margin: const EdgeInsets.only(bottom: 14),
            child: Column(
              children: [
                _StepTile(
                  index: 1,
                  title: 'Pick up from ${o.restaurantName}',
                  subtitle: o.restaurantAddress,
                  done: pickedUp,
                  active: !pickedUp,
                  trailing: const Icon(Icons.storefront_rounded, color: AppColors.muted),
                ),
                const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
                _StepTile(
                  index: 2,
                  title: 'Deliver to ${o.customerName}',
                  subtitle: [o.address.full, if (o.address.instructions.isNotEmpty) '📝 ${o.address.instructions}'].join('\n'),
                  done: false,
                  active: pickedUp,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Chat with ${o.customerName}',
                        onPressed: () => Navigator.of(context).push(slideRoute(ChatPage(order: o))),
                        style: IconButton.styleFrom(backgroundColor: AppColors.info.withValues(alpha: 0.12)),
                        icon: const Icon(Icons.chat_bubble_rounded, color: AppColors.info, size: 20),
                      ),
                      const SizedBox(width: 4),
                      CallButton(name: o.customerName, phone: o.customerPhone),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (pickedUp) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: snap.progress,
                minHeight: 10,
                backgroundColor: AppColors.line,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              arrived
                  ? "You're at the drop location"
                  : '${distanceText(snap.remainingMeters)} to go · ${(snap.progress * 100).round()}% of the trip done',
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
          ],
          _action(o, running, demo),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Order items',
            trailing: Text(plural(o.itemCount, 'item'), style: const TextStyle(color: AppColors.muted)),
            child: OrderLinesList(lines: o.lines),
          ),
        ],
      ),
    );
  }

  Widget _action(FoodOrder o, bool running, bool demo) {
    switch (o.status) {
      case OrderStatus.accepted:
      case OrderStatus.preparing:
        return const InfoBanner(
          icon: Icons.soup_kitchen_rounded,
          color: AppColors.accent,
          text: 'The kitchen is still cooking. Head to the restaurant — you can confirm pickup once it is marked ready.',
        );
      case OrderStatus.ready:
        return GradientButton(
          label: 'Confirm pickup',
          icon: Icons.shopping_bag_rounded,
          loading: _busy,
          onPressed: () => _pickup(o),
        );
      case OrderStatus.pickedUp:
        return Row(
          children: [
            if (demo && !running && o.riderProgress < 1) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.read<TripController>().start(o, from: o.riderProgress),
                  icon: const Icon(Icons.navigation_rounded),
                  label: const Text('Resume trip'),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: GradientButton(
                label: 'Mark as delivered',
                icon: Icons.check_circle_rounded,
                loading: _busy,
                onPressed: () => _deliver(o),
              ),
            ),
          ],
        );
      case OrderStatus.placed:
      case OrderStatus.delivered:
      case OrderStatus.cancelled:
        return const SizedBox.shrink();
    }
  }
}

class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.done,
    required this.active,
    required this.trailing,
  });

  final int index;
  final String title;
  final String subtitle;
  final bool done;
  final bool active;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final color = done ? AppColors.success : (active ? AppColors.primary : AppColors.muted);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: done
              ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
              : Text('$index', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.w700, color: active || done ? AppColors.ink : AppColors.muted)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4)),
            ],
          ),
        ),
        trailing,
      ],
    );
  }
}

/// Live mode: whether this phone is sharing its GPS with the customer.
class _GpsStatus extends StatelessWidget {
  const _GpsStatus();

  @override
  Widget build(BuildContext context) {
    final tracker = context.watch<RiderTracker>();
    final Widget child;
    switch (tracker.state) {
      case ShareState.error:
        final e = tracker.error;
        final settings = e?.canOpenSettings ?? false;
        child = InfoBanner(
          icon: Icons.location_off_rounded,
          color: AppColors.nonVeg,
          text: "${e?.message ?? 'Location is unavailable.'} The customer can't see you on the map until it works.",
          action: settings ? 'Settings' : 'Try again',
          onAction: () async {
            if (settings) {
              if (e!.problem == LocationProblem.serviceOff) {
                await Geolocator.openLocationSettings();
              } else {
                await Geolocator.openAppSettings();
              }
            }
            tracker.retry();
          },
        );
      case ShareState.starting:
      case ShareState.off:
        child = const InfoBanner(icon: Icons.gps_not_fixed_rounded, text: 'Getting your GPS location…');
      case ShareState.live:
        final p = tracker.last;
        final sent = tracker.lastSentAt;
        child = InfoBanner(
          icon: Icons.share_location_rounded,
          color: AppColors.success,
          text: [
            'Sharing your live location with the customer',
            if (p != null) ' (±${p.accuracy.round()} m)',
            if (sent != null) ', updated ${clockTime(sent)}',
            if (kIsWeb) '. Keep this page open while delivering.' else '.',
          ].join(),
        );
    }
    return Padding(padding: const EdgeInsets.only(bottom: 14), child: child);
  }
}


/// Batched trip: every stop in the best order. Tap one to see that order.
class _TripPlan extends StatelessWidget {
  const _TripPlan({required this.plan, required this.selected, required this.onSelect});
  final List<TripStop> plan;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final km = Batching.tripKm(plan);
    final payout = {for (final s in plan) s.order.id: s.order.riderPayout}.values.fold<double>(0, (a, b) => a + b);
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('🌿', style: TextStyle(fontSize: 20)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    plan.any((s) => s.pickup)
                        ? '${plan.length} stops · about ${km.toStringAsFixed(1)} km'
                        : '${plural(plan.length, 'drop')} left',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
              Text(money(payout), style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w800, fontSize: 16)),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < plan.length; i++)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onSelect(plan[i].order.id),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: plan[i].order.id == selected ? AppColors.primary.withValues(alpha: 0.07) : AppColors.field,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: plan[i].pickup ? AppColors.primary : AppColors.success,
                      child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 10),
                    Icon(plan[i].pickup ? Icons.storefront_rounded : Icons.home_rounded, size: 18, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        plan[i].pickup
                            ? 'Pick up at ${plan[i].order.restaurantName}'
                            : 'Drop to ${plan[i].order.customerName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    Text('#${plan[i].order.id}', style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
