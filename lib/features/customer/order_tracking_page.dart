import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/live.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/session.dart';
import '../shared/chat_page.dart';
import '../shared/handover.dart';
import '../shared/live_map.dart';
import '../shared/order_widgets.dart';
import 'group_order_page.dart';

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
    final me = context.watch<Session>().user;
    final isHost = me?.id == o.customerId;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        _StatusHeader(order: o),
        const SizedBox(height: 14),
        if (o.isPickup && o.status != OrderStatus.cancelled) ...[
          _PickupCard(order: o),
          const SizedBox(height: 14),
        ] else if (o.status != OrderStatus.cancelled) ...[
          LiveDeliveryMap(order: o, height: 280),
          const SizedBox(height: 14),
        ],
        if (o.status.isActive && o.status != OrderStatus.placed && isHost) HandoverCodeCard(order: o),
        if (o.eco && o.status.isActive && !o.isPickup)
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: InfoBanner(
              icon: Icons.eco_rounded,
              color: AppColors.success,
              text: "Eco delivery: your rider may bring another customer's order on the same trip. Thanks for cutting traffic and emissions! 🌿",
            ),
          ),
        if (o.riderName != null && o.status.isActive && !o.isPickup)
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
                if (isHost)
                  IconButton(
                    tooltip: 'Chat with ${o.riderName}',
                    onPressed: () => Navigator.of(context).push(slideRoute(ChatPage(order: o))),
                    style: IconButton.styleFrom(backgroundColor: AppColors.info.withValues(alpha: 0.12)),
                    icon: const Icon(Icons.chat_bubble_rounded, color: AppColors.info),
                  ),
                const SizedBox(width: 6),
                CallButton(name: o.riderName!, phone: o.riderPhone ?? ''),
              ],
            ),
          ),
        if (o.status == OrderStatus.delivered) _DeliveredCard(order: o),
        if (o.isGroup) _GroupSplitCard(order: o),
        SectionCard(title: 'Order status', child: StatusTimeline(order: o)),
        if (o.status == OrderStatus.delivered && isHost) _RateCard(order: o),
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
        if (!o.isPickup) SectionCard(title: 'Delivery details', child: DeliveryInfo(order: o)),
        if (o.status == OrderStatus.placed && isHost)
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
    final until = o.pickupUntilMs == null ? null : DateTime.fromMillisecondsSinceEpoch(o.pickupUntilMs!);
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
                  o.headline,
                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800, height: 1.25),
                ),
                const SizedBox(height: 6),
                Text(
                  o.detail,
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (o.status.isActive && o.isPickup && until != null)
            _Box(color: color, big: clockTime(until).split(' ').first, small: clockTime(until).split(' ').last)
          else if (o.status.isActive)
            _Box(color: color, big: '$eta', small: 'min')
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

class _Box extends StatelessWidget {
  const _Box({required this.color, required this.big, required this.small});
  final Color color;
  final String big;
  final String small;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        child: Column(
          children: [
            Text(big, style: TextStyle(color: color, fontSize: 26, fontWeight: FontWeight.w800, height: 1)),
            Text(small, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

/// Where and when to collect a surplus-deal order.
class _PickupCard extends StatelessWidget {
  const _PickupCard({required this.order});
  final FoodOrder order;

  Future<void> _directions(BuildContext context) async {
    final o = order;
    final dest = o.restaurantLat != null ? '${o.restaurantLat},${o.restaurantLng}' : o.restaurantAddress;
    final uri = Uri.https('www.google.com', '/maps/dir/', {'api': '1', 'destination': dest, 'travelmode': 'walking'});
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
      showSnack(context, "Couldn't open maps on this device.", error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = order;
    final until = o.pickupUntilMs == null ? null : DateTime.fromMillisecondsSinceEpoch(o.pickupUntilMs!);
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FoodArt(emoji: o.restaurantEmoji, color: o.restaurantColorValue, width: 48, height: 48, radius: 14),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Collect from', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                    Text(o.restaurantName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    if (o.restaurantAddress.isNotEmpty)
                      Text(o.restaurantAddress, style: const TextStyle(color: AppColors.body, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          if (until != null) ...[
            const SizedBox(height: 12),
            InfoBanner(
              icon: Icons.schedule_rounded,
              color: AppColors.success,
              text: 'Pick up before ${clockTime(until)} and show your pickup code at the counter.',
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _directions(context),
              icon: const Icon(Icons.directions_walk_rounded),
              label: const Text('Get directions'),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeliveredCard extends StatelessWidget {
  const _DeliveredCard({required this.order});
  final FoodOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(o.handover == 'photo' ? Icons.photo_camera_rounded : Icons.verified_rounded, color: AppColors.success),
              const SizedBox(width: 10),
              Expanded(child: Text(handoverLabel(o), style: const TextStyle(fontWeight: FontWeight.w700))),
            ],
          ),
          if (o.proofPhoto != null) ...[
            const SizedBox(height: 10),
            const Text('Your rider left a photo of where they left the order:', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
            const SizedBox(height: 8),
            ProofPhoto(base64Jpeg: o.proofPhoto!),
          ],
        ],
      ),
    );
  }
}

/// Who owes what in a group order, and whether they have paid the host.
class _GroupSplitCard extends StatelessWidget {
  const _GroupSplitCard({required this.order});
  final FoodOrder order;

  @override
  Widget build(BuildContext context) {
    final repo = context.read<AppRepository>();
    final me = context.watch<Session>().user;
    return Live<GroupCart?>(
      stream: () => repo.watchGroup(order.groupId!),
      loading: const SizedBox.shrink(),
      builder: (context, group) {
        return SectionCard(
          title: 'Split bill',
          trailing: TextButton(
            onPressed: () => Navigator.of(context).push(slideRoute(GroupOrderPage(code: order.groupId!))),
            child: const Text('Open'),
          ),
          child: Column(
            children: [
              for (final s in order.splits)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      InitialsAvatar(initials: s.name.substring(0, 1).toUpperCase(), size: 32),
                      const SizedBox(width: 10),
                      Expanded(child: Text(s.uid == me?.id ? '${s.name} (you)' : s.name)),
                      Text(money(s.amount), style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(width: 8),
                      Icon(
                        (group?.paid[s.uid] ?? false) ? Icons.check_circle_rounded : Icons.schedule_rounded,
                        size: 18,
                        color: (group?.paid[s.uid] ?? false) ? AppColors.success : AppColors.muted,
                      ),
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
