import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/geo.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'session.dart';

/// Live restaurants and dishes, with the lookups the screens need.
///
/// Distance, delivery time and "too far" are worked out from the customer's
/// selected delivery address, so every screen shows numbers for where the
/// food is actually going.
class Catalog extends ChangeNotifier {
  Catalog(this.repo, {this.session}) {
    _restaurantSub = repo.watchRestaurants().listen((list) {
      _raw = list;
      _restaurantsLoaded = true;
      _rebuild();
      notifyListeners();
    }, onError: _onError);
    _foodSub = repo.watchFoods().listen((list) {
      foods = list;
      _foodsLoaded = true;
      notifyListeners();
    }, onError: _onError);
    _dealSub = repo.watchDeals().listen((list) {
      deals = list;
      notifyListeners();
    }, onError: (Object e) => debugPrint('Deals unavailable: $e'));
    session?.addListener(_onSession);
    _onSession();
  }

  final AppRepository repo;
  /// Supplies the selected delivery address (customers only).
  final Session? session;
  late final StreamSubscription<List<Restaurant>> _restaurantSub;
  late final StreamSubscription<List<FoodItem>> _foodSub;
  late final StreamSubscription<List<SurplusDeal>> _dealSub;

  /// All surplus deals (any restaurant, including sold-out ones).
  List<SurplusDeal> deals = [];
  bool _restaurantsLoaded = false;
  bool _foodsLoaded = false;
  String? error;

  List<Restaurant> _raw = [];
  List<Restaurant> restaurants = [];
  List<FoodItem> foods = [];

  /// Where orders are being delivered (the selected address's pin).
  GeoPoint? deliveryPoint;

  bool get loading => error == null && (!_restaurantsLoaded || !_foodsLoaded);

  /// Live surplus deals within reach of the delivery address, nearest first.
  List<({SurplusDeal deal, double km})> get nearbyDeals {
    final point = deliveryPoint;
    final out = <({SurplusDeal deal, double km})>[];
    for (final d in deals) {
      if (!d.isLive) continue;
      final pin = d.pin;
      final km = point == null || pin == null ? 0.0 : DeliveryModel.roadKm(pin, point);
      if (km <= DeliveryModel.maxDeliveryKm) out.add((deal: d, km: km));
    }
    out.sort((a, b) => a.km.compareTo(b.km));
    return out;
  }

  /// Restaurants that deliver to the selected address.
  List<Restaurant> get inRange => restaurants.where((r) => !r.tooFar).toList();

  void _onError(Object e) {
    error = e.toString();
    notifyListeners();
  }

  void _onSession() {
    final s = session;
    if (s == null) return;
    // Only customers order food; partners and riders see stored values.
    final point = s.user?.role == UserRole.customer ? s.selectedAddress?.pin : null;
    if (point == deliveryPoint) return;
    deliveryPoint = point;
    _rebuild();
    notifyListeners();
    if (point != null) repo.prepareDeliveryArea(point);
  }

  void _rebuild() {
    final point = deliveryPoint;
    restaurants = [for (final r in _raw) point == null ? r : r.deliveringTo(point)]
      ..sort((a, b) {
        if (a.tooFar != b.tooFar) return a.tooFar ? 1 : -1;
        return a.distanceKm.compareTo(b.distanceKm);
      });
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

  bool isOrderable(FoodItem f) => f.isAvailable && (restaurant(f.restaurantId)?.canOrder ?? false);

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
    session?.removeListener(_onSession);
    _restaurantSub.cancel();
    _foodSub.cancel();
    _dealSub.cancel();
    super.dispose();
  }
}
