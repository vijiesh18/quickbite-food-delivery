import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../shared/live_map.dart';
import '../shared/order_widgets.dart';
import 'rider_shell.dart';

class RiderActivePage extends StatefulWidget {
  const RiderActivePage({super.key, required this.order, required this.loading, required this.onFindJobs});
  final FoodOrder? order;
  final bool loading;
  final VoidCallback onFindJobs;

  @override
  State<RiderActivePage> createState() => _RiderActivePageState();
}

class _RiderActivePageState extends State<RiderActivePage> {
  bool _busy = false;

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
        trip.start(o.id);
      });

  Future<void> _deliver(FoodOrder o) async {
    if (o.riderProgress < 0.95) {
      final ok = await confirmDialog(
        context,
        title: 'Mark as delivered?',
        message: 'You are still on the way. Only confirm once the customer has the order.',
        confirm: 'Delivered',
      );
      if (!ok || !mounted) return;
    }
    final trip = context.read<TripController>();
    await _run(() async {
      trip.stop();
      await context.read<AppRepository>().updateOrderStatus(o.id, OrderStatus.delivered);
    });
    if (mounted) {
      showSnack(context, '🎉 Delivered! ${money(o.riderPayout)} added to your earnings.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final trip = context.watch<TripController>();
    if (widget.loading) return const Center(child: CircularProgressIndicator());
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

    return Scaffold(
      appBar: AppBar(title: Text('Delivery #${o.id}'), automaticallyImplyLeading: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Stack(
            children: [
              LiveDeliveryMap(order: o, height: 300),
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: kSoftShadow),
                  child: Text(
                    !pickedUp
                        ? 'Head to pickup'
                        : o.riderProgress >= 1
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
                  trailing: CallButton(name: o.customerName, phone: o.customerPhone),
                ),
              ],
            ),
          ),
          if (pickedUp) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: o.riderProgress,
                minHeight: 10,
                backgroundColor: AppColors.line,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              running ? 'Trip in progress… ${(o.riderProgress * 100).round()}%' : 'Trip ${(o.riderProgress * 100).round()}% complete',
              style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 14),
          ],
          _action(o, running),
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

  Widget _action(FoodOrder o, bool running) {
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
            if (!running && o.riderProgress < 1) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => context.read<TripController>().start(o.id, from: o.riderProgress),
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
