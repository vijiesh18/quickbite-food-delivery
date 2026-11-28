import 'package:flutter_test/flutter_test.dart';
import 'package:food_delivery_app/core/assistant.dart';
import 'package:food_delivery_app/data/demo_repository.dart';
import 'package:food_delivery_app/data/models.dart';
import 'package:food_delivery_app/data/repository.dart';
import 'package:food_delivery_app/data/seed_data.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final restaurants = {for (final r in seedRestaurants()) r.id: r};
  final menu = [
    for (final f in seedFoods()) MenuEntry(food: f, restaurant: restaurants[f.restaurantId]!),
  ];

  group('split bill', () {
    test('shares fees equally and taxes by what each person ate', () {
      final s = splitBill(
        members: {'a': 'Asha', 'b': 'Ben', 'c': 'Cara'},
        subtotals: {'a': 200, 'b': 100, 'c': 0},
        deliveryFee: 30,
        platformFee: 6,
        taxes: 15,
        discount: 0,
      );
      expect(s.map((x) => x.uid), ['a', 'b']); // Cara ordered nothing
      expect(s[0].amount, 200 + 18 + 10);
      expect(s[1].amount, 100 + 18 + 5);
      expect(s.fold<double>(0, (t, x) => t + x.amount), 300 + 36 + 15);
    });

    test('group cart tracks each person\'s dishes', () {
      final f = seedFoods().first;
      const a = AppUser(id: 'a', name: 'Asha K', email: 'a@x');
      var g = const GroupCart(code: 'ABC123', hostId: 'a', hostName: 'Asha', restaurantId: 'r', restaurantName: 'R', createdAtMs: 0);
      g = g.withItem(a, f, 2);
      expect(g.qtyOf('a', f.id), 2);
      expect(g.subtotalOf('a'), f.price * 2);
      g = g.withItem(a, f, 0);
      expect(g.items, isEmpty);
      expect(GroupCart.fromMap('ABC123', g.withItem(a, f, 1).toMap()).items.single.userName, 'Asha');
    });
  });

  group('on-device assistant', () {
    test('respects veg and budget, and keeps to one restaurant', () {
      final r = FoodAssistant.localMatch('spicy veg dinner under 300', menu);
      expect(r.picks, isNotEmpty);
      expect(r.picks.every((p) => p.food.isVeg), isTrue);
      expect(r.picks.fold<double>(0, (s, p) => s + p.food.price * p.qty), lessThanOrEqualTo(300));
      expect(r.picks.map((p) => p.food.restaurantId).toSet().length, 1);
    });

    test('understands people count and Malayalam', () {
      final two = FoodAssistant.localMatch('biryani for two', menu);
      expect(two.picks.first.qty, 2);
      expect(two.picks.first.food.category, 'biryani');
      final ml = FoodAssistant.localMatch('ബിരിയാണി വേണം', menu);
      expect(ml.picks.first.food.category, 'biryani');
    });

    test('says so when nothing fits', () {
      final r = FoodAssistant.localMatch('sushi under 50', menu);
      expect(r.picks, isEmpty);
      expect(r.suggestions, isNotEmpty);
    });
  });

  group('orders', () {
    test('pickup, handover and group fields survive a round trip', () {
      final f = seedFoods().first;
      final o = FoodOrder(
        id: 'QB1',
        customerId: 'a',
        customerName: 'A',
        customerPhone: '',
        restaurantId: 'r_spice',
        restaurantName: 'Spice Route',
        restaurantEmoji: '🍛',
        restaurantColor: 0,
        restaurantAddress: '',
        lines: [OrderLine(foodId: f.id, name: f.name, emoji: f.emoji, color: f.color, price: f.price, qty: 1, isVeg: f.isVeg)],
        subtotal: f.price,
        deliveryFee: 0,
        platformFee: 0,
        taxes: 0,
        discount: 0,
        total: f.price,
        address: const Address(id: 'x', label: 'Home', line1: '1'),
        payment: PaymentMethod.cod,
        status: OrderStatus.ready,
        createdAtMs: 0,
        statusTimes: const {},
        fulfilment: Fulfilment.pickup,
        handoverCode: '4821',
        groupId: 'ABC123',
        splits: const [OrderSplit(uid: 'a', name: 'A', amount: 10)],
        memberIds: const ['a', 'b'],
        dealId: 'd1',
      );
      final back = FoodOrder.fromMap(o.id, o.toMap());
      expect(back.isPickup, isTrue);
      expect(back.handoverCode, '4821');
      expect(back.splits.single.amount, 10);
      expect(back.memberIds, ['a', 'b']);
      expect(back.timeline.contains(OrderStatus.pickedUp), isFalse);
      expect(back.labelOf(OrderStatus.delivered), 'Collected');
    });
  });

  group('demo backend', () {
    late DemoRepository repo;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repo = DemoRepository(await SharedPreferences.getInstance());
      await repo.init();
    });
    tearDown(() => repo.dispose());

    test('reserving a surplus deal takes one portion and places a pickup order', () async {
      final deal = (await repo.watchDeals().first).first;
      await repo.signIn('customer@demo.app', 'x');
      final user = seedUsers().first;
      final order = FoodOrder(
        id: 'QB2',
        customerId: user.id,
        customerName: user.name,
        customerPhone: '',
        restaurantId: deal.restaurantId,
        restaurantName: deal.restaurantName,
        restaurantEmoji: deal.restaurantEmoji,
        restaurantColor: deal.color,
        restaurantAddress: deal.address,
        lines: const [],
        subtotal: deal.price,
        deliveryFee: 0,
        platformFee: 0,
        taxes: 0,
        discount: 0,
        total: deal.price,
        address: user.addresses.first,
        payment: PaymentMethod.cod,
        status: OrderStatus.placed,
        createdAtMs: nowMs(),
        statusTimes: {OrderStatus.placed.name: nowMs()},
        fulfilment: Fulfilment.pickup,
        dealId: deal.id,
      );
      await repo.reserveDeal(deal.id, order);
      final after = (await repo.watchDeals().first).firstWhere((d) => d.id == deal.id);
      expect(after.qtyLeft, deal.qtyLeft - 1);
      final jobs = await repo.watchAvailableJobs().first;
      expect(jobs.any((j) => j.isPickup), isFalse); // riders never see pickups
    });

    test('chat messages are stored per order', () async {
      await repo.sendMessage('QB9', const ChatMessage(id: '', fromId: 'u', fromRole: UserRole.customer, text: 'Hi', atMs: 0));
      final msgs = await repo.watchMessages('QB9').first;
      expect(msgs.single.text, 'Hi');
    });
  });
}
