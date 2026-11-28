import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/cart.dart';
import '../../state/catalog.dart';
import '../../state/session.dart';
import 'cart_page.dart';
import 'food_details_page.dart';

/// Adds [item] to the cart, asking first if that would replace a cart from
/// another restaurant. Returns true when the item was added.
Future<bool> addToCart(BuildContext context, FoodItem item, {int qty = 1}) async {
  final catalog = context.read<Catalog>();
  final cart = context.read<CartController>();
  final r = catalog.restaurant(item.restaurantId);
  if (r == null) return false;
  if (!r.isOpen) {
    showSnack(context, '${r.name} is closed right now', error: true);
    return false;
  }
  if (r.tooFar) {
    showSnack(context, "${r.name} doesn't deliver to your selected address (${r.distanceLabel} away)", error: true);
    return false;
  }
  if (!item.isAvailable) {
    showSnack(context, '${item.name} is currently unavailable', error: true);
    return false;
  }
  if (!cart.fits(item)) {
    final ok = await confirmDialog(
      context,
      title: 'Start a new cart?',
      message: 'Your cart has dishes from ${cart.restaurant!.name}. Adding this will clear them and start a new cart from ${r.name}.',
      confirm: 'Start new cart',
    );
    if (!ok) return false;
  }
  cart.add(item, r, qty: qty);
  return true;
}

void openFood(BuildContext context, FoodItem item) =>
    Navigator.of(context).push(slideRoute(FoodDetailsPage(foodId: item.id)));

class FavoriteButton extends StatelessWidget {
  const FavoriteButton({super.key, required this.foodId, this.size = 34});
  final String foodId;
  final double size;

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final fav = session.isFavorite(foodId);
    return GestureDetector(
      onTap: () => session.toggleFavorite(foodId),
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: kSoftShadow),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
          child: Icon(
            fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            key: ValueKey(fav),
            size: size * 0.53,
            color: fav ? AppColors.primary : AppColors.muted,
          ),
        ),
      ),
    );
  }
}

/// Card used in the horizontal "Popular right now" row.
class PopularFoodCard extends StatelessWidget {
  const PopularFoodCard({super.key, required this.item});
  final FoodItem item;

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<Catalog>();
    final cart = context.watch<CartController>();
    final r = catalog.restaurant(item.restaurantId);
    final qty = cart.qtyOf(item.id);
    return SizedBox(
      width: 172,
      child: AppCard(
        padding: const EdgeInsets.all(12),
        onTap: () => openFood(context, item),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Hero(
                  tag: 'food-${item.id}',
                  child: Material(
                    type: MaterialType.transparency,
                    child: FoodArt(emoji: item.emoji, color: item.colorValue, width: 148, height: 118, radius: 18, emojiScale: 0.55),
                  ),
                ),
                Positioned(top: 6, right: 6, child: FavoriteButton(foodId: item.id, size: 30)),
                Positioned(left: 8, top: 8, child: _VegBadge(isVeg: item.isVeg)),
              ],
            ),
            const SizedBox(height: 10),
            Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(r?.name ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.star_rounded, color: AppColors.star, size: 16),
                const SizedBox(width: 2),
                Text(item.rating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                Text(' (${item.ratingCount})', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text(money(item.price), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5))),
                if (qty == 0)
                  _RoundAdd(onTap: () => addToCart(context, item))
                else
                  QtyStepper(
                    qty: qty,
                    width: 80,
                    height: 32,
                    onAdd: () => cart.increment(item.id),
                    onRemove: () => cart.decrement(item.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _VegBadge extends StatelessWidget {
  const _VegBadge({required this.isVeg});
  final bool isVeg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(5)),
        child: VegMark(isVeg: isVeg, size: 13),
      );
}

class _RoundAdd extends StatelessWidget {
  const _RoundAdd({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.primary,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: const SizedBox(width: 32, height: 32, child: Icon(Icons.add_rounded, color: Colors.white, size: 20)),
        ),
      );
}

/// Menu-style row: details on the left, picture + ADD stepper on the right.
class FoodTile extends StatelessWidget {
  const FoodTile({super.key, required this.item, this.showRestaurant = false});
  final FoodItem item;
  final bool showRestaurant;

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<Catalog>();
    final cart = context.watch<CartController>();
    final r = catalog.restaurant(item.restaurantId);
    final orderable = catalog.isOrderable(item);
    final qty = cart.qtyOf(item.id);
    return InkWell(
      onTap: () => openFood(context, item),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Opacity(
          opacity: orderable ? 1 : 0.55,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        VegMark(isVeg: item.isVeg, size: 14),
                        if (item.isPopular) ...[
                          const SizedBox(width: 8),
                          const _Tag(label: 'Bestseller', color: AppColors.accent),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(item.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                    if (showRestaurant && r != null)
                      Text('from ${r.name}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    const SizedBox(height: 4),
                    Text(money(item.price), style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        StarRow(value: item.rating, size: 14),
                        const SizedBox(width: 4),
                        Text('${item.ratingCount}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                      ],
                    ),
                    if (item.description.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.4),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 14),
              SizedBox(
                width: 112,
                height: 128,
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    FoodArt(emoji: item.emoji, color: item.colorValue, width: 112, height: 108, radius: 18),
                    Positioned(
                      bottom: 0,
                      child: Container(
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), boxShadow: kSoftShadow),
                        child: QtyStepper(
                          qty: qty,
                          enabled: orderable,
                          onAdd: () => qty == 0 ? addToCart(context, item) : cart.increment(item.id),
                          onRemove: () => cart.decrement(item.id),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
        child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
      );
}

/// Large restaurant card used on Home and in search.
class RestaurantCard extends StatelessWidget {
  const RestaurantCard({super.key, required this.restaurant, required this.onTap});
  final Restaurant restaurant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = restaurant;
    return AppCard(
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 18),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                child: FoodArt(emoji: r.emoji, color: r.colorValue, height: 150, radius: 0, emojiScale: 0.55),
              ),
              if (r.offer != null)
                Positioned(
                  left: 0,
                  bottom: 14,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 6, 14, 6),
                    decoration: const BoxDecoration(
                      color: AppColors.info,
                      borderRadius: BorderRadius.horizontal(right: Radius.circular(10)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.local_offer_rounded, color: Colors.white, size: 14),
                        const SizedBox(width: 6),
                        Text(r.offer!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ),
              if (!r.tooFar)
                Positioned(
                  right: 12,
                  top: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: Row(
                      children: [
                        const Icon(Icons.schedule_rounded, size: 14, color: AppColors.ink),
                        const SizedBox(width: 4),
                        Text(r.etaLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              if (!r.canOrder)
                Positioned.fill(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                    ),
                    alignment: Alignment.center,
                    child: Text(!r.isOpen ? 'Currently closed' : "Too far to deliver to you",
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                    ),
                    RatingPill(rating: r.rating),
                  ],
                ),
                const SizedBox(height: 4),
                Text(r.cuisineLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.near_me_rounded, size: 14, color: AppColors.muted),
                    const SizedBox(width: 4),
                    Text(r.distanceLabel, style: const TextStyle(color: AppColors.body, fontSize: 12.5)),
                    const SizedBox(width: 12),
                    const Icon(Icons.delivery_dining_rounded, size: 16, color: AppColors.muted),
                    const SizedBox(width: 4),
                    Text('${money(r.deliveryFee)} delivery', style: const TextStyle(color: AppColors.body, fontSize: 12.5)),
                    if (r.isPureVeg) ...[
                      const SizedBox(width: 12),
                      const Icon(Icons.eco_rounded, size: 14, color: AppColors.veg),
                      const SizedBox(width: 3),
                      const Text('Pure veg', style: TextStyle(color: AppColors.veg, fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Floating "N items | ₹X — View cart" bar shown on menu screens.
class CartBar extends StatelessWidget {
  const CartBar({super.key});

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartController>();
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (c, a) => SizeTransition(sizeFactor: a, child: c),
      child: cart.isEmpty
          ? const SizedBox.shrink()
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: GradientButton(
                  trailing: '${plural(cart.count, 'item')}  |  ${money(cart.subtotal)}',
                  label: 'View cart',
                  icon: Icons.arrow_forward_rounded,
                  onPressed: () => Navigator.of(context).push(slideRoute(const CartPage(standalone: true))),
                ),
              ),
            ),
    );
  }
}
