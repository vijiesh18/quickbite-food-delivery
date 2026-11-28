import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/location.dart';
import '../shared/handover.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';
import '../../state/session.dart';

class RestaurantOrdersPage extends StatefulWidget {
  const RestaurantOrdersPage({super.key, required this.orders});
  final List<FoodOrder>? orders;

  @override
  State<RestaurantOrdersPage> createState() => _RestaurantOrdersPageState();
}

class _RestaurantOrdersPageState extends State<RestaurantOrdersPage> {
  @override
  Widget build(BuildContext context) {
    // Null while signing out (this screen is still fading away).
    final rid = context.watch<Session>().user?.restaurantId;
    if (rid == null) return const SizedBox.shrink();
    final catalog = context.watch<Catalog>();
    final repo = context.read<AppRepository>();
    final r = catalog.restaurant(rid);
    final orders = widget.orders;
    final t = Theme.of(context).textTheme;

    if (r == null || orders == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final now = DateTime.now();
    final today = orders.where((o) => isSameDay(o.createdAt, now)).toList();
    final revenue = today.where((o) => o.status != OrderStatus.cancelled).fold<double>(0, (s, o) => s + o.subtotal);
    final rated = orders.where((o) => o.rating != null).toList();
    final avgRating = rated.isEmpty ? r.rating : rated.fold<int>(0, (s, o) => s + o.rating!) / rated.length;

    final incoming = orders.where((o) => o.status == OrderStatus.placed).toList();
    final kitchen = orders.where((o) => o.status == OrderStatus.accepted || o.status == OrderStatus.preparing).toList();
    final dispatch = orders.where((o) => o.status == OrderStatus.ready || o.status == OrderStatus.pickedUp).toList();
    final history = orders.where((o) => !o.status.isActive).toList();

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: NestedScrollView(
            headerSliverBuilder: (context, _) => [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
                  child: Row(
                    children: [
                      FoodArt(emoji: r.emoji, color: r.colorValue, width: 52, height: 52, radius: 16),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(r.name, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                            Text('Partner dashboard', style: t.bodySmall?.copyWith(color: AppColors.muted)),
                          ],
                        ),
                      ),
                      Column(
                        children: [
                          Switch(
                            value: r.isOpen,
                            onChanged: (v) => repo.setRestaurantOpen(r.id, v),
                          ),
                          Text(
                            r.isOpen ? 'Accepting orders' : 'Closed',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: r.isOpen ? AppColors.success : AppColors.nonVeg,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (repo.isDemo && repo.simulateFulfilment)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: InfoBanner(
                      icon: Icons.smart_toy_outlined,
                      text: 'Auto-run is on: demo orders accept and cook themselves. Turn it off to handle them yourself.',
                      action: 'Turn off',
                      onAction: () => setState(() => repo.simulateFulfilment = false),
                    ),
                  ),
                ),
              SliverToBoxAdapter(child: _PickupLocation(restaurant: r)),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Row(
                    children: [
                      _Stat(label: "Today's orders", value: '${today.length}', icon: Icons.receipt_long_rounded, color: AppColors.info),
                      const SizedBox(width: 10),
                      _Stat(label: 'Sales today', value: money(revenue), icon: Icons.currency_rupee_rounded, color: AppColors.success),
                      const SizedBox(width: 10),
                      _Stat(label: 'Avg rating', value: avgRating.toStringAsFixed(1), icon: Icons.star_rounded, color: AppColors.star),
                    ],
                  ),
                ),
              ),
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabHeader(
                  TabBar(
                    tabs: [
                      Tab(text: 'New (${incoming.length})'),
                      Tab(text: 'Kitchen (${kitchen.length})'),
                      Tab(text: 'Dispatch (${dispatch.length})'),
                      const Tab(text: 'History'),
                    ],
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                  ),
                ),
              ),
            ],
            body: TabBarView(
              children: [
                _OrderList(orders: incoming, empty: 'No new orders. New orders appear here instantly — keep this screen open.'),
                _OrderList(orders: kitchen, empty: 'Nothing cooking right now.'),
                _OrderList(orders: dispatch, empty: 'No orders waiting for pickup.'),
                _OrderList(orders: history, empty: 'Completed and cancelled orders show up here.'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TabHeader extends SliverPersistentHeaderDelegate {
  _TabHeader(this.tabBar);
  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      Container(color: AppColors.bg, child: tabBar);

  @override
  bool shouldRebuild(_TabHeader old) => old.tabBar != tabBar;
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon, required this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: AppCard(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
              ),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
            ],
          ),
        ),
      );
}

class _OrderList extends StatelessWidget {
  const _OrderList({required this.orders, required this.empty});
  final List<FoodOrder> orders;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(empty, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, height: 1.5)),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: orders.length,
      itemBuilder: (_, i) => _OrderTicket(key: ValueKey(orders[i].id), order: orders[i]),
    );
  }
}

class _OrderTicket extends StatefulWidget {
  const _OrderTicket({super.key, required this.order});
  final FoodOrder order;

  @override
  State<_OrderTicket> createState() => _OrderTicketState();
}

class _OrderTicketState extends State<_OrderTicket> {
  bool _busy = false;

  Future<void> _collected(FoodOrder o) async {
    final ok = await askHandoverCode(context, expected: o.handoverCode, title: 'Customer collected?');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<AppRepository>().completeHandover(o.id, handover: 'code');
      if (mounted) showSnack(context, 'Collected. One more meal saved! 🌱');
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _move(OrderStatus next) async {
    if (next == OrderStatus.cancelled) {
      final ok = await confirmDialog(
        context,
        title: 'Reject this order?',
        message: 'The customer will be notified and refunded if they paid online.',
        confirm: 'Reject',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await context.read<AppRepository>().updateOrderStatus(widget.order.id, next);
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('#${o.id}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(width: 8),
              Text(timeAgo(o.createdAt), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              if (o.isPickup) ...[const SizedBox(width: 6), const _Tag('🌱 Pickup', AppColors.success)],
              if (o.isGroup) ...[const SizedBox(width: 6), const _Tag('👥 Group', AppColors.info)],
              const Spacer(),
              StatusChip(status: o.status),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.person_outline_rounded, size: 18, color: AppColors.muted),
              const SizedBox(width: 6),
              Expanded(child: Text(o.customerName, style: const TextStyle(fontWeight: FontWeight.w600))),
              Text(plural(o.itemCount, 'item'), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            ],
          ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
          for (final l in o.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  VegMark(isVeg: l.isVeg, size: 12),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: AppColors.field, borderRadius: BorderRadius.circular(6)),
                    child: Text('${l.qty}×', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(l.name)),
                ],
              ),
            ),
          if (o.note.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
              child: Row(
                children: [
                  const Icon(Icons.sticky_note_2_outlined, size: 16, color: AppColors.accent),
                  const SizedBox(width: 8),
                  Expanded(child: Text(o.note, style: const TextStyle(fontSize: 12.5))),
                ],
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(money(o.subtotal), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(width: 6),
              Text('• ${o.payment == PaymentMethod.cod ? 'Cash on delivery' : 'Paid online'}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 12),
          _actions(o),
        ],
      ),
    );
  }

  Widget _actions(FoodOrder o) {
    if (_busy) return const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()));
    switch (o.status) {
      case OrderStatus.placed:
        return Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _move(OrderStatus.cancelled),
                style: OutlinedButton.styleFrom(foregroundColor: AppColors.nonVeg),
                child: const Text('Reject'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: GradientButton(label: 'Accept order', height: 48, onPressed: () => _move(OrderStatus.accepted)),
            ),
          ],
        );
      case OrderStatus.accepted:
        return GradientButton(
          label: 'Start preparing',
          icon: Icons.soup_kitchen_rounded,
          height: 48,
          onPressed: () => _move(OrderStatus.preparing),
        );
      case OrderStatus.ready when o.isPickup:
        return GradientButton(
          label: 'Customer collected · enter code',
          icon: Icons.verified_rounded,
          height: 48,
          onPressed: () => _collected(o),
        );
      case OrderStatus.preparing:
        return GradientButton(
          label: o.isPickup ? 'Ready for the customer' : 'Mark ready for pickup',
          icon: Icons.shopping_bag_rounded,
          height: 48,
          onPressed: () => _move(OrderStatus.ready),
        );
      case OrderStatus.ready:
        return _note(
          o.riderName == null ? '⏳  Looking for a delivery partner…' : '🛵  ${o.riderName} is coming to pick this up',
          AppColors.status(OrderStatus.ready),
        );
      case OrderStatus.pickedUp:
        return _note('🛵  Out for delivery with ${o.riderName ?? 'rider'}', AppColors.primary);
      case OrderStatus.delivered:
        return _note(
          '✅  ${handoverLabel(o)}${o.rating == null ? '' : '  •  Rated ${o.rating}★'}',
          AppColors.success,
        );
      case OrderStatus.cancelled:
        return _note('Cancelled', AppColors.muted);
    }
  }

  Widget _note(String text, Color color) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
      );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
        child: Text(text, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

/// Where riders collect orders. Customers' distances and delivery times are
/// measured from here, so partners can re-pin it from the shop with GPS.
class _PickupLocation extends StatefulWidget {
  const _PickupLocation({required this.restaurant});
  final Restaurant restaurant;

  @override
  State<_PickupLocation> createState() => _PickupLocationState();
}

class _PickupLocationState extends State<_PickupLocation> {
  bool _busy = false;

  Future<void> _useGps() async {
    final r = widget.restaurant;
    final repo = context.read<AppRepository>();
    setState(() => _busy = true);
    try {
      final loc = await LocationService.detect();
      if (!mounted) return;
      final address = loc.hasAddress ? [loc.line1, loc.line2].where((p) => p.isNotEmpty).join(', ') : r.address;
      final ok = await confirmDialog(
        context,
        title: 'Set pickup location here?',
        message: '${address.isEmpty ? 'Your current location' : address}\n\n'
            'Riders will come here, and customers see delivery times from this spot.',
        confirm: 'Set location',
      );
      if (!ok || !mounted) return;
      await repo.updateRestaurantLocation(r.id, (lat: loc.latitude, lng: loc.longitude), address);
      if (mounted) showSnack(context, 'Pickup location updated');
    } on LocationException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.restaurant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: InfoBanner(
        icon: r.hasPin ? Icons.storefront_rounded : Icons.wrong_location_rounded,
        color: r.hasPin ? AppColors.info : AppColors.nonVeg,
        text: r.hasPin
            ? 'Pickup: ${r.address.isEmpty ? 'pinned on the map' : r.address}'
            : "Pickup location isn't pinned yet, so customers can't see distance or delivery times. Set it from the restaurant.",
        action: _busy ? 'Locating…' : (r.hasPin ? 'Update' : 'Use GPS'),
        onAction: _busy ? null : _useGps,
      ),
    );
  }
}
