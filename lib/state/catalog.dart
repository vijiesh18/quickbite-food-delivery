import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/repository.dart';

/// Live restaurants and dishes, with the lookups the screens need.
class Catalog extends ChangeNotifier {
  Catalog(this.repo) {
    _restaurantSub = repo.watchRestaurants().listen((list) {
      restaurants = list..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
      _restaurantsLoaded = true;
      notifyListeners();
    }, onError: _onError);
    _foodSub = repo.watchFoods().listen((list) {
      foods = list;
      _foodsLoaded = true;
      notifyListeners();
    }, onError: _onError);
  }

  final AppRepository repo;
  late final StreamSubscription<List<Restaurant>> _restaurantSub;
  late final StreamSubscription<List<FoodItem>> _foodSub;
  bool _restaurantsLoaded = false;
  bool _foodsLoaded = false;
  String? error;

  List<Restaurant> restaurants = [];
  List<FoodItem> foods = [];

  bool get loading => error == null && (!_restaurantsLoaded || !_foodsLoaded);

  void _onError(Object e) {
    error = e.toString();
    notifyListeners();
  }

  Restaurant? restaurant(String id) {
    for (final r in restaurants) {
      if (r.id == id) return r;
    }
    return null;
  }

  FoodItem? food(String id) {
    for (final f in foods) {
      if (f.id == id) return f;
    }
    return null;
  }

  bool isOrderable(FoodItem f) => f.isAvailable && (restaurant(f.restaurantId)?.isOpen ?? false);

  List<FoodItem> menuOf(String restaurantId) =>
      foods.where((f) => f.restaurantId == restaurantId).toList()
        ..sort((a, b) {
          final ca = kCategories.indexWhere((c) => c.id == a.category);
          final cb = kCategories.indexWhere((c) => c.id == b.category);
          if (ca != cb) return ca.compareTo(cb);
          if (a.isPopular != b.isPopular) return a.isPopular ? -1 : 1;
          return a.name.compareTo(b.name);
        });

  List<FoodItem> get popular => foods.where((f) => f.isPopular && isOrderable(f)).toList()
    ..sort((a, b) => b.rating.compareTo(a.rating));

  /// Restaurants that serve at least one dish in [categoryId].
  Set<String> restaurantIdsFor(String categoryId) =>
      foods.where((f) => f.category == categoryId).map((f) => f.restaurantId).toSet();

  List<FoodItem> searchFoods(String query, {String? category}) {
    final q = query.trim().toLowerCase();
    return foods.where((f) {
      if (category != null && f.category != category) return false;
      if (q.isEmpty) return true;
      final r = restaurant(f.restaurantId);
      return f.name.toLowerCase().contains(q) ||
          f.description.toLowerCase().contains(q) ||
          categoryById(f.category).name.toLowerCase().contains(q) ||
          (r?.name.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  List<Restaurant> searchRestaurants(String query, {String? category}) {
    final q = query.trim().toLowerCase();
    final inCategory = category == null ? null : restaurantIdsFor(category);
    return restaurants.where((r) {
      if (inCategory != null && !inCategory.contains(r.id)) return false;
      if (q.isEmpty) return true;
      return r.name.toLowerCase().contains(q) ||
          r.cuisines.any((c) => c.toLowerCase().contains(q)) ||
          r.tagline.toLowerCase().contains(q);
    }).toList();
  }

  @override
  void dispose() {
    _restaurantSub.cancel();
    _foodSub.cancel();
    super.dispose();
  }
}
