import '../data/models.dart';

/// Calories and protein of one order (the customer's share of it).
class MealNutrition {
  const MealNutrition({required this.order, required this.calories, required this.protein, required this.complete});
  final FoodOrder order;
  final int calories;
  final int protein;

  /// False when some dishes had no nutrition info.
  final bool complete;
}

/// One day of the week's nutrition from QuickBite orders.
class DayNutrition {
  const DayNutrition(this.day, this.meals);
  final DateTime day;
  final List<MealNutrition> meals;
  int get calories => meals.fold(0, (s, m) => s + m.calories);
  int get protein => meals.fold(0, (s, m) => s + m.protein);
}

/// Nutrition of the meals ordered this week (Monday to Sunday).
class WeekNutrition {
  const WeekNutrition({required this.start, required this.days});
  final DateTime start;
  final List<DayNutrition> days;

  List<MealNutrition> get meals => [for (final d in days) ...d.meals];
  int get calories => days.fold(0, (s, d) => s + d.calories);
  int get protein => days.fold(0, (s, d) => s + d.protein);
  int get mealCount => meals.length;
  int get averageMealCalories => mealCount == 0 ? 0 : (calories / mealCount).round();
  int mealsOver(int goal) => goal <= 0 ? 0 : meals.where((m) => m.calories > goal).length;
  bool get complete => meals.every((m) => m.complete);
}

class Nutrition {
  const Nutrition._();

  /// Monday 00:00 of the week containing [now].
  static DateTime weekStart(DateTime now) {
    final d = DateTime(now.year, now.month, now.day);
    return d.subtract(Duration(days: d.weekday - DateTime.monday));
  }

  /// Nutrition of [o] for [uid]. Group orders count the customer's share of
  /// the bill (their dishes aren't stored separately).
  static MealNutrition of(FoodOrder o, String uid, {FoodItem? Function(String foodId)? lookup}) {
    var cal = 0, pro = 0;
    var complete = true;
    for (final l in o.lines) {
      var c = l.calories, p = l.protein;
      if (c == 0 || p == 0) {
        final f = lookup?.call(l.foodId);
        if (c == 0) c = f?.calories ?? 0;
        if (p == 0) p = f?.protein ?? 0;
      }
      if (c == 0) complete = false;
      cal += c * l.qty;
      pro += p * l.qty;
    }
    if (o.isGroup && o.total > 0) {
      final share = o.splits.where((s) => s.uid == uid).firstOrNull?.amount ?? 0;
      final f = (share / o.total).clamp(0.0, 1.0);
      cal = (cal * f).round();
      pro = (pro * f).round();
    }
    return MealNutrition(order: o, calories: cal, protein: pro, complete: complete);
  }

  static WeekNutrition week(
    List<FoodOrder> orders,
    String uid, {
    DateTime? now,
    FoodItem? Function(String foodId)? lookup,
  }) {
    final start = weekStart(now ?? DateTime.now());
    final days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
    final byDay = {for (final d in days) d: <MealNutrition>[]};
    for (final o in orders) {
      if (o.status != OrderStatus.delivered) continue;
      if (o.customerId != uid && !o.memberIds.contains(uid)) continue;
      final at = o.timeOf(OrderStatus.delivered) ?? o.createdAt;
      final day = DateTime(at.year, at.month, at.day);
      final list = byDay[day];
      if (list == null) continue;
      list.add(of(o, uid, lookup: lookup));
    }
    return WeekNutrition(start: start, days: [for (final d in days) DayNutrition(d, byDay[d]!)]);
  }
}
