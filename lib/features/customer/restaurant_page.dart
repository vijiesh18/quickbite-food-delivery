import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/geo.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/catalog.dart';
import 'food_widgets.dart';
import 'group_order_page.dart';

class RestaurantPage extends StatefulWidget {
  const RestaurantPage({super.key, required this.restaurantId});
  final String restaurantId;

  @override
  State<RestaurantPage> createState() => _RestaurantPageState();
}

class _RestaurantPageState extends State<RestaurantPage> {
  bool _vegOnly = false;

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<Catalog>();
    final r = catalog.restaurant(widget.restaurantId);
    if (r == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(emoji: '🏚️', title: 'Restaurant not found', message: 'It may have been removed.'),
      );
    }
    final menu = catalog.menuOf(r.id).where((f) => !_vegOnly || f.isVeg).toList();
    final groups = <FoodCategory, List<FoodItem>>{};
    for (final f in menu) {
      groups.putIfAbsent(categoryById(f.category), () => []).add(f);
    }
    final recommended = menu.where((f) => f.isPopular).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 230,
            pinned: true,
            stretch: true,
            backgroundColor: r.colorValue,
            foregroundColor: Colors.white,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: CircleAvatar(
                backgroundColor: Colors.white,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, color: AppColors.ink, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
            title: Text(r.name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
            flexibleSpace: FlexibleSpaceBar(
              collapseMode: CollapseMode.parallax,
              background: FoodArt(emoji: r.emoji, color: r.colorValue, radius: 0, emojiScale: 0.42),
            ),
          ),
          SliverToBoxAdapter(child: _InfoCard(restaurant: r)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
              child: Row(
                children: [
                  const Expanded(child: Text('Menu', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
                  const Icon(Icons.eco_rounded, size: 18, color: AppColors.veg),
                  const SizedBox(width: 4),
                  const Text('Veg only', style: TextStyle(fontWeight: FontWeight.w500)),
                  Switch(value: _vegOnly, onChanged: (v) => setState(() => _vegOnly = v)),
                ],
              ),
            ),
          ),
          if (menu.isEmpty)
            const SliverToBoxAdapter(
              child: EmptyState(emoji: '🍽️', title: 'No dishes here yet', message: 'Check back soon — the kitchen is updating its menu.'),
            ),
          if (recommended.isNotEmpty && !_vegOnly) ...[
            _header('Recommended', recommended.length),
            SliverList.separated(
              itemCount: recommended.length,
              separatorBuilder: (_, _) => const Divider(indent: 20, endIndent: 20),
              itemBuilder: (_, i) => FoodTile(item: recommended[i]),
            ),
          ],
          for (final entry in groups.entries) ...[
            _header('${entry.key.emoji}  ${entry.key.name}', entry.value.length),
            SliverList.separated(
              itemCount: entry.value.length,
              separatorBuilder: (_, _) => const Divider(indent: 20, endIndent: 20),
              itemBuilder: (_, i) => FoodTile(item: entry.value[i]),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
      bottomNavigationBar: const CartBar(),
    );
  }

  Widget _header(String title, int count) => SliverToBoxAdapter(
        child: Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.bg, width: 8))),
          child: Text('$title ($count)', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ),
      );
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.restaurant});
  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final r = restaurant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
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
                    Text(r.name, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(r.tagline, style: const TextStyle(color: AppColors.body)),
                    const SizedBox(height: 4),
                    Text(r.cuisineLine, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
                  ],
                ),
              ),
              Column(
                children: [
                  RatingPill(rating: r.rating),
                  const SizedBox(height: 4),
                  Text('${r.ratingCount}+ ratings', style: const TextStyle(color: AppColors.muted, fontSize: 11)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(18)),
            child: Row(
              children: [
                _Fact(icon: Icons.schedule_rounded, value: r.etaLabel, label: 'Delivery'),
                _divider(),
                _Fact(icon: Icons.near_me_rounded, value: r.distanceLabel, label: 'Distance'),
                _divider(),
                _Fact(icon: Icons.delivery_dining_rounded, value: money(r.deliveryFee), label: 'Delivery fee'),
              ],
            ),
          ),
          if (r.address.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.storefront_rounded, size: 16, color: AppColors.muted),
                const SizedBox(width: 6),
                Expanded(child: Text(r.address, style: const TextStyle(color: AppColors.muted, fontSize: 12.5))),
              ],
            ),
          ],
          if (!r.isOpen) ...[
            const SizedBox(height: 12),
            const InfoBanner(
              icon: Icons.nightlight_round,
              color: AppColors.nonVeg,
              text: 'This restaurant is closed right now. You can browse the menu, but ordering is paused.',
            ),
          ] else if (r.tooFar) ...[
            const SizedBox(height: 12),
            InfoBanner(
              icon: Icons.wrong_location_rounded,
              color: AppColors.nonVeg,
              text: "This restaurant is ${r.distanceLabel} from your selected address, beyond our ${DeliveryModel.maxDeliveryKm.round()} km delivery range. Choose a closer address to order.",
            ),
          ] else if (r.offer != null) ...[
            const SizedBox(height: 12),
            InfoBanner(icon: Icons.local_offer_rounded, text: '${r.offer} • apply a code at checkout'),
          ],
          if (r.canOrder) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => startGroupOrder(context, r),
                icon: const Icon(Icons.groups_rounded),
                label: const Text('Order with friends · split the bill'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 34, color: AppColors.line);
}

class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.value, required this.label});
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: AppColors.primary),
                const SizedBox(width: 4),
                Flexible(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
              ],
            ),
            const SizedBox(height: 2),
            Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 11.5)),
          ],
        ),
      );
}
