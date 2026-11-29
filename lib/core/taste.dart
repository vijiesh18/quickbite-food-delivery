import '../data/models.dart';

/// Breakfast, lunch, snacks or dinner, from the hour of the day.
enum MealSlot {
  breakfast('breakfast', '☕'),
  lunch('lunch', '🍛'),
  snacks('evening snack', '🍟'),
  dinner('dinner', '🌙');

  const MealSlot(this.label, this.emoji);
  final String label;
  final String emoji;

  static MealSlot of(DateTime t) {
    final h = t.hour;
    if (h >= 5 && h < 11) return MealSlot.breakfast;
    if (h >= 11 && h < 16) return MealSlot.lunch;
    if (h >= 16 && h < 19) return MealSlot.snacks;
    return MealSlot.dinner;
  }
}

/// An order the customer places again and again.
class UsualOrder {
  const UsualOrder({required this.order, required this.times, required this.slot});

  /// The most recent order of this kind (its dishes and restaurant).
  final FoodOrder order;

  /// How many times they ordered it.
  final int times;

  /// When they usually order it.
  final MealSlot slot;
}

/// What QuickBite has learned from a customer's past orders: favourite
/// dishes and cuisines, their usual order for each meal, veg share and
/// typical spend. Worked out on the phone from their order history; nothing
/// is stored apart from the orders themselves.
class TasteProfile {
  const TasteProfile({
    required this.orderCount,
    required this.favourites,
    required this.usuals,
    required this.vegShare,
    required this.averageSpend,
    required this.restaurants,
  });

  static const empty = TasteProfile(
    orderCount: 0,
    favourites: [],
    usuals: [],
    vegShare: 0,
    averageSpend: 0,
    restaurants: [],
  );

  final int orderCount;

  /// Dish names with how many portions were ordered, most first.
  final List<({String foodId, String name, int qty})> favourites;

  /// Repeat orders, most frequent first.
  final List<UsualOrder> usuals;

  /// Share of ordered portions that were vegetarian (0–1).
  final double vegShare;
  final double averageSpend;

  /// Restaurant names, most ordered from first.
  final List<String> restaurants;

  bool get isEmpty => orderCount == 0;

  /// The usual order for [now]'s meal, else the overall favourite repeat.
  UsualOrder? usualFor(DateTime now) {
    final slot = MealSlot.of(now);
    for (final u in usuals) {
      if (u.slot == slot) return u;
    }
    return usuals.firstOrNull;
  }

  /// Orders the customer placed and received themselves (not group shares).
  static TasteProfile from(List<FoodOrder> orders, String customerId, {DateTime? now}) {
    final cutoff = (now ?? DateTime.now()).subtract(const Duration(days: 120));
    final mine = orders
        .where((o) =>
            o.customerId == customerId &&
            o.status == OrderStatus.delivered &&
            !o.isPickup &&
            !o.isGroup &&
            o.createdAt.isAfter(cutoff))
        .toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));
    if (mine.isEmpty) return empty;

    final dishQty = <String, int>{};
    final dishName = <String, String>{};
    final restaurantCount = <String, int>{};
    var veg = 0, portions = 0;
    var spend = 0.0;
    final byKind = <String, List<FoodOrder>>{};
    for (final o in mine) {
      spend += o.total;
      restaurantCount[o.restaurantName] = (restaurantCount[o.restaurantName] ?? 0) + 1;
      for (final l in o.lines) {
        dishQty[l.foodId] = (dishQty[l.foodId] ?? 0) + l.qty;
        dishName[l.foodId] = l.name;
        portions += l.qty;
        if (l.isVeg) veg += l.qty;
      }
      final key = '${o.restaurantId}|${(o.lines.map((l) => l.foodId).toList()..sort()).join(',')}';
      byKind.putIfAbsent(key, () => []).add(o);
    }

    final usuals = <UsualOrder>[];
    for (final group in byKind.values) {
      if (group.length < 2) continue;
      final slots = <MealSlot, int>{};
      for (final o in group) {
        final s = MealSlot.of(o.createdAt);
        slots[s] = (slots[s] ?? 0) + 1;
      }
      final slot = (slots.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
      usuals.add(UsualOrder(order: group.first, times: group.length, slot: slot));
    }
    usuals.sort((a, b) => b.times != a.times
        ? b.times.compareTo(a.times)
        : b.order.createdAtMs.compareTo(a.order.createdAtMs));

    final favs = dishQty.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final rest = restaurantCount.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return TasteProfile(
      orderCount: mine.length,
      favourites: [for (final e in favs.take(8)) (foodId: e.key, name: dishName[e.key]!, qty: e.value)],
      usuals: usuals,
      vegShare: portions == 0 ? 0 : veg / portions,
      averageSpend: spend / mine.length,
      restaurants: [for (final e in rest.take(4)) e.key],
    );
  }

  /// A compact description for QuickBite AI (sent with each question).
  Map<String, dynamic> toAssistantJson(AppUser user, DateTime now) => {
        'orders': orderCount,
        'favouriteDishIds': [for (final f in favourites.take(6)) f.foodId],
        'favouriteDishes': [for (final f in favourites.take(6)) f.name],
        'favouriteRestaurants': restaurants,
        'vegShare': (vegShare * 100).round(),
        'averageSpend': averageSpend.round(),
        if (usualFor(now) case final u?)
          'usual': {
            'restaurantId': u.order.restaurantId,
            'items': [for (final l in u.order.lines) {'foodId': l.foodId, 'qty': l.qty}],
            'slot': u.slot.label,
            'times': u.times,
          },
        'mealNow': MealSlot.of(now).label,
        'avoid': [for (final id in user.allergies) allergenById(id)?.label ?? id],
        if (user.mealCalorieGoal > 0) 'mealCalorieGoal': user.mealCalorieGoal,
      };
}
