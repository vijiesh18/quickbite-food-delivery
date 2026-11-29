import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../data/models.dart';
import 'config.dart';
import 'taste.dart';

/// One dish the assistant suggests, with how many and why.
class AssistantPick {
  const AssistantPick({required this.food, required this.qty, required this.reason});
  final FoodItem food;
  final int qty;
  final String reason;
}

class AssistantReply {
  const AssistantReply({required this.text, this.picks = const [], this.suggestions = const [], this.byClaude = false});
  final String text;
  final List<AssistantPick> picks;

  /// Follow-up prompts to offer as chips.
  final List<String> suggestions;

  /// Answered by Claude (true) or the on-device matcher (false).
  final bool byClaude;
}

class AssistantTurn {
  const AssistantTurn({required this.fromUser, required this.text});
  final bool fromUser;
  final String text;
}

/// What the assistant may recommend: orderable dishes from restaurants that
/// deliver to the customer, with that restaurant's delivery time and distance.
class MenuEntry {
  const MenuEntry({required this.food, required this.restaurant});
  final FoodItem food;
  final Restaurant restaurant;
}

/// What the assistant knows about the customer: their taste (from past
/// orders), allergies and meal goal.
class AssistantMemory {
  const AssistantMemory({required this.user, required this.taste, required this.now});
  final AppUser user;
  final TasteProfile taste;
  final DateTime now;

  UsualOrder? get usual => taste.usualFor(now);
}

/// The QuickBite AI food assistant. With [AppConfig.assistantUrl] set, the
/// request goes to the Cloudflare Worker, which asks Claude; the API key lives
/// only in the worker. Without it (or if the worker can't be reached) a
/// small on-device matcher answers, so the demo always works.
class FoodAssistant {
  const FoodAssistant._();

  static bool get usesClaude => AppConfig.assistantUrl.isNotEmpty;

  static Future<AssistantReply> ask({
    required String message,
    required List<AssistantTurn> history,
    required List<MenuEntry> menu,
    AssistantMemory? memory,
  }) async {
    // Never offer dishes that seem to contain something the customer avoids.
    final avoid = memory?.user.allergies ?? const <String>[];
    if (avoid.isNotEmpty) menu = menu.where((m) => allergensIn(m.food, avoid).isEmpty).toList();
    if (menu.isEmpty) {
      return const AssistantReply(
        text: "No restaurants deliver to your selected address right now, so I can't suggest anything yet. Try another address?",
      );
    }
    if (usesClaude) {
      try {
        return await _askClaude(message, history, menu, memory);
      } catch (e) {
        debugPrint('Assistant server unavailable, using on-device matcher: $e');
      }
    }
    return localMatch(message, menu, memory: memory);
  }

  static Future<AssistantReply> _askClaude(
      String message, List<AssistantTurn> history, List<MenuEntry> menu, AssistantMemory? memory) async {
    final byId = {for (final m in menu) m.food.id: m};
    final body = jsonEncode({
      'message': message,
      'history': [
        for (final t in history.length > 8 ? history.sublist(history.length - 8) : history)
          {'role': t.fromUser ? 'user' : 'assistant', 'text': t.text},
      ],
      'menu': [
        for (final m in menu)
          {
            'id': m.food.id,
            'name': m.food.name,
            'restaurantId': m.restaurant.id,
            'restaurant': m.restaurant.name,
            'price': m.food.price.round(),
            'veg': m.food.isVeg,
            'category': categoryById(m.food.category).name,
            'rating': m.food.rating,
            'popular': m.food.isPopular,
            'calories': m.food.calories,
            'protein': m.food.protein,
            'about': m.food.description.length > 90 ? '${m.food.description.substring(0, 90)}…' : m.food.description,
            'etaMin': m.restaurant.deliveryMinutes,
            'km': m.restaurant.distanceKm,
          },
      ],
      if (memory != null && (!memory.taste.isEmpty || memory.user.allergies.isNotEmpty || memory.user.mealCalorieGoal > 0))
        'profile': memory.taste.toAssistantJson(memory.user, memory.now),
    });
    final res = await http
        .post(Uri.parse(AppConfig.assistantUrl), headers: {'Content-Type': 'application/json'}, body: body)
        .timeout(const Duration(seconds: 45));
    if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}: ${res.body}');
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final picks = <AssistantPick>[];
    String? restaurantId;
    for (final p in (json['picks'] as List? ?? const [])) {
      if (p is! Map) continue;
      final entry = byId[p['foodId']];
      if (entry == null) continue; // never trust an id we didn't send
      // The cart holds one restaurant at a time.
      restaurantId ??= entry.restaurant.id;
      if (entry.restaurant.id != restaurantId) continue;
      final qty = (p['qty'] is num ? (p['qty'] as num).toInt() : 1).clamp(1, 10);
      picks.add(AssistantPick(food: entry.food, qty: qty, reason: '${p['reason'] ?? ''}'));
    }
    return AssistantReply(
      text: '${json['reply'] ?? ''}'.trim().isEmpty ? 'Here are some ideas:' : '${json['reply']}',
      picks: picks.take(6).toList(),
      suggestions: [for (final s in (json['suggestions'] as List? ?? const [])) if (s is String) s].take(3).toList(),
      byClaude: true,
    );
  }

  // ---------------------------------------------------------------------------
  // On-device matcher (English, plus common Malayalam and Hindi words)
  // ---------------------------------------------------------------------------
  @visibleForTesting
  static AssistantReply localMatch(String message, List<MenuEntry> menu, {AssistantMemory? memory}) {
    final q = message.toLowerCase();
    bool has(List<String> words) => words.any(q.contains);

    // "My usual" / "same as last time" / പതിവ് / हमेशा वाला
    final usual = memory?.usual;
    if (usual != null &&
        has(['usual', 'same as', 'again', 'reorder', 'repeat', 'last time', 'regular', 'പതിവ്', 'സ്ഥിരം', 'हमेशा', 'वही', 'पिछली बार'])) {
      final byId = {for (final m in menu) m.food.id: m};
      final picks = <AssistantPick>[
        for (final l in usual.order.lines)
          if (byId[l.foodId] case final m?) AssistantPick(food: m.food, qty: l.qty, reason: 'your usual · ordered ${usual.times} times'),
      ];
      if (picks.isNotEmpty) {
        final total = picks.fold<double>(0, (s, p) => s + p.food.price * p.qty);
        return AssistantReply(
          text: 'Your usual from ${usual.order.restaurantName}: about ₹${total.round()}. Tap "Add all to cart" and it\'s on its way.',
          picks: picks,
          suggestions: const ['Something different today', 'Make it lighter', 'Add a dessert'],
        );
      }
    }
    final favourites = {for (final f in memory?.taste.favourites ?? const []) f.foodId: f.qty};
    final mealGoal = memory?.user.mealCalorieGoal ?? 0;

    // Budget: "under 300", "below ₹250", "300 rs", "₹ 400"
    double? budget;
    final money = RegExp(r'(?:under|below|less than|within|upto|up to|max|₹|rs\.?|inr)\s*₹?\s*(\d{2,5})|(\d{2,5})\s*(?:rs|rupees|₹|/-)')
        .firstMatch(q);
    if (money != null) budget = double.tryParse(money.group(1) ?? money.group(2) ?? '');

    // People: "for 2", "for two", "for 3 people"
    var people = 1;
    const words = {'two': 2, 'three': 3, 'four': 4, 'five': 5, 'couple': 2, 'രണ്ട്': 2, 'दो': 2, 'तीन': 3};
    final num = RegExp(r'for\s+(\d)').firstMatch(q);
    if (num != null) {
      people = int.parse(num.group(1)!);
    } else {
      for (final e in words.entries) {
        if (q.contains(e.key)) people = e.value;
      }
    }
    people = people.clamp(1, 6);

    final veg = has(['veg', 'vegetarian', 'no meat', 'വെജ്', 'സസ്യ', 'शाकाहारी', 'वेज']) && !has(['non veg', 'non-veg', 'nonveg']);
    final nonVeg = has(['chicken', 'non veg', 'non-veg', 'nonveg', 'meat', 'fish', 'egg', 'ചിക്കൻ', 'मटन', 'चिकन']);
    final spicy = has(['spicy', 'hot ', 'masala', 'chilli', 'chili', 'എരിവ്', 'तीखा', 'मसालेदार']);
    final sweet = has(['sweet', 'dessert', 'cake', 'ice cream', 'chocolate', 'മധുരം', 'मीठा']);
    final healthy = has(['healthy', 'light', 'diet', 'low cal', 'salad', 'protein', 'हल्का', 'ലൈറ്റ്']);
    final fast = has(['fast', 'quick', 'hurry', 'asap', 'jaldi', 'जल्दी', 'വേഗം']);
    final drink = has(['drink', 'coffee', 'juice', 'shake', 'tea', 'chai', 'കാപ്പി', 'चाय']);

    const cats = {
      'biryani': ['biryani', 'ബിരിയാണി', 'बिरयानी'],
      'burger': ['burger', 'fries'],
      'pizza': ['pizza'],
      'north_indian': ['north indian', 'curry', 'naan', 'paneer', 'dal'],
      'south_indian': ['south indian', 'dosa', 'idli', 'vada', 'ദോശ', 'डोसा'],
      'chinese': ['chinese', 'noodle', 'momo', 'manchurian', 'fried rice'],
      'sushi': ['sushi', 'japanese', 'ramen', 'bento'],
      'dessert': ['dessert', 'cake', 'brownie', 'ice cream', 'waffle', 'sweet'],
      'drinks': ['drink', 'coffee', 'juice', 'shake', 'tea'],
      'healthy': ['healthy', 'salad', 'bowl'],
    };
    final wanted = {
      for (final e in cats.entries)
        if (e.value.any(q.contains)) e.key,
    };

    var pool = menu.where((m) {
      final f = m.food;
      if (veg && !f.isVeg) return false;
      if (nonVeg && !veg && f.isVeg && wanted.isEmpty) return false;
      if (wanted.isNotEmpty && !wanted.contains(f.category)) return false;
      if (sweet && wanted.isEmpty && f.category != 'dessert') return false;
      if (drink && wanted.isEmpty && f.category != 'drinks') return false;
      if (healthy && f.category != 'healthy' && f.calories > 500) return false;
      if (fast && m.restaurant.deliveryMinutes > 30) return false;
      if (budget != null && f.price * people > budget) return false;
      return true;
    }).toList();

    double score(MenuEntry m) {
      var s = m.food.rating * 10 + (m.food.isPopular ? 6 : 0) - m.restaurant.deliveryMinutes / 6;
      // Things they love rank higher; so do dishes inside their meal goal.
      s += (favourites[m.food.id] ?? 0).clamp(0, 4) * 3;
      if (mealGoal > 0 && m.food.calories > 0 && m.food.calories > mealGoal) s -= 8;
      if (spicy && RegExp('spic|chilli|schezwan|peri|masala|hot').hasMatch(m.food.description.toLowerCase() + m.food.name.toLowerCase())) {
        s += 12;
      }
      return s;
    }

    pool.sort((a, b) => score(b).compareTo(score(a)));
    if (pool.isEmpty) {
      return AssistantReply(
        text: budget != null
            ? "I couldn't find something that fits ${budget.round()} rupees${people > 1 ? ' for $people people' : ''}. Want me to try a slightly higher budget?"
            : "I couldn't find a match for that. Try a cuisine, a budget or a mood, e.g. \"spicy veg under 300\".",
        suggestions: const ['Surprise me with something popular', 'Something sweet under ₹200', 'Healthy lunch'],
      );
    }

    // Keep to one restaurant (single-restaurant cart): the best one's top dishes.
    final best = pool.first.restaurant;
    final fromBest = pool.where((m) => m.restaurant.id == best.id).toList();
    final picks = <AssistantPick>[];
    var spent = 0.0;
    for (final m in fromBest) {
      if (picks.length >= (people > 2 ? 3 : 2)) break;
      final add = m.food.price * people;
      if (budget != null && spent + add > budget) continue;
      spent += add;
      picks.add(AssistantPick(
        food: m.food,
        qty: people,
        reason: [
          if (favourites.containsKey(m.food.id)) 'one of your favourites' else if (m.food.isPopular) 'bestseller',
          'rated ${m.food.rating.toStringAsFixed(1)}',
          if (m.food.isVeg) 'veg',
        ].join(' · '),
      ));
    }
    final parts = <String>[
      if (spicy) 'spicy',
      if (veg) 'veg',
      if (healthy) 'light',
      if (sweet) 'sweet',
    ];
    return AssistantReply(
      text: 'From ${best.name} (${best.etaLabel}): ${parts.isEmpty ? 'top picks' : '${parts.join(', ')} picks'}'
          '${people > 1 ? ' for $people' : ''}${budget != null ? ', about ₹${spent.round()} in total' : ''}.',
      picks: picks,
      suggestions: [
        if (budget == null) 'Keep it under ₹300',
        if (!veg) 'Make it vegetarian',
        'Add a dessert',
      ],
    );
  }
}
