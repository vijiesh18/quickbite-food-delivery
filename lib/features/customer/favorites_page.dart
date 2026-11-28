import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/catalog.dart';
import '../../state/customer_nav.dart';
import '../../state/session.dart';
import 'food_widgets.dart';

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final catalog = context.watch<Catalog>();
    final favs = (session.user?.favorites ?? const <String>[])
        .map(catalog.food)
        .whereType<FoodItem>()
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Favourites')),
      body: favs.isEmpty
          ? EmptyState(
              emoji: '💖',
              title: 'No favourites yet',
              message: 'Tap the heart on any dish to save it here for quick reordering.',
              actionLabel: 'Explore dishes',
              onAction: () {
                context.read<CustomerNav>().go(CustomerNav.home);
                Navigator.of(context).popUntil((r) => r.isFirst);
              },
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: favs.length,
              separatorBuilder: (_, _) => const Divider(indent: 20, endIndent: 20),
              itemBuilder: (_, i) => Stack(
                children: [
                  FoodTile(item: favs[i], showRestaurant: true),
                  Positioned(right: 20, top: 10, child: FavoriteButton(foodId: favs[i].id, size: 30)),
                ],
              ),
            ),
      bottomNavigationBar: const CartBar(),
    );
  }
}
