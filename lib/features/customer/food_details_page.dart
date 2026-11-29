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
import 'food_widgets.dart';
import 'restaurant_page.dart';

class FoodDetailsPage extends StatefulWidget {
  const FoodDetailsPage({super.key, required this.foodId});
  final String foodId;

  @override
  State<FoodDetailsPage> createState() => _FoodDetailsPageState();
}

class _FoodDetailsPageState extends State<FoodDetailsPage> {
  int _qty = 1;
  int _tab = 0;
  bool _adding = false;

  Future<void> _add(FoodItem item) async {
    setState(() => _adding = true);
    final added = await addToCart(context, item, qty: _qty);
    if (!mounted) return;
    setState(() => _adding = false);
    if (added) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('Added ${plural(_qty, 'item')} to your bag'),
          // Snack bars with an action stay up until dismissed unless told not to.
          persist: false,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'VIEW BAG',
            textColor: AppColors.accent,
            onPressed: () => Navigator.of(context).push(slideRoute(const CartPage(standalone: true))),
          ),
        ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<Catalog>();
    final cartCount = context.select<CartController, int>((c) => c.count);
    final item = catalog.food(widget.foodId);
    if (item == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(emoji: '🍽️', title: 'Dish not found', message: 'It may have been removed from the menu.'),
      );
    }
    final r = catalog.restaurant(item.restaurantId);
    final orderable = catalog.isOrderable(item);
    final t = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: Colors.white,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 330,
            pinned: true,
            backgroundColor: Colors.white,
            leading: _CircleIcon(icon: Icons.arrow_back_rounded, onTap: () => Navigator.pop(context)),
            actions: [
              Padding(padding: const EdgeInsets.only(right: 4), child: FavoriteButton(foodId: item.id, size: 40)),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Badge(
                  isLabelVisible: cartCount > 0,
                  label: Text('$cartCount'),
                  offset: const Offset(-4, 4),
                  child: _CircleIcon(
                    icon: Icons.shopping_bag_outlined,
                    onTap: () => Navigator.of(context).push(slideRoute(const CartPage(standalone: true))),
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: Padding(
                padding: const EdgeInsets.fromLTRB(16, 90, 16, 8),
                child: Hero(
                  tag: 'food-${item.id}',
                  // Material keeps the emoji's text style during the flight (no yellow underline).
                  child: Material(
                    type: MaterialType.transparency,
                    child: FoodArt(emoji: item.emoji, color: item.colorValue, radius: 28, emojiScale: 0.55, imageUrl: item.imageUrl),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                VegMark(isVeg: item.isVeg),
                                const SizedBox(width: 8),
                                Text(item.isVeg ? 'Vegetarian' : 'Non-vegetarian',
                                    style: TextStyle(color: item.isVeg ? AppColors.veg : AppColors.nonVeg, fontSize: 12, fontWeight: FontWeight.w600)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(item.name, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(money(item.price), style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: AppColors.primary)),
                    ],
                  ),
                  if (r != null)
                    GestureDetector(
                      onTap: () => Navigator.of(context).push(slideRoute(RestaurantPage(restaurantId: r.id))),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text.rich(TextSpan(children: [
                          const TextSpan(text: 'by ', style: TextStyle(color: AppColors.muted)),
                          TextSpan(text: r.name, style: const TextStyle(fontWeight: FontWeight.w600, decoration: TextDecoration.underline)),
                        ])),
                      ),
                    ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      StarRow(value: item.rating, size: 18),
                      const SizedBox(width: 6),
                      Text('${item.rating.toStringAsFixed(1)} (${item.ratingCount} ratings)', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      IconStat(icon: Icons.schedule_rounded, label: r?.etaLabel ?? '--', color: AppColors.info),
                      IconStat(icon: Icons.near_me_rounded, label: r?.distanceLabel ?? '- km', color: AppColors.success),
                      IconStat(icon: Icons.local_fire_department_rounded, label: item.calories > 0 ? '${item.calories} kcal' : '—', color: AppColors.accent),
                      IconStat(icon: Icons.delivery_dining_rounded, label: r == null ? '—' : money(r.deliveryFee), color: AppColors.primary),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: AppColors.field, borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        _Segment(label: 'Details', selected: _tab == 0, onTap: () => setState(() => _tab = 0)),
                        _Segment(label: 'Reviews', selected: _tab == 1, onTap: () => setState(() => _tab = 1)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 220),
                    child: _tab == 0 ? _Details(key: const ValueKey('d'), item: item) : _Reviews(key: const ValueKey('r'), item: item),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(
            color: Colors.white,
            boxShadow: [BoxShadow(color: Color(0x14000000), blurRadius: 20, offset: Offset(0, -6))],
          ),
          child: orderable
              ? Row(
                  children: [
                    Container(
                      height: 56,
                      decoration: BoxDecoration(color: AppColors.field, borderRadius: BorderRadius.circular(18)),
                      child: Row(
                        children: [
                          IconButton(
                            onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                            icon: const Icon(Icons.remove_rounded),
                          ),
                          SizedBox(
                            width: 24,
                            child: Text('$_qty', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          ),
                          IconButton(
                            onPressed: _qty < 20 ? () => setState(() => _qty++) : null,
                            icon: const Icon(Icons.add_rounded, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: GradientButton(
                        label: 'Add to bag • ${money(item.price * _qty)}',
                        loading: _adding,
                        onPressed: () => _add(item),
                      ),
                    ),
                  ],
                )
              : const InfoBanner(
                  icon: Icons.block_rounded,
                  color: AppColors.nonVeg,
                  text: 'This dish is not available to order right now.',
                ),
        ),
      ),
    );
  }
}

class _CircleIcon extends StatelessWidget {
  const _CircleIcon({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(6),
        child: Material(
          color: Colors.white,
          shape: const CircleBorder(),
          elevation: 0,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: kSoftShadow, color: Colors.white),
              child: Icon(icon, size: 20, color: AppColors.ink),
            ),
          ),
        ),
      );
}

class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(
              color: selected ? Colors.white : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              boxShadow: selected ? kSoftShadow : null,
            ),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(fontWeight: FontWeight.w600, color: selected ? AppColors.primary : AppColors.muted),
            ),
          ),
        ),
      );
}

class _Details extends StatelessWidget {
  const _Details({super.key, required this.item});
  final FoodItem item;

  @override
  Widget build(BuildContext context) {
    final cat = categoryById(item.category);
    final user = context.watch<Session>().user;
    final goal = user?.mealCalorieGoal ?? 0;
    final avoid = allergensIn(item, user?.allergies ?? const []);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          item.description.isEmpty ? 'Freshly prepared to order.' : item.description,
          style: const TextStyle(color: AppColors.body, height: 1.65, fontSize: 14.5),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pill('${cat.emoji} ${cat.name}'),
            if (item.isPopular) _pill('🔥 Bestseller'),
            _pill(item.isVeg ? '🌱 Vegetarian' : '🍗 Contains meat'),
            if (item.calories > 0) _pill('⚡ ${item.calories} kcal'),
            if (item.protein > 0) _pill('💪 ${item.protein} g protein'),
            if (goal > 0 && item.calories > 0)
              _pill(item.calories <= goal ? '✅ Fits your $goal kcal meal goal' : '⚠️ ${item.calories - goal} kcal over your meal goal'),
          ],
        ),
        const SizedBox(height: 16),
        if (avoid.isNotEmpty) ...[
          InfoBanner(
            icon: Icons.warning_amber_rounded,
            color: AppColors.nonVeg,
            text: 'May contain ${avoid.map((a) => a.label.toLowerCase()).join(' and ')}, which you avoid (going by the description). Check with the restaurant.',
          ),
          const SizedBox(height: 10),
        ],
        const Text(
          'Allergen info: please mention any allergies in the cooking instructions at checkout.',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    );
  }

  Widget _pill(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500)),
      );
}

class _Reviews extends StatelessWidget {
  const _Reviews({super.key, required this.item});
  final FoodItem item;

  @override
  Widget build(BuildContext context) {
    final reviews = sampleReviewsFor(item);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(item.rating.toStringAsFixed(1), style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800)),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StarRow(value: item.rating, size: 20),
                Text('Based on ${item.ratingCount} ratings', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final r in reviews)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(16)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                      child: Text(r.author[0], style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(r.author, style: const TextStyle(fontWeight: FontWeight.w600))),
                    StarRow(value: r.rating.toDouble(), size: 14),
                  ],
                ),
                const SizedBox(height: 8),
                Text(r.text, style: const TextStyle(color: AppColors.body, height: 1.5)),
                const SizedBox(height: 4),
                Text('${r.daysAgo} days ago', style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
              ],
            ),
          ),
      ],
    );
  }
}
