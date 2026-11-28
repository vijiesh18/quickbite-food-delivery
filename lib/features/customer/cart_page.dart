import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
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
      final id = await repo.placeOrder(cart.buildOrder(user, address));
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
    final blocked = !r.isOpen || unavailable.isNotEmpty;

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
                      Text('Delivery in ${r.etaLabel}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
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
            title: 'Bill details',
            child: BillDetails(
              subtotal: cart.subtotal,
              deliveryFee: cart.deliveryFee,
              waivedDeliveryFee: cart.freeDelivery ? cart.baseDeliveryFee : null,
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
