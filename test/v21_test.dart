import 'package:flutter_test/flutter_test.dart';
import 'package:food_delivery_app/core/assistant.dart';
import 'package:food_delivery_app/core/batching.dart';
import 'package:food_delivery_app/core/config.dart';
import 'package:food_delivery_app/core/nutrition.dart';
import 'package:food_delivery_app/core/taste.dart';
import 'package:food_delivery_app/data/demo_repository.dart';
import 'package:food_delivery_app/data/models.dart';
import 'package:food_delivery_app/data/seed_data.dart';
import 'package:food_delivery_app/features/customer/reorder.dart';
import 'package:food_delivery_app/state/cart.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// An order from [base] with a new id, pins and status.
FoodOrder job(
  FoodOrder base,
  String id, {
  bool eco = true,
  String status = 'ready',
  required double rLat,
  required double rLng,
  required double dLat,
  required double dLng,
  String? riderId,
}) {
  final m = base.toMap();
  return FoodOrder.fromMap(id, {
    ...m,
    'eco': eco,
    'status': status,
    'riderId': riderId,
    'restaurantLat': rLat,
    'restaurantLng': rLng,
    'address': {...(m['address'] as Map<String, dynamic>), 'lat': dLat, 'lng': dLng},
  });
}

void main() {
  final now = DateTime(2026, 11, 25, 9, 0); // a Wednesday morning
  final history = seedHistory(now: now);
  final base = history.first;

  group('Batching', () {
    // Two restaurants 600 m apart, customers 3 km away in the same direction.
    final a = job(base, 'A', rLat: 12.9716, rLng: 77.5946, dLat: 12.9990, dLng: 77.5946, status: 'accepted', riderId: 'r1');
    final b = job(base, 'B', rLat: 12.9770, rLng: 77.5946, dLat: 13.0010, dLng: 77.5980);

    test('an eco order on the way joins an eco trip', () {
      final fit = Batching.fit([a], b);
      expect(fit.ok, isTrue);
      expect(fit.extraKm, lessThan(Batching.maxExtraKm));
      expect(fit.extraMinutes, greaterThan(0));
    });

    test('standard orders never share a trip', () {
      expect(Batching.fit([a], job(base, 'C', eco: false, rLat: 12.9770, rLng: 77.5946, dLat: 13.0010, dLng: 77.5980)).ok, isFalse);
      final standardTrip = job(base, 'A2', eco: false, rLat: 12.9716, rLng: 77.5946, dLat: 12.9990, dLng: 77.5946);
      expect(Batching.fit([standardTrip], b).ok, isFalse);
    });

    test('far restaurants, opposite directions and full trips are refused', () {
      final farPickup = job(base, 'D', rLat: 13.0300, rLng: 77.5946, dLat: 13.0400, dLng: 77.5946);
      expect(Batching.fit([a], farPickup).reason, contains('too far'));
      final otherWay = job(base, 'E', rLat: 12.9720, rLng: 77.5950, dLat: 12.9300, dLng: 77.5950);
      expect(Batching.fit([a], otherWay).ok, isFalse);
      final b2 = job(base, 'F', rLat: 12.9740, rLng: 77.5946, dLat: 13.0000, dLng: 77.5960);
      final b3 = job(base, 'G', rLat: 12.9750, rLng: 77.5946, dLat: 13.0005, dLng: 77.5970);
      expect(Batching.fit([a, b, b2], b3).ok, isFalse);
    });

    test('no new orders once the rider has left with food', () {
      final left = job(base, 'A', status: 'pickedUp', rLat: 12.9716, rLng: 77.5946, dLat: 12.9990, dLng: 77.5946);
      expect(Batching.fit([left], b).ok, isFalse);
    });

    test('the plan picks up everything first, then drops nearest-first', () {
      final plan = Batching.plan([a, b]);
      expect([for (final s in plan) s.pickup], [true, true, false, false]);
      expect(plan[2].order.id, 'A'); // A's customer is closer to the restaurants
    });
  });

  group('Taste profile', () {
    test('learns the usual breakfast and dinner', () {
      final taste = TasteProfile.from(history, 'u_customer', now: now);
      expect(taste.orderCount, history.length);
      final breakfast = taste.usualFor(DateTime(2026, 11, 25, 8, 30))!;
      expect(breakfast.order.restaurantId, 'r_dosa');
      expect(breakfast.times, greaterThanOrEqualTo(2));
      expect(taste.usualFor(DateTime(2026, 11, 25, 20, 30))!.order.restaurantId, 'r_spice');
      expect(taste.favourites.first.foodId, anyOf('f_dosa_1', 'f_dosa_6'));
    });

    test('someone else sees nothing', () {
      expect(TasteProfile.from(history, 'someone_else', now: now).isEmpty, isTrue);
    });
  });

  group('Nutrition', () {
    test('adds up this week\'s meals', () {
      final week = Nutrition.week(history, 'u_customer', now: now);
      expect(week.start, DateTime(2026, 11, 23)); // Monday
      // Mon 23 (dinner biryani), Tue... only orders from Monday on count.
      final inWeek = history.where((o) => !o.createdAt.isBefore(DateTime(2026, 11, 23))).length;
      expect(week.mealCount, inWeek);
      expect(week.calories, greaterThan(0));
      expect(week.protein, greaterThan(0));
      expect(week.mealsOver(100), week.mealCount);
      expect(week.mealsOver(0), 0);
    });
  });

  group('Allergies', () {
    final foods = seedFoods();
    FoodItem food(String id) => foods.firstWhere((f) => f.id == id);

    test('dish descriptions reveal common allergens', () {
      expect(allergensIn(food('f_spice_4'), ['dairy']).map((a) => a.id), ['dairy']); // dal makhani: butter, cream
      expect(allergensIn(food('f_dosa_5'), ['nuts']).map((a) => a.id), ['nuts']); // kesari: cashews
      expect(allergensIn(food('f_dosa_1'), ['nuts', 'seafood']), isEmpty);
    });

    test('QuickBite AI never suggests what you avoid, and knows "my usual"', () async {
      final restaurants = {for (final r in seedRestaurants()) r.id: r};
      final menu = [for (final f in foods) MenuEntry(food: f, restaurant: restaurants[f.restaurantId]!)];
      final user = seedUsers().first.copyWith(allergies: ['dairy']);
      final memory = AssistantMemory(user: user, taste: TasteProfile.from(history, user.id, now: now), now: now);
      final reply = await FoodAssistant.ask(message: 'something creamy north indian', history: const [], menu: menu, memory: memory);
      for (final p in reply.picks) {
        expect(allergensIn(p.food, ['dairy']), isEmpty, reason: p.food.name);
      }
      // Filter coffee has milk, so with a dairy allergy only the dosa is offered.
      final usual = await FoodAssistant.ask(message: 'my usual please', history: const [], menu: menu, memory: memory);
      expect(usual.picks.map((p) => p.food.id).toSet(), {'f_dosa_1'});
      final noAllergy = AssistantMemory(user: user.copyWith(allergies: []), taste: memory.taste, now: now);
      final full = await FoodAssistant.ask(message: 'my usual please', history: const [], menu: menu, memory: noAllergy);
      expect(full.picks.map((p) => p.food.id).toSet(), {'f_dosa_1', 'f_dosa_6'});
      final malayalam = await FoodAssistant.ask(message: 'എന്റെ പതിവ് ഓർഡർ', history: const [], menu: menu, memory: memory);
      expect(malayalam.picks, isNotEmpty);
    });
  });

  group('Eco delivery checkout', () {
    test('cheaper fee, a few more minutes, nutrition copied to the order', () {
      final r = seedRestaurants().firstWhere((r) => r.id == 'r_spice');
      final biryani = seedFoods().firstWhere((f) => f.id == 'f_spice_1');
      final cart = CartController()..add(biryani, r, qty: 2);
      final user = seedUsers().first;
      final standard = cart.buildOrder(user, user.addresses.first, tripKm: 3);
      cart.setEco(true);
      expect(cart.deliveryFee, r.deliveryFee - AppConfig.ecoSaving);
      final eco = cart.buildOrder(user, user.addresses.first, tripKm: 3);
      expect(eco.eco, isTrue);
      expect(eco.travelMinutes, standard.travelMinutes + AppConfig.ecoExtraMinutes);
      expect(eco.lines.first.calories, biryani.calories);
      expect(eco.lines.first.protein, biryani.protein);
      expect(cart.calories, biryani.calories * 2);
      final round = FoodOrder.fromMap(eco.id, eco.toMap());
      expect(round.eco, isTrue);
      expect(round.lines.first.protein, biryani.protein);
    });
  });

  group('WhatsApp cart links', () {
    test('parses and rejects', () {
      final link = parseCartLink('r_dosa:f_dosa_1x2,f_dosa_6x1')!;
      expect(link.restaurantId, 'r_dosa');
      expect(link.items, {'f_dosa_1': 2, 'f_dosa_6': 1});
      expect(parseCartLink('nonsense'), isNull);
      expect(parseCartLink('r_dosa:'), isNull);
      expect(parseCartLink('r/../x:f_1x1'), isNull);
    });
  });

  group('Demo backend', () {
    test('a rider can take two eco orders on one trip, but not a standard one', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = DemoRepository(await SharedPreferences.getInstance());
      await repo.init();
      repo.simulateFulfilment = false;
      final rider = seedUsers().firstWhere((u) => u.role == UserRole.rider);
      Future<String> place(String id, {required bool eco, required double rLat, required double dLat}) =>
          repo.placeOrder(job(base, id, eco: eco, status: 'placed', rLat: rLat, rLng: 77.5946, dLat: dLat, dLng: 77.5946));
      final first = await place('QBT1', eco: true, rLat: 12.9716, dLat: 12.9990);
      final second = await place('QBT2', eco: true, rLat: 12.9740, dLat: 13.0000);
      final standard = await place('QBT3', eco: false, rLat: 12.9730, dLat: 12.9995);
      for (final id in [first, second, standard]) {
        await repo.updateOrderStatus(id, OrderStatus.accepted);
      }
      await repo.acceptJob(first, rider);
      await repo.acceptJob(second, rider);
      expect(() => repo.acceptJob(standard, rider), throwsA(isA<Exception>()));
      final mine = await repo.watchRiderOrders(rider.id).first;
      expect(mine.where((o) => o.status.isActive).length, 2);
      // History was seeded for the demo customer.
      final orders = await repo.watchCustomerOrders('u_customer').first;
      expect(orders.where((o) => o.id.startsWith('QBH')), isNotEmpty);
      await repo.dispose();
    });
  });
}
