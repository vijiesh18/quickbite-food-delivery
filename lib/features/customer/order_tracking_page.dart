import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/live.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../shared/order_widgets.dart';
import '../shared/live_map.dart';

class OrderTrackingPage extends StatelessWidget {
  const OrderTrackingPage({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<AppRepository>();
    return Scaffold(
      appBar: AppBar(title: Text('Order #$orderId')),
      body: Live<FoodOrder?>(
        stream: () => repo.watchOrder(orderId),
        builder: (context, order) => order == null
            ? const EmptyState(emoji: '🧾', title: 'Order not found', message: 'This order may have been removed.')
            : _TrackingBody(order: order),
      ),
    );
  }
}

class _TrackingBody extends StatelessWidget {
  const _TrackingBody({required this.order});
  final FoodOrder order;

  Future<void> _cancel(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel this order?',
      message: 'The restaurant has not confirmed it yet, so you can cancel for free.',
      confirm: 'Cancel order',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    try {
      await context.read<AppRepository>().updateOrderStatus(order.id, OrderStatus.cancelled);
    } on AppException catch (e) {
      if (context.mounted) showSnack(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        _StatusHeader(order: o),
        const SizedBox(height: 14),
        if (o.status != OrderStatus.cancelled) ...[
          LiveDeliveryMap(order: o, height: 280),
          const SizedBox(height: 14),
        ],
        if (o.riderName != null && o.status.isActive)
          AppCard(
            margin: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                InitialsAvatar(initials: o.riderName!.substring(0, 1).toUpperCase(), size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(o.riderName!, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        [
                          o.status == OrderStatus.pickedUp ? 'Your delivery partner is on the way' : 'Heading to the restaurant',
                          if (o.hasLiveRider) ' · live GPS',
                        ].join(),
                        style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                CallButton(name: o.riderName!, phone: o.riderPhone ?? ''),
              ],
            ),
          ),
        SectionCard(title: 'Order status', child: StatusTimeline(order: o)),
        if (o.status == OrderStatus.delivered) _RateCard(order: o),
        SectionCard(
          title: o.restaurantName,
          trailing: FoodArt(emoji: o.restaurantEmoji, color: o.restaurantColorValue, width: 36, height: 36, radius: 12),
          child: Column(
            children: [
              OrderLinesList(lines: o.lines),
              const Divider(),
              const SizedBox(height: 10),
              BillDetails.ofOrder(o),
            ],
          ),
        ),
        SectionCard(title: 'Delivery details', child: DeliveryInfo(order: o)),
        if (o.status == OrderStatus.placed)
          OutlinedButton.icon(
            onPressed: () => _cancel(context),
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.nonVeg),
            icon: const Icon(Icons.close_rounded),
            label: const Text('Cancel order'),
          ),
      ],
    );
  }
}

class _StatusHeader extends StatelessWidget {
  const _StatusHeader({required this.order});
  final FoodOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final color = AppColors.status(o.status);
    final eta = etaMinutes(o);
    final deliveredAt = o.timeOf(OrderStatus.delivered);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [color, Color.lerp(color, Colors.black, 0.2)!],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  o.status.headline,
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, height: 1.25),
                ),
                const SizedBox(height: 6),
                Text(
                  o.status.detail,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (o.status.isActive)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
              child: Column(
                children: [
                  Text('$eta', style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.w800, height: 1)),
                  Text('min', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ),
            )
          else if (deliveredAt != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: Text(clockTime(deliveredAt), style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            )
          else
            Icon(o.status.icon, color: Colors.white, size: 40),
        ],
      ),
    );
  }
}

class _RateCard extends StatefulWidget {
  const _RateCard({required this.order});
  final FoodOrder order;

  @override
  State<_RateCard> createState() => _RateCardState();
}

class _RateCardState extends State<_RateCard> {
  int? _pending;

  @override
  Widget build(BuildContext context) {
    final rating = widget.order.rating ?? _pending;
    return SectionCard(
      title: rating == null ? 'How was your food?' : 'Thanks for rating!',
      child: Row(
        children: [
          StarRow(
            value: (rating ?? 0).toDouble(),
            size: 34,
            onChanged: widget.order.rating != null
                ? null
                : (v) async {
                    setState(() => _pending = v);
                    await context.read<AppRepository>().rateOrder(widget.order.id, v);
                    if (context.mounted) showSnack(context, 'Thanks! Your feedback helps ${widget.order.restaurantName}.');
                  },
          ),
          const Spacer(),
          if (rating != null) Text('$rating / 5', style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
