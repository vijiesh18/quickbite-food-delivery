import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/live.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/catalog.dart';
import '../../state/session.dart';
import 'addresses_page.dart';
import 'order_tracking_page.dart';

/// "Save food" deals: restaurants' end-of-day surplus at a big discount,
/// collected by the customer in a pickup window.
class SurplusPage extends StatelessWidget {
  const SurplusPage({super.key});

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<Catalog>();
    final deals = catalog.nearbyDeals;
    return Scaffold(
      appBar: AppBar(title: const Text('Save food 🌱')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          const _ImpactCard(),
          const SizedBox(height: 16),
          const Text(
            "Restaurants post what's left at the end of the day at up to 70% off. Reserve a bag, collect it in the pickup window, and keep good food out of the bin.",
            style: TextStyle(color: AppColors.body, height: 1.45),
          ),
          const SizedBox(height: 16),
          if (deals.isEmpty)
            const EmptyState(
              emoji: '🥡',
              title: 'No surplus deals nearby right now',
              message: 'Restaurants usually post them in the evening. Check back later!',
            )
          else
            for (final d in deals) SurplusDealTile(deal: d.deal, km: d.km),
        ],
      ),
    );
  }
}

/// Meals this customer has rescued, and the CO2 that saved.
class _ImpactCard extends StatelessWidget {
  const _ImpactCard();

  @override
  Widget build(BuildContext context) {
    final user = context.watch<Session>().user;
    if (user == null) return const SizedBox.shrink();
    final repo = context.read<AppRepository>();
    return Live<List<FoodOrder>>(
      stream: () => repo.watchCustomerOrders(user.id),
      loading: const SizedBox.shrink(),
      builder: (context, orders) {
        final saved = orders.where((o) => o.dealId != null && o.status == OrderStatus.delivered).length;
        final money0 = orders
            .where((o) => o.dealId != null && o.status == OrderStatus.delivered)
            .fold<double>(0, (s, o) => s + o.subtotal);
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF2FA866), Color(0xFF1F8A55)]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Row(
            children: [
              const Text('🌍', style: TextStyle(fontSize: 38)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      saved == 0 ? 'Rescue your first meal' : '${plural(saved, 'meal')} rescued',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      saved == 0
                          ? 'Each bag you collect saves about ${kCo2PerMealKg.toStringAsFixed(1)} kg of CO₂.'
                          : '≈ ${(saved * kCo2PerMealKg).toStringAsFixed(1)} kg CO₂ avoided · spent only ${money(money0)}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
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

/// Horizontal card for the home screen.
class SurplusDealCard extends StatelessWidget {
  const SurplusDealCard({super.key, required this.deal, required this.km});
  final SurplusDeal deal;
  final double km;

  @override
  Widget build(BuildContext context) {
    final d = deal;
    return SizedBox(
      width: 230,
      child: AppCard(
        padding: EdgeInsets.zero,
        onTap: () => showReserveSheet(context, d, km),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                  child: FoodArt(emoji: d.restaurantEmoji, color: Color(d.color), height: 92, radius: 0, emojiScale: 0.5),
                ),
                Positioned(
                  left: 10,
                  top: 10,
                  child: _Pill(text: '${d.percentOff}% OFF', color: AppColors.success),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: _Pill(text: '${d.qtyLeft} left', color: d.qtyLeft <= 2 ? AppColors.nonVeg : AppColors.ink),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(d.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(d.restaurantName, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(money(d.price), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.success)),
                      const SizedBox(width: 6),
                      Text(
                        money(d.originalPrice),
                        style: const TextStyle(color: AppColors.muted, fontSize: 12, decoration: TextDecoration.lineThrough),
                      ),
                      const Spacer(),
                      Text('${km.toStringAsFixed(1)} km', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text('Pick up by ${clockTime(d.pickupUntil)}', style: const TextStyle(color: AppColors.body, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full-width row for the deals page.
class SurplusDealTile extends StatelessWidget {
  const SurplusDealTile({super.key, required this.deal, required this.km});
  final SurplusDeal deal;
  final double km;

  @override
  Widget build(BuildContext context) {
    final d = deal;
    return AppCard(
      margin: const EdgeInsets.only(bottom: 12),
      onTap: () => showReserveSheet(context, d, km),
      child: Row(
        children: [
          FoodArt(emoji: d.restaurantEmoji, color: Color(d.color), width: 64, height: 64, radius: 16),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${d.restaurantName} · ${km.toStringAsFixed(1)} km', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                const SizedBox(height: 4),
                Text(
                  'Pick up ${clockTime(d.pickupFrom)}–${clockTime(d.pickupUntil)} · ${d.qtyLeft} left',
                  style: const TextStyle(color: AppColors.body, fontSize: 12.5),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(money(d.price), style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.success, fontSize: 16)),
              Text(money(d.originalPrice),
                  style: const TextStyle(color: AppColors.muted, fontSize: 12, decoration: TextDecoration.lineThrough)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 11)),
      );
}

Future<void> showReserveSheet(BuildContext context, SurplusDeal deal, double km) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ReserveSheet(deal: deal, km: km),
    );

class _ReserveSheet extends StatefulWidget {
  const _ReserveSheet({required this.deal, required this.km});
  final SurplusDeal deal;
  final double km;

  @override
  State<_ReserveSheet> createState() => _ReserveSheetState();
}

class _ReserveSheetState extends State<_ReserveSheet> {
  bool _busy = false;
  PaymentMethod _payment = PaymentMethod.cod;

  Future<void> _reserve() async {
    final d = widget.deal;
    final session = context.read<Session>();
    final repo = context.read<AppRepository>();
    final nav = Navigator.of(context);
    final user = session.user!;
    final address = session.selectedAddress;
    if (address == null) {
      nav.pop();
      nav.push(slideRoute(const AddressesPage(selectMode: true)));
      return;
    }
    setState(() => _busy = true);
    final taxes = (d.price * AppConfig.taxRate * 100).round() / 100;
    final order = FoodOrder(
      id: newOrderId(),
      customerId: user.id,
      customerName: user.name,
      customerPhone: user.phone,
      restaurantId: d.restaurantId,
      restaurantName: d.restaurantName,
      restaurantEmoji: d.restaurantEmoji,
      restaurantColor: d.color,
      restaurantAddress: d.address,
      restaurantLat: d.latitude,
      restaurantLng: d.longitude,
      lines: [
        OrderLine(
          foodId: 'deal_${d.id}',
          name: d.title,
          emoji: '🥡',
          color: d.color,
          price: d.price,
          qty: 1,
          isVeg: d.isVeg,
        ),
      ],
      subtotal: d.price,
      deliveryFee: 0,
      platformFee: 0,
      taxes: taxes,
      discount: 0,
      total: d.price + taxes,
      address: address,
      payment: _payment,
      status: OrderStatus.placed,
      createdAtMs: nowMs(),
      statusTimes: {OrderStatus.placed.name: nowMs()},
      note: 'Surplus deal pickup',
      prepMinutes: 5,
      travelMinutes: 0,
      fulfilment: Fulfilment.pickup,
      handoverCode: newHandoverCode(),
      memberIds: [user.id],
      dealId: d.id,
      pickupUntilMs: d.pickupUntilMs,
    );
    try {
      final id = await repo.reserveDeal(d.id, order);
      nav.pop();
      nav.push(slideRoute(OrderTrackingPage(orderId: id)));
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.deal;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                FoodArt(emoji: d.restaurantEmoji, color: Color(d.color), width: 56, height: 56, radius: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                      Text(d.restaurantName, style: const TextStyle(color: AppColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
            if (d.description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(d.description, style: const TextStyle(color: AppColors.body, height: 1.4)),
            ],
            const SizedBox(height: 12),
            InfoBanner(
              icon: Icons.storefront_rounded,
              color: AppColors.success,
              text: 'Collect ${clockTime(d.pickupFrom)}–${clockTime(d.pickupUntil)} at ${d.address.isEmpty ? d.restaurantName : d.address} '
                  '(${widget.km.toStringAsFixed(1)} km). Contents vary: it\'s whatever is left today.',
            ),
            const SizedBox(height: 12),
            SegmentedButton<PaymentMethod>(
              segments: const [
                ButtonSegment(value: PaymentMethod.cod, label: Text('Pay at pickup'), icon: Icon(Icons.payments_rounded)),
                ButtonSegment(value: PaymentMethod.upi, label: Text('UPI now'), icon: Icon(Icons.qr_code_2_rounded)),
              ],
              selected: {_payment},
              onSelectionChanged: (s) => setState(() => _payment = s.first),
            ),
            const SizedBox(height: 16),
            GradientButton(
              label: 'Reserve for ${money(d.price)}',
              trailing: '${d.percentOff}% off',
              icon: Icons.eco_rounded,
              loading: _busy,
              onPressed: d.isLive ? _reserve : null,
            ),
          ],
        ),
      ),
    );
  }
}
