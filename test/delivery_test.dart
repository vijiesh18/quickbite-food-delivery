import 'package:flutter_test/flutter_test.dart';
import 'package:food_delivery_app/core/geo.dart';
import 'package:food_delivery_app/data/demo_repository.dart';
import 'package:food_delivery_app/data/models.dart';
import 'package:food_delivery_app/data/seed_data.dart';
import 'package:food_delivery_app/data/trip.dart';
import 'package:food_delivery_app/state/cart.dart';
import 'package:food_delivery_app/state/catalog.dart';
import 'package:food_delivery_app/state/rider_tracker.dart';
import 'package:food_delivery_app/state/session.dart';
import 'package:shared_preferences/shared_preferences.dart';

const bengaluru = (lat: 12.9760, lng: 77.6155); // demo "Home"
const trivandrum = (lat: 8.5241, lng: 76.9366); // ~500 km away

FoodOrder _order({
  OrderStatus status = OrderStatus.pickedUp,
  double progress = 0,
  GeoPoint? rider,
  Duration riderAge = const Duration(seconds: 5),
}) {
  final r = seedRestaurants().firstWhere((r) => r.id == 'r_spice');
  final customer = seedUsers().first;
  final cart = CartController()..add(seedFoods().firstWhere((f) => f.restaurantId == r.id), r);
  final o = cart.buildOrder(customer, customer.addresses.first);
  return FoodOrder.fromMap(o.id, {
    ...o.toMap(),
    'status': status.name,
    'riderId': 'u_rider',
    'riderName': 'Ravi',
    'riderProgress': progress,
    if (rider != null) 'riderLat': rider.lat,
    if (rider != null) 'riderLng': rider.lng,
    if (rider != null) 'riderLocAt': DateTime.now().subtract(riderAge).millisecondsSinceEpoch,
  });
}

void main() {
  group('distance maths', () {
    test('great-circle distance', () {
      expect(Geo.meters(bengaluru, bengaluru), 0);
      final km = Geo.meters(bengaluru, trivandrum) / 1000;
      expect(km, inInclusiveRange(480, 530));
    });

    test('projection onto a route', () {
      const a = (lat: 12.0, lng: 77.0), b = (lat: 12.0, lng: 77.02); // ~2.2 km east-west
      final mid = (lat: 12.0009, lng: 77.01); // ~100 m north of the middle
      final p = Geo.project([a, b], mid);
      expect(p.alongMeters / Geo.length([a, b]), closeTo(0.5, 0.01));
      expect(p.offRouteMeters, closeTo(100, 5));
      expect(pointAlong([a, b], 0.5).lng, closeTo(77.01, 1e-6));
    });

    test('delivery time grows with distance', () {
      expect(DeliveryModel.travelMinutes(1), lessThan(DeliveryModel.travelMinutes(5)));
      expect(DeliveryModel.rideMinutes(10), 30); // 20 km/h
    });
  });

  group('restaurants and delivery range', () {
    final spice = seedRestaurants().firstWhere((r) => r.id == 'r_spice');

    test('nearby: distance and time come from the address', () {
      final r = spice.deliveringTo(bengaluru);
      expect(r.tooFar, isFalse);
      expect(r.canOrder, isTrue);
      expect(r.distanceKm, closeTo(DeliveryModel.roadKm(spice.pin!, bengaluru), 0.06));
      expect(r.deliveryMinutes, spice.prep + DeliveryModel.travelMinutes(DeliveryModel.roadKm(spice.pin!, bengaluru)));
    });

    test('hundreds of km away: out of range, cannot order', () {
      final r = spice.deliveringTo(trivandrum);
      expect(r.tooFar, isTrue);
      expect(r.canOrder, isFalse);
      expect(r.distanceKm, greaterThan(500));
    });

    test('order delivery time is worked out from the trip distance', () {
      final customer = seedUsers().first;
      final cart = CartController()..add(seedFoods().firstWhere((f) => f.restaurantId == spice.id), spice);
      final o = cart.buildOrder(customer, customer.addresses.first, tripKm: 6);
      expect(o.distanceKm, 6);
      expect(o.travelMinutes, DeliveryModel.travelMinutes(6));
      expect(FoodOrder.fromMap(o.id, o.toMap()).distanceKm, 6);
    });
  });

  group('trip and ETA', () {
    test('simulated ride: ETA and remaining distance follow progress', () {
      final start = _order(progress: 0);
      final half = _order(progress: 0.5);
      final s = tripOf(half);
      expect(s.live, isFalse);
      expect(s.remainingMeters, closeTo(s.totalMeters / 2, 1));
      expect(etaMinutes(half), lessThan(etaMinutes(start)));
      expect(etaMinutes(half), minutesLeft(s.remainingMeters));
    });

    test('live GPS: rider shown where the phone is', () {
      final o = _order(rider: bengaluru); // right at the customer's door
      final s = tripOf(o);
      expect(s.live, isTrue);
      expect(s.rider, bengaluru);
      expect(s.arrived, isTrue);
      expect(etaMinutes(o), 1);
    });

    test('stale GPS is not shown as live', () {
      final o = _order(rider: bengaluru, riderAge: const Duration(minutes: 5));
      expect(o.hasLiveRider, isFalse);
      expect(tripOf(o).live, isFalse);
    });

    test('before pickup: distance from rider to the restaurant', () {
      final o = _order(status: OrderStatus.ready, rider: bengaluru);
      final s = tripOf(o);
      expect(s.toPickupMeters, greaterThan(1000));
      expect(etaMinutes(o), greaterThan(DeliveryModel.travelMinutes(s.totalMeters / 1000)));
    });

    test('rider progress from GPS: 1 at the door, partway on the way', () {
      final o = _order();
      expect(RiderTracker.progressAt(o, o.dropPin!), 1);
      final mid = (lat: (o.restaurantLat! + o.dropPin!.lat) / 2, lng: (o.restaurantLng! + o.dropPin!.lng) / 2);
      expect(RiderTracker.progressAt(o, mid), closeTo(0.5, 0.05));
      expect(RiderTracker.progressAt(o, o.restaurantPin!), 0);
    });

    test('rider GPS fields survive a save/load round trip', () {
      final o = _order(rider: (lat: 12.95, lng: 77.6));
      final back = FoodOrder.fromMap(o.id, o.toMap());
      expect(back.riderLat, 12.95);
      expect(back.riderLng, 77.6);
      expect(back.riderLocAtMs, o.riderLocAtMs);
    });
  });

  group('demo area follows the customer', () {
    late DemoRepository repo;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      repo = DemoRepository(await SharedPreferences.getInstance())
        ..nearestRoad = ((p) async => (point: p, meters: 5.0))
        ..reverseGeocode = ((lat, lng) async => (line1: '', line2: 'Test Street, Thiruvananthapuram'))
        ..geocodeGap = Duration.zero;
      await repo.init();
    });

    tearDown(() => repo.dispose());

    Future<List<Restaurant>> restaurants() => repo.watchRestaurants().first;

    test('sample restaurants move near a far-away customer, then back', () async {
      await repo.prepareDeliveryArea(trivandrum);
      final moved = await restaurants();
      for (final r in moved) {
        expect(DeliveryModel.roadKm(r.pin!, trivandrum), lessThan(DeliveryModel.maxDeliveryKm), reason: r.name);
        expect(r.address, 'Test Street, Thiruvananthapuram');
      }

      await repo.prepareDeliveryArea(bengaluru);
      final back = await restaurants();
      final seeds = {for (final s in seedRestaurants()) s.id: s};
      for (final r in back) {
        expect(r.pin, seeds[r.id]!.pin);
        expect(r.address, seeds[r.id]!.address);
      }
    });

    test('a pickup point the partner pinned is never moved', () async {
      const shop = (lat: 8.5070, lng: 76.9450);
      await repo.updateRestaurantLocation('r_spice', shop, 'Thekkumood, Thiruvananthapuram');
      await repo.prepareDeliveryArea(bengaluru);
      await repo.prepareDeliveryArea(trivandrum);
      final spice = (await restaurants()).firstWhere((r) => r.id == 'r_spice');
      expect(spice.pin, shop);
      expect(spice.address, 'Thekkumood, Thiruvananthapuram');
    });

    test('catalog measures from the selected address', () async {
      final prefs = await SharedPreferences.getInstance();
      final session = Session(repo, prefs);
      final catalog = Catalog(repo, session: session);
      await repo.signIn('customer@demo.app', 'x');
      await pumpEventQueue();
      expect(catalog.deliveryPoint, bengaluru);
      expect(catalog.inRange.length, seedRestaurants().length);

      await session.saveAddress(const Address(
        id: 'a_tvm',
        label: 'Trivandrum',
        line1: 'Flat 1',
        latitude: 8.5241,
        longitude: 76.9366,
      ));
      await pumpEventQueue();
      expect(catalog.deliveryPoint, trivandrum);
      // The demo moved its restaurants, so everything delivers here too.
      expect(catalog.inRange.length, seedRestaurants().length);
      expect(catalog.restaurants.every((r) => r.distanceKm < DeliveryModel.maxDeliveryKm), isTrue);

      catalog.dispose();
      session.dispose();
    });
  });
}
