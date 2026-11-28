import 'package:flutter_test/flutter_test.dart';
import 'package:food_delivery_app/core/format.dart';
import 'package:food_delivery_app/core/location.dart';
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

  group('maps and location', () {
    test('every sample restaurant and demo address has a map pin', () {
      expect(seedRestaurants().every((r) => r.hasPin), isTrue);
      expect(seedUsers().expand((u) => u.addresses).every((a) => a.hasPin), isTrue);
    });

    test('address pin survives a save/load round trip', () {
      const a = Address(id: 'a1', label: 'Home', line1: 'Flat 2', line2: 'MG Road', latitude: 12.97, longitude: 77.61);
      final back = Address.fromMap(a.toMap());
      expect(back.latitude, 12.97);
      expect(back.longitude, 77.61);
      expect(Address.fromMap(const Address(id: 'a2', label: 'Work', line1: 'x').toMap()).hasPin, isFalse);
    });

    test('orders carry both ends of the route', () {
      final cart = CartController()..add(biryani, restaurant);
      final user = seedUsers().firstWhere((u) => u.role == UserRole.customer);
      final order = cart.buildOrder(user, user.addresses.first);
      final back = FoodOrder.fromMap(order.id, order.toMap());
      expect(back.hasRoutePins, isTrue);
      expect(back.restaurantLat, restaurant.latitude);
      expect(back.address.longitude, user.addresses.first.longitude);
    });

    test('reverse-geocoded address splits into building and area lines', () {
      final parsed = LocationService.parseNominatim({
        'display_name': 'ignored',
        'address': {
          'house_number': '42',
          'building': 'Lakeview Apartments',
          'road': 'MG Road',
          'neighbourhood': 'Shanthala Nagar',
          'suburb': 'Ashok Nagar',
          'city': 'Bengaluru',
          'postcode': '560001',
        },
      });
      expect(parsed!.line1, '42, Lakeview Apartments');
      expect(parsed.line2, 'MG Road, Shanthala Nagar, Ashok Nagar, Bengaluru 560001');
    });

    test('reverse geocoding falls back to the display name', () {
      final parsed = LocationService.parseNominatim({'display_name': 'Somewhere, India'});
      expect(parsed!.line2, 'Somewhere, India');
      expect(LocationService.parseNominatim({}), isNull);
    });
  });
}
