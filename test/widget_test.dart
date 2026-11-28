import 'package:flutter_test/flutter_test.dart';
import 'package:food_delivery_app/core/format.dart';
import 'package:food_delivery_app/data/models.dart';
import 'package:food_delivery_app/data/seed_data.dart';
import 'package:food_delivery_app/state/cart.dart';

void main() {
  final restaurant = seedRestaurants().firstWhere((r) => r.id == 'r_spice');
  final foods = seedFoods();
  final biryani = foods.firstWhere((f) => f.id == 'f_spice_1'); // ₹289
  final naan = foods.firstWhere((f) => f.id == 'f_spice_5'); // ₹59
  final burger = foods.firstWhere((f) => f.id == 'f_burger_1');

  group('money()', () {
    test('formats whole and fractional rupees with grouping', () {
      expect(money(49), '₹49');
      expect(money(1299), '₹1,299');
      expect(money(1234567.5), '₹1,234,567.50');
      expect(money(-75), '-₹75');
    });
  });

  group('CartController', () {
    test('computes a full bill', () {
      final cart = CartController()
        ..add(biryani, restaurant, qty: 2)
        ..add(naan, restaurant);
      expect(cart.count, 3);
      expect(cart.subtotal, 637);
      expect(cart.deliveryFee, 29);
      expect(cart.taxes, 31.85); // 5% of 637
      expect(cart.total, 637 + 29 + 5 + 31.85);
    });

    test('WELCOME50 caps at ₹100 and taxes apply after discount', () {
      final cart = CartController()..add(biryani, restaurant, qty: 2); // 578
      expect(cart.applyPromo('welcome50'), isNull);
      expect(cart.discount, 100);
      expect(cart.taxes, 23.9); // 5% of 478
    });

    test('rejects a promo below its minimum order and explains why', () {
      final cart = CartController()..add(naan, restaurant); // 59
      final error = cart.applyPromo('FLAT75');
      expect(error, contains('more'));
      expect(cart.promo, isNull);
    });

    test('FREEDEL waives the delivery fee', () {
      final cart = CartController()..add(biryani, restaurant);
      expect(cart.applyPromo('FREEDEL'), isNull);
      expect(cart.deliveryFee, 0);
      expect(cart.savings, 29);
    });

    test('drops a promo when the cart falls below its minimum', () {
      final cart = CartController()..add(biryani, restaurant, qty: 2);
      cart.applyPromo('FLAT75');
      expect(cart.promo?.code, 'FLAT75');
      cart.decrement(biryani.id); // 289 < 399
      expect(cart.promo, isNull);
    });

    test('only holds one restaurant at a time', () {
      final cart = CartController()..add(biryani, restaurant);
      expect(cart.fits(burger), isFalse);
      expect(cart.fits(naan), isTrue);
    });
  });

  group('FoodOrder', () {
    test('round-trips through a map', () {
      final cart = CartController()..add(biryani, restaurant, qty: 2);
      final user = seedUsers().first;
      final order = cart.buildOrder(user, user.addresses.first);
      final copy = FoodOrder.fromMap(order.id, order.toMap());
      expect(copy.total, order.total);
      expect(copy.lines.single.qty, 2);
      expect(copy.address.label, 'Home');
      expect(copy.status, OrderStatus.placed);
    });

    test('advancedTo stamps the status time', () {
      final user = seedUsers().first;
      final order = (CartController()..add(naan, restaurant)).buildOrder(user, user.addresses.first);
      final next = order.advancedTo(OrderStatus.delivered);
      expect(next.status, OrderStatus.delivered);
      expect(next.riderProgress, 1);
      expect(next.timeOf(OrderStatus.delivered), isNotNull);
    });
  });

  test('seed catalog is consistent', () {
    final ids = seedRestaurants().map((r) => r.id).toSet();
    expect(foods.every((f) => ids.contains(f.restaurantId)), isTrue);
    expect(foods.map((f) => f.id).toSet().length, foods.length);
  });
}
