import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

class RiderEarningsPage extends StatelessWidget {
  const RiderEarningsPage({super.key, required this.orders});
  final List<FoodOrder>? orders;

  @override
  Widget build(BuildContext context) {
    final list = orders;
    if (list == null) return const Center(child: CircularProgressIndicator());

    final delivered = list.where((o) => o.status == OrderStatus.delivered).toList();
    final now = DateTime.now();
    final today = delivered.where((o) => isSameDay(o.timeOf(OrderStatus.delivered) ?? o.createdAt, now)).toList();
    double sum(Iterable<FoodOrder> os) => os.fold(0, (s, o) => s + o.riderPayout);
    final total = sum(delivered);
    final cash = delivered.where((o) => o.payment == PaymentMethod.cod).fold<double>(0, (s, o) => s + o.total);

    return Scaffold(
      appBar: AppBar(title: const Text('Earnings'), automaticallyImplyLeading: false),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Total earnings', style: TextStyle(color: Colors.white.withValues(alpha: 0.85))),
                const SizedBox(height: 4),
                Text(money(total), style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _mini('Today', money(sum(today))),
                    _mini('Trips', '${delivered.length}'),
                    _mini('Per trip', delivered.isEmpty ? '—' : money(total / delivered.length)),
                  ],
                ),
              ],
            ),
          ),
          if (cash > 0) ...[
            const SizedBox(height: 14),
            InfoBanner(
              icon: Icons.account_balance_wallet_outlined,
              color: AppColors.accent,
              text: 'Cash collected from customers: ${money(cash)}. Deposit it at the hub or via the partner app.',
            ),
          ],
          const SizedBox(height: 18),
          const Text('Completed trips', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 10),
          if (delivered.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: EmptyState(emoji: '💰', title: 'No trips yet', message: 'Complete your first delivery to start earning.'),
            )
          else
            for (final o in delivered)
              AppCard(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    FoodArt(emoji: o.restaurantEmoji, color: o.restaurantColorValue, width: 44, height: 44, radius: 14),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${o.restaurantName} → ${o.address.label}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          Text(
                            '#${o.id} • ${dateTimeLabel(o.timeOf(OrderStatus.delivered) ?? o.createdAt)}',
                            style: const TextStyle(color: AppColors.muted, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    Text('+${money(o.riderPayout)}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _mini(String label, String value) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 17)),
            Text(label, style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 12)),
          ],
        ),
      );
}
