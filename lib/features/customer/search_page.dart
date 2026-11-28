import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/routes.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/catalog.dart';
import 'food_widgets.dart';
import 'restaurant_page.dart';

enum _DishSort {
  relevance('Relevance'),
  rating('Top rated'),
  priceLow('Price: low to high'),
  priceHigh('Price: high to low');

  const _DishSort(this.label);
  final String label;
}

const _trending = ['Biryani', 'Pizza', 'Burger', 'Dosa', 'Momos', 'Cheesecake', 'Sushi', 'Salad'];

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.initialCategory});
  final String? initialCategory;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _ctrl = TextEditingController();
  late String? _category = widget.initialCategory;
  bool _veg = false;
  _DishSort _sort = _DishSort.relevance;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<FoodItem> _dishes(Catalog catalog) {
    final list = catalog.searchFoods(_ctrl.text, category: _category).where((f) => !_veg || f.isVeg).toList();
    list.sort((a, b) {
      final o = (catalog.isOrderable(b) ? 1 : 0) - (catalog.isOrderable(a) ? 1 : 0);
      if (o != 0) return o;
      return switch (_sort) {
        _DishSort.relevance => (b.isPopular ? 1 : 0).compareTo(a.isPopular ? 1 : 0) * 10 + b.rating.compareTo(a.rating),
        _DishSort.rating => b.rating.compareTo(a.rating),
        _DishSort.priceLow => a.price.compareTo(b.price),
        _DishSort.priceHigh => b.price.compareTo(a.price),
      };
    });
    return list;
  }

  void _openRestaurant(Restaurant r) =>
      Navigator.of(context).push(slideRoute(RestaurantPage(restaurantId: r.id)));

  @override
  Widget build(BuildContext context) {
    final catalog = context.watch<Catalog>();
    final browsing = _ctrl.text.trim().isEmpty && _category == null;

    return Scaffold(
      appBar: AppBar(title: const Text('Search'), automaticallyImplyLeading: false),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
            child: TextField(
              controller: _ctrl,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search dishes, cuisines or restaurants',
                fillColor: Colors.white,
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                suffixIcon: _ctrl.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () => setState(_ctrl.clear),
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                _catChip(null, 'All', '🍽️'),
                for (final c in kCategories) _catChip(c.id, c.name, c.emoji),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(child: browsing ? _browse(catalog) : _results(catalog)),
        ],
      ),
    );
  }

  Widget _catChip(String? id, String label, String emoji) {
    final selected = _category == id;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text('$emoji  $label'),
        selected: selected,
        onSelected: (_) => setState(() => _category = id),
        labelStyle: TextStyle(
          color: selected ? AppColors.primary : AppColors.body,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
        ),
        side: BorderSide(color: selected ? AppColors.primary : AppColors.line),
      ),
    );
  }

  Widget _browse(Catalog catalog) {
    final nearby = [...catalog.restaurants]..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        const SectionHeader(title: 'Trending searches', padding: EdgeInsets.fromLTRB(20, 16, 12, 10)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final term in _trending)
                ActionChip(
                  avatar: const Icon(Icons.trending_up_rounded, size: 16, color: AppColors.primary),
                  label: Text(term),
                  onPressed: () => setState(() => _ctrl.text = term),
                ),
            ],
          ),
        ),
        const SectionHeader(title: 'Nearest to you', padding: EdgeInsets.fromLTRB(20, 24, 12, 10)),
        for (final r in nearby) _RestaurantRow(restaurant: r, onTap: () => _openRestaurant(r)),
      ],
    );
  }

  Widget _results(Catalog catalog) {
    final dishes = _dishes(catalog);
    final restaurants = catalog.searchRestaurants(_ctrl.text, category: _category);
    if (dishes.isEmpty && restaurants.isEmpty) {
      return EmptyState(
        emoji: '🔍',
        title: 'Nothing found',
        message: 'We could not find "${_ctrl.text.trim()}". Try another dish or cuisine.',
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (restaurants.isNotEmpty) ...[
          SectionHeader(title: 'Restaurants (${restaurants.length})', padding: const EdgeInsets.fromLTRB(20, 14, 12, 6)),
          for (final r in restaurants.take(4)) _RestaurantRow(restaurant: r, onTap: () => _openRestaurant(r)),
        ],
        if (dishes.isNotEmpty) ...[
          SectionHeader(title: 'Dishes (${dishes.length})', padding: const EdgeInsets.fromLTRB(20, 18, 12, 6)),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                FilterChip(
                  avatar: Icon(Icons.eco_rounded, size: 16, color: _veg ? AppColors.veg : AppColors.muted),
                  label: const Text('Veg only'),
                  selected: _veg,
                  onSelected: (v) => setState(() => _veg = v),
                  selectedColor: AppColors.veg.withValues(alpha: 0.12),
                  side: BorderSide(color: _veg ? AppColors.veg : AppColors.line),
                ),
                const SizedBox(width: 8),
                for (final s in _DishSort.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(s.label),
                      selected: _sort == s,
                      onSelected: (_) => setState(() => _sort = s),
                      labelStyle: TextStyle(color: _sort == s ? AppColors.primary : AppColors.body),
                      side: BorderSide(color: _sort == s ? AppColors.primary : AppColors.line),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < dishes.length; i++) ...[
            if (i > 0) const Divider(indent: 20, endIndent: 20),
            FoodTile(item: dishes[i], showRestaurant: true),
          ],
        ],
      ],
    );
  }
}

class _RestaurantRow extends StatelessWidget {
  const _RestaurantRow({required this.restaurant, required this.onTap});
  final Restaurant restaurant;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = restaurant;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Opacity(
          opacity: r.canOrder ? 1 : 0.5,
          child: Row(
            children: [
              FoodArt(emoji: r.emoji, color: r.colorValue, width: 72, height: 72, radius: 18),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                    const SizedBox(height: 2),
                    Text(r.cuisineLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded, size: 15, color: AppColors.star),
                        const SizedBox(width: 2),
                        Text(r.rating.toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                        Text('  •  ${r.etaLabel}  •  ${r.distanceLabel}',
                            style: const TextStyle(color: AppColors.body, fontSize: 12.5)),
                      ],
                    ),
                    if (!r.isOpen)
                      const Text('Closed now', style: TextStyle(color: AppColors.nonVeg, fontSize: 12, fontWeight: FontWeight.w600))
                    else if (r.tooFar)
                      const Text('Too far to deliver to you', style: TextStyle(color: AppColors.nonVeg, fontSize: 12, fontWeight: FontWeight.w600))
                    else if (r.offer != null)
                      Text(r.offer!, style: const TextStyle(color: AppColors.info, fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              Text(money(r.deliveryFee), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
