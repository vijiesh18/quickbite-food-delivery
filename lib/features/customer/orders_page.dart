import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/live.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/cart.dart';
import '../../state/catalog.dart';
import '../../state/customer_nav.dart';
import '../../state/session.dart';
import '../shared/order_widgets.dart';
import 'order_tracking_page.dart';

class OrdersPage extends StatelessWidget {
  const OrdersPage({super.key});

  Future<void> _reorder(BuildContext context, FoodOrder order) async {
    final catalog = context.read<Catalog>();
    final cart = context.read<CartController>();
    final nav = context.read<CustomerNav>();
    final r = catalog.restaurant(order.restaurantId);
    if (r == null || !r.isOpen) {
      showSnack(context, '${order.restaurantName} is not taking orders right now', error: true);
      return;
    }
    if (r.tooFar) {
      showSnack(context, "${order.restaurantName} doesn't deliver to your selected address", error: true);
      return;
    }
    if (!cart.isEmpty && cart.restaurant?.id != r.id) {
      final ok = await confirmDialog(
        context,
        title: 'Replace your cart?',
        message: 'Your cart has dishes from ${cart.restaurant!.name}. Reordering will replace them.',
        confirm: 'Replace',
      );
      if (!ok) return;
      cart.clear();
    }
    var skipped = 0;
    for (final line in order.lines) {
      final food = catalog.food(line.foodId);
      if (food == null || !food.isAvailable) {
        skipped++;
        continue;
      }
      cart.add(food, r, qty: line.qty);
    }
    nav.go(CustomerNav.cart);
    if (skipped > 0 && context.mounted) {
      showSnack(context, '$skipped item(s) are no longer available and were skipped');
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    if (user == null) return const SizedBox.shrink();
    final repo = context.read<AppRepository>();
    return Scaffold(
      appBar: AppBar(title: const Text('My orders'), automaticallyImplyLeading: false),
      body: Live<List<FoodOrder>>(
        key: ValueKey('orders-${user.id}'),
        stream: () => repo.watchCustomerOrders(user.id),
        builder: (context, orders) {
          if (orders.isEmpty) {
            return EmptyState(
              emoji: '🧾',
              title: 'No orders yet',
              message: 'When you place an order, you can track it live from here.',
              actionLabel: 'Start ordering',
              onAction: () => context.read<CustomerNav>().go(CustomerNav.home),
            );
          }
          final active = orders.where((o) => o.status.isActive).toList();
          final past = orders.where((o) => !o.status.isActive).toList();
          void track(FoodOrder o) => Navigator.of(context).push(slideRoute(OrderTrackingPage(orderId: o.id)));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              if (active.isNotEmpty) ...[
                const _Label('In progress'),
                for (final o in active)
                  OrderCard(
                    order: o,
                    onTap: () => track(o),
                    footer: FilledButton.icon(
                      onPressed: () => track(o),
                      style: FilledButton.styleFrom(backgroundColor: AppColors.primary, visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.location_on_rounded, size: 18),
                      label: Text('Track • ${etaMinutes(o)} min'),
                    ),
                  ),
              ],
              if (past.isNotEmpty) ...[
                const _Label('Past orders'),
                for (final o in past)
                  OrderCard(
                    order: o,
                    onTap: () => track(o),
                    footer: OutlinedButton.icon(
                      onPressed: () => _reorder(context, o),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      ),
                      icon: const Icon(Icons.replay_rounded, size: 18),
                      label: const Text('Reorder'),
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 12, 4, 10),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: AppColors.body)),
      );
}
