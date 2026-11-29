import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/geo.dart';
import '../../core/location.dart';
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
import '../shared/profile_page.dart';
import 'addresses_page.dart';
import 'order_placed_page.dart';
import 'restaurant_page.dart';

/// Cart + checkout on one screen. [standalone] when pushed as its own route.
class CartPage extends StatefulWidget {
  const CartPage({super.key, this.standalone = false});
  final bool standalone;

  @override
  State<CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<CartPage> {
  final _promo = TextEditingController();
  late final _note = TextEditingController(text: context.read<CartController>().note);
  String? _promoError;
  bool _placing = false;

  @override
  void dispose() {
    _promo.dispose();
    _note.dispose();
    super.dispose();
  }

  void _applyPromo(String code) {
    final cart = context.read<CartController>();
    final error = cart.applyPromo(code);
    setState(() => _promoError = error);
    if (error == null) {
      _promo.clear();
      FocusScope.of(context).unfocus();
      showSnack(context, '🎉 ${cart.promo!.code} applied! You saved ${money(cart.savings)}');
    }
  }

  void _showOffers() {
    final cart = context.read<CartController>();
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          const Text('Offers for you', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 14),
          for (final p in kPromos)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: PromoTicket(
                promo: p,
                trailing: p.isEligible(cart.subtotal)
                    ? TextButton(
                        onPressed: () {
                          Navigator.pop(ctx);
                          _applyPromo(p.code);
                        },
                        child: const Text('APPLY'),
                      )
                    : Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Text(
                          'Add ${money(p.minOrder - cart.subtotal)}\nmore',
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.muted, fontSize: 11),
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _placeOrder() async {
    final session = context.read<Session>();
    final cart = context.read<CartController>();
    final repo = context.read<AppRepository>();
    final nav = Navigator.of(context);
    final user = session.user!;
    final address = session.selectedAddress;
    if (address == null) {
      nav.push(slideRoute(const AddressesPage(selectMode: true)));
      return;
    }
    if (cart.payment != PaymentMethod.cod) {
      final paid = await showModalBottomSheet<bool>(
        context: context,
        isDismissible: false,
        enableDrag: false,
        builder: (_) => _PaymentSheet(method: cart.payment, amount: cart.total),
      );
      if (paid != true || !mounted) return;
    }
    setState(() => _placing = true);
    try {
      cart.note = _note.text;
      final r = context.read<Catalog>().restaurant(cart.restaurant!.id) ?? cart.restaurant!;
      // Road distance for an accurate delivery time (estimate if offline).
      double? km;
      final from = r.pin, to = address.pin;
      if (from != null && to != null) {
        final road = await LocationService.route(from, to).timeout(const Duration(seconds: 6), onTimeout: () => null);
        if (road != null) km = road.meters / 1000;
      }
      final id = await repo.placeOrder(cart.buildOrder(user, address, from: r, tripKm: km));
      cart.clear();
      _note.clear();
      if (widget.standalone) {
        nav.pushReplacement(slideRoute(OrderPlacedPage(orderId: id)));
      } else {
        nav.push(slideRoute(OrderPlacedPage(orderId: id)));
      }
    } on AppException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartController>();
    final catalog = context.watch<Catalog>();
    final session = context.watch<Session>();
    final t = Theme.of(context).textTheme;

    if (cart.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Your cart'), automaticallyImplyLeading: widget.standalone),
        body: EmptyState(
          emoji: '🛍️',
          title: 'Your bag is empty',
          message: 'Good food is always cooking. Add something tasty from a restaurant near you.',
          actionLabel: 'Browse restaurants',
          onAction: () {
            context.read<CustomerNav>().go(CustomerNav.home);
            if (widget.standalone) Navigator.of(context).popUntil((r) => r.isFirst);
          },
        ),
      );
    }

    final r = catalog.restaurant(cart.restaurant!.id) ?? cart.restaurant!;
    final unavailable = cart.lines.where((l) => !catalog.isOrderable(catalog.food(l.item.id) ?? l.item)).toList();
    final address = session.selectedAddress;
    final blocked = !r.isOpen || r.tooFar || unavailable.isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout'), automaticallyImplyLeading: widget.standalone),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          AppCard(
            onTap: () => Navigator.of(context).push(slideRoute(RestaurantPage(restaurantId: r.id))),
            child: Row(
              children: [
                FoodArt(emoji: r.emoji, color: r.colorValue, width: 52, height: 52, radius: 16),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      _DeliveryLine(restaurant: r, drop: address),
                    ],
                  ),
                ),
                const Text('+ Add more', style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          if (blocked) ...[
            const SizedBox(height: 12),
            InfoBanner(
              icon: Icons.error_outline_rounded,
              color: AppColors.nonVeg,
              text: !r.isOpen
                  ? '${r.name} just closed. You can place this order once it reopens.'
                  : r.tooFar
                      ? "${r.name} doesn't deliver to ${address?.label ?? 'this address'} (${r.distanceLabel} away, the limit is ${DeliveryModel.maxDeliveryKm.round()} km). Choose a closer address below."
                      : '${unavailable.map((l) => l.item.name).join(', ')} ${unavailable.length == 1 ? 'is' : 'are'} out of stock. Remove to continue.',
            ),
          ],
          const SizedBox(height: 14),
          SectionCard(
            title: 'Your food cart',
            trailing: Text(plural(cart.count, 'item'), style: const TextStyle(color: AppColors.muted)),
            child: Column(
              children: [
                for (final line in cart.lines) _CartLineTile(line: line, available: !unavailable.contains(line)),
                _MealFacts(cart: cart, user: session.user),
                const SizedBox(height: 4),
                TextField(
                  controller: _note,
                  onChanged: (v) => cart.note = v,
                  maxLines: 2,
                  minLines: 1,
                  decoration: const InputDecoration(
                    hintText: 'Cooking instructions (e.g. less spicy, no onion)',
                    prefixIcon: Icon(Icons.sticky_note_2_outlined),
                  ),
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'Offers & savings',
            trailing: TextButton(onPressed: _showOffers, child: const Text('View all')),
            child: cart.promo != null
                ? Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.success.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.verified_rounded, color: AppColors.success),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text("'${cart.promo!.code}' applied", style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text('You save ${money(cart.savings)} on this order',
                                  style: const TextStyle(color: AppColors.success, fontSize: 12.5)),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: cart.removePromo,
                          style: TextButton.styleFrom(foregroundColor: AppColors.nonVeg),
                          child: const Text('Remove'),
                        ),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _promo,
                        textCapitalization: TextCapitalization.characters,
                        onSubmitted: _applyPromo,
                        decoration: InputDecoration(
                          hintText: 'Enter promo code',
                          prefixIcon: const Icon(Icons.local_offer_outlined),
                          errorText: _promoError,
                          suffixIcon: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: TextButton(onPressed: () => _applyPromo(_promo.text), child: const Text('APPLY')),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          SectionCard(
            title: 'Delivery',
            child: Column(
              children: [
                _SpeedOption(
                  selected: !cart.eco,
                  emoji: '⚡',
                  title: 'Standard',
                  subtitle: 'Straight to you',
                  price: cart.freeDelivery ? 'FREE' : money(cart.baseDeliveryFee),
                  onTap: () => cart.setEco(false),
                ),
                const SizedBox(height: 8),
                _SpeedOption(
                  selected: cart.eco,
                  emoji: '🌿',
                  title: 'Eco delivery',
                  subtitle: 'Your rider may bring a neighbour\'s order on the same trip. Up to ${AppConfig.ecoExtraMinutes} min more, fewer trips on the road.',
                  price: cart.freeDelivery
                      ? 'FREE'
                      : cart.baseDeliveryFee <= AppConfig.ecoSaving
                          ? 'FREE'
                          : money(cart.baseDeliveryFee - AppConfig.ecoSaving),
                  badge: cart.freeDelivery || cart.baseDeliveryFee <= 0 ? null : 'Save ${money(cart.baseDeliveryFee < AppConfig.ecoSaving ? cart.baseDeliveryFee : AppConfig.ecoSaving)}',
                  onTap: () => cart.setEco(true),
                ),
              ],
            ),
          ),
          SectionCard(
            title: 'Bill details',
            child: BillDetails(
              subtotal: cart.subtotal,
              deliveryFee: cart.deliveryFee,
              waivedDeliveryFee: cart.freeDelivery || cart.ecoSaving > 0 ? cart.baseDeliveryFee : null,
              platformFee: cart.platformFee,
              taxes: cart.taxes,
              discount: cart.discount,
              total: cart.total,
              promoCode: cart.promo?.code,
            ),
          ),
          SectionCard(
            title: 'Deliver to',
            trailing: TextButton(
              onPressed: () => Navigator.of(context).push(slideRoute(const AddressesPage(selectMode: true))),
              child: Text(address == null ? 'Add' : 'Change'),
            ),
            child: address == null
                ? const Text('Add a delivery address to place your order.', style: TextStyle(color: AppColors.muted))
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(address.icon, color: AppColors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(address.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(address.full, style: const TextStyle(color: AppColors.body, fontSize: 13, height: 1.4)),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
          SectionCard(
            title: 'Payment method',
            child: Column(
              children: [
                for (final m in PaymentMethod.values)
                  _PaymentOption(method: m, selected: cart.payment == m, onTap: () => cart.setPayment(m)),
                const SizedBox(height: 4),
                const Text(
                  'UPI and card payments are simulated in this build — no money is charged. Connect a payment gateway (e.g. Razorpay or Stripe) for live payments.',
                  style: TextStyle(color: AppColors.muted, fontSize: 11.5, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 20, offset: Offset(0, -6))],
          ),
          child: GradientButton(
            trailing: money(cart.total),
            label: address == null ? 'Add address' : 'Place order',
            icon: Icons.arrow_forward_rounded,
            loading: _placing,
            onPressed: blocked ? null : _placeOrder,
          ),
        ),
      ),
    );
  }
}

class _CartLineTile extends StatelessWidget {
  const _CartLineTile({required this.line, required this.available});
  final CartLine line;
  final bool available;

  @override
  Widget build(BuildContext context) {
    final cart = context.read<CartController>();
    final item = line.item;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Opacity(
        opacity: available ? 1 : 0.5,
        child: Row(
          children: [
            FoodArt(emoji: item.emoji, color: item.colorValue, width: 64, height: 64, circle: true, emojiScale: 0.52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      VegMark(isVeg: item.isVeg, size: 12),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(money(item.price), style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  const SizedBox(height: 2),
                  Text(money(line.total), style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                QtyStepper(
                  qty: line.qty,
                  onAdd: () => cart.increment(item.id),
                  onRemove: () => cart.decrement(item.id),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => cart.setQty(item.id, 0),
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.muted, size: 20),
                  tooltip: 'Remove',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaymentOption extends StatelessWidget {
  const _PaymentOption({required this.method, required this.selected, required this.onTap});
  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected ? AppColors.primary.withValues(alpha: 0.06) : Colors.white,
            border: Border.all(color: selected ? AppColors.primary : AppColors.line, width: 1.4),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: selected ? AppColors.primary : AppColors.field,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(method.icon, color: selected ? Colors.white : AppColors.body, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(method.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(method.subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: selected ? AppColors.primary : AppColors.line,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Simulated payment step for UPI / card. Replace with a gateway SDK call.
class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({required this.method, required this.amount});
  final PaymentMethod method;
  final double amount;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  bool _done = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1600), () {
      if (!mounted) return;
      setState(() => _done = true);
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) Navigator.pop(context, true);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: _done
                  ? const Icon(Icons.check_circle_rounded, key: ValueKey('ok'), color: AppColors.success, size: 72)
                  : const SizedBox(
                      key: ValueKey('wait'),
                      width: 64,
                      height: 64,
                      child: CircularProgressIndicator(strokeWidth: 4),
                    ),
            ),
            const SizedBox(height: 18),
            Text(
              _done ? 'Payment successful' : 'Paying ${money(widget.amount)} via ${widget.method.label}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            const Text('Test payment — no money is charged.', style: TextStyle(color: AppColors.muted)),
            if (!_done)
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                style: TextButton.styleFrom(foregroundColor: AppColors.muted),
                child: const Text('Cancel'),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Delivery in 25-30 min · 4.3 km", using the real road distance once it is
/// known (the same figure the order and its tracking map will use).
class _DeliveryLine extends StatefulWidget {
  const _DeliveryLine({required this.restaurant, required this.drop});
  final Restaurant restaurant;
  final Address? drop;

  @override
  State<_DeliveryLine> createState() => _DeliveryLineState();
}

class _DeliveryLineState extends State<_DeliveryLine> {
  double? _roadKm;
  String? _for;

  String? get _key {
    final a = widget.restaurant.pin, b = widget.drop?.pin;
    return a == null || b == null ? null : '${a.lat},${a.lng}>${b.lat},${b.lng}';
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_DeliveryLine old) {
    super.didUpdateWidget(old);
    if (_key != _for) _load();
  }

  Future<void> _load() async {
    final key = _key;
    _for = key;
    _roadKm = null;
    final a = widget.restaurant.pin, b = widget.drop?.pin;
    if (key == null || a == null || b == null || widget.restaurant.tooFar) return;
    final road = await LocationService.route(a, b);
    if (!mounted || _for != key || road == null) return;
    setState(() => _roadKm = road.meters / 1000);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.restaurant;
    final km = _roadKm;
    final String text;
    if (r.tooFar) {
      text = '${r.distanceLabel} away · out of delivery range';
    } else if (km != null) {
      final minutes = r.prep + DeliveryModel.travelMinutes(km);
      text = 'Delivery in $minutes-${minutes + 5} min · ${km.toStringAsFixed(1)} km';
    } else {
      text = 'Delivery in ${r.etaLabel} · ${r.distanceLabel}';
    }
    return Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 12.5));
  }
}


/// Calories and protein of the cart, against the customer's meal goal, plus
/// a warning for dishes that seem to contain something they avoid.
class _MealFacts extends StatelessWidget {
  const _MealFacts({required this.cart, required this.user});
  final CartController cart;
  final AppUser? user;

  @override
  Widget build(BuildContext context) {
    final cal = cart.calories;
    final goal = user?.mealCalorieGoal ?? 0;
    final people = cart.lines.isEmpty ? 1 : cart.lines.map((l) => l.qty).reduce((a, b) => a > b ? a : b);
    final perPerson = (cal / people).round();
    final flagged = <String>[];
    for (final l in cart.lines) {
      final hits = allergensIn(l.item, user?.allergies ?? const []);
      if (hits.isNotEmpty) flagged.add('${l.item.name} (${hits.map((a) => a.label.toLowerCase()).join(', ')})');
    }
    if (cal == 0 && flagged.isEmpty) return const SizedBox.shrink();
    final over = goal > 0 && perPerson > goal;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (cal > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: (over ? AppColors.accent : AppColors.success).withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                [
                  '🔥 $cal kcal · ${cart.protein} g protein',
                  if (people > 1) ' (about $perPerson kcal each for $people)',
                  if (goal > 0) over ? ' · ${perPerson - goal} kcal over your $goal kcal meal goal' : ' · fits your $goal kcal meal goal',
                ].join(),
                style: TextStyle(color: over ? AppColors.accent : AppColors.success, fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
            ),
          if (flagged.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(color: AppColors.nonVeg.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
              child: Text(
                '⚠️ May contain what you avoid: ${flagged.join('; ')}. Check with the restaurant in the cooking note.',
                style: const TextStyle(color: AppColors.nonVeg, fontSize: 12.5, height: 1.35),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SpeedOption extends StatelessWidget {
  const _SpeedOption({
    required this.selected,
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.price,
    required this.onTap,
    this.badge,
  });
  final bool selected;
  final String emoji;
  final String title;
  final String subtitle;
  final String price;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: selected ? AppColors.primary : AppColors.line, width: selected ? 1.6 : 1),
          color: selected ? AppColors.primary.withValues(alpha: 0.04) : null,
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (badge != null) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.success.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                          child: Text(badge!, style: const TextStyle(color: AppColors.success, fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ],
                  ),
                  Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12, height: 1.3)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(price, style: const TextStyle(fontWeight: FontWeight.w700)),
            Icon(selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: selected ? AppColors.primary : AppColors.line),
          ],
        ),
      ),
    );
  }
}
