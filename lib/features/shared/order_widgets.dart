import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// Best-guess minutes until the food reaches the customer.
int etaMinutes(FoodOrder o) {
  switch (o.status) {
    case OrderStatus.placed:
      return o.prepMinutes + o.travelMinutes + 3;
    case OrderStatus.accepted:
      return o.prepMinutes + o.travelMinutes;
    case OrderStatus.preparing:
      final started = o.timeOf(OrderStatus.preparing) ?? DateTime.now();
      final elapsed = DateTime.now().difference(started).inMinutes;
      return math.max(2, o.prepMinutes - elapsed) + o.travelMinutes;
    case OrderStatus.ready:
      return o.travelMinutes + 2;
    case OrderStatus.pickedUp:
      return math.max(1, (o.travelMinutes * (1 - o.riderProgress)).ceil());
    case OrderStatus.delivered:
    case OrderStatus.cancelled:
      return 0;
  }
}

/// Titled white card used to group content on detail screens.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class StatusTimeline extends StatelessWidget {
  const StatusTimeline({super.key, required this.order});
  final FoodOrder order;

  @override
  Widget build(BuildContext context) {
    if (order.status == OrderStatus.cancelled) {
      final at = order.timeOf(OrderStatus.cancelled);
      return _Step(
        status: OrderStatus.cancelled,
        done: true,
        current: true,
        last: true,
        time: at,
      );
    }
    final current = order.status.index;
    final steps = OrderStatus.timeline;
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          _Step(
            status: steps[i],
            done: steps[i].index <= current,
            current: steps[i].index == current,
            last: i == steps.length - 1,
            time: order.timeOf(steps[i]),
            subtitle: steps[i] == OrderStatus.pickedUp && order.riderName != null ? 'with ${order.riderName}' : null,
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.status,
    required this.done,
    required this.current,
    required this.last,
    this.time,
    this.subtitle,
  });

  final OrderStatus status;
  final bool done;
  final bool current;
  final bool last;
  final DateTime? time;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final color = done ? AppColors.status(status) : AppColors.line;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 34,
            child: Column(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: done ? color : Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: color, width: 2),
                    boxShadow: current
                        ? [BoxShadow(color: color.withValues(alpha: 0.4), blurRadius: 12, spreadRadius: 1)]
                        : null,
                  ),
                  child: Icon(status.icon, size: 16, color: done ? Colors.white : AppColors.muted),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2.5,
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      color: done && !current ? color : AppColors.line,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(top: 5, bottom: last ? 0 : 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          status.label,
                          style: TextStyle(
                            fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                            color: done ? AppColors.ink : AppColors.muted,
                          ),
                        ),
                      ),
                      if (time != null)
                        Text(clockTime(time!), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ],
                  ),
                  if (current || subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        subtitle ?? status.detail,
                        style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OrderLinesList extends StatelessWidget {
  const OrderLinesList({super.key, required this.lines});
  final List<OrderLine> lines;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                VegMark(isVeg: l.isVeg, size: 13),
                const SizedBox(width: 10),
                Text('${l.qty} ×', style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                Expanded(child: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w500))),
                Text(money(l.total), style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
      ],
    );
  }
}

class BillDetails extends StatelessWidget {
  const BillDetails({
    super.key,
    required this.subtotal,
    required this.deliveryFee,
    required this.platformFee,
    required this.taxes,
    required this.discount,
    required this.total,
    this.promoCode,
    this.waivedDeliveryFee,
  });

  factory BillDetails.ofOrder(FoodOrder o) => BillDetails(
        subtotal: o.subtotal,
        deliveryFee: o.deliveryFee,
        platformFee: o.platformFee,
        taxes: o.taxes,
        discount: o.discount,
        total: o.total,
        promoCode: o.promoCode,
      );

  final double subtotal;
  final double deliveryFee;
  final double platformFee;
  final double taxes;
  final double discount;
  final double total;
  final String? promoCode;

  /// Shown struck-through when a promo makes delivery free.
  final double? waivedDeliveryFee;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _row('Item total', money(subtotal)),
        _row(
          'Delivery fee',
          deliveryFee == 0 ? 'FREE' : money(deliveryFee),
          strike: waivedDeliveryFee != null && waivedDeliveryFee! > 0 ? money(waivedDeliveryFee!) : null,
          valueColor: deliveryFee == 0 ? AppColors.success : null,
        ),
        _row('Platform fee', money(platformFee)),
        _row('GST & restaurant charges', money(taxes)),
        if (discount > 0)
          _row(promoCode == null ? 'Discount' : 'Discount ($promoCode)', '-${money(discount)}', valueColor: AppColors.success),
        const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
        Row(
          children: [
            const Expanded(child: Text('To pay', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
            Text(money(total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          ],
        ),
      ],
    );
  }

  Widget _row(String label, String value, {String? strike, Color? valueColor}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(color: AppColors.body))),
            if (strike != null) ...[
              Text(strike, style: const TextStyle(color: AppColors.muted, decoration: TextDecoration.lineThrough)),
              const SizedBox(width: 6),
            ],
            Text(value, style: TextStyle(fontWeight: FontWeight.w600, color: valueColor ?? AppColors.ink)),
          ],
        ),
      );
}

/// Compact order summary card used in order lists for every role.
class OrderCard extends StatelessWidget {
  const OrderCard({super.key, required this.order, this.onTap, this.footer, this.showCustomer = false});
  final FoodOrder order;
  final VoidCallback? onTap;
  final Widget? footer;
  final bool showCustomer;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FoodArt(emoji: order.restaurantEmoji, color: order.restaurantColorValue, width: 50, height: 50, radius: 16),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      showCustomer ? order.customerName : order.restaurantName,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '#${order.id} • ${dateTimeLabel(order.createdAt)}',
                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              StatusChip(status: order.status),
            ],
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider()),
          Text(
            order.itemsSummary,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: AppColors.body, fontSize: 13.5, height: 1.4),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(money(order.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(width: 8),
              Text('• ${order.payment.label}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              const Spacer(),
              ?footer,
            ],
          ),
        ],
      ),
    );
  }
}

/// Address + payment rows for detail screens.
class DeliveryInfo extends StatelessWidget {
  const DeliveryInfo({super.key, required this.order});
  final FoodOrder order;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _InfoRow(
          icon: order.address.icon,
          title: '${order.address.label} • ${order.customerName}',
          subtitle: [
            order.address.full,
            if (order.address.instructions.isNotEmpty) 'Note: ${order.address.instructions}',
          ].join('\n'),
        ),
        const SizedBox(height: 12),
        _InfoRow(
          icon: order.payment.icon,
          title: order.payment.label,
          subtitle: order.payment == PaymentMethod.cod ? 'Pay ${money(order.total)} on delivery' : 'Paid ${money(order.total)}',
        ),
        if (order.note.isNotEmpty) ...[
          const SizedBox(height: 12),
          _InfoRow(icon: Icons.sticky_note_2_outlined, title: 'Cooking instructions', subtitle: order.note),
        ],
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: AppColors.field, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: AppColors.body, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 2),
              Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4)),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Call" button for customer/rider/restaurant contacts. Real calling needs
/// the url_launcher package; here it shows the number.
class CallButton extends StatelessWidget {
  const CallButton({super.key, required this.name, required this.phone});
  final String name;
  final String phone;

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      onPressed: () => showSnack(context, phone.isEmpty ? 'No phone number for $name' : 'Call $name at $phone'),
      style: IconButton.styleFrom(backgroundColor: AppColors.success.withValues(alpha: 0.12)),
      icon: const Icon(Icons.call_rounded, color: AppColors.success),
    );
  }
}
