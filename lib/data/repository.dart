import 'dart:math' as math;

import '../core/geo.dart';
import 'models.dart';

/// A user-facing error. [message] is safe to show in the UI.
class AppException implements Exception {
  const AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Everything the app needs from a backend. Two implementations exist:
///  * [DemoRepository]: on-device data, works with zero setup.
///  * [FirebaseRepository]: Firebase Auth + Cloud Firestore, real-time across devices.
abstract class AppRepository {
  bool get isDemo;
  String get backendLabel;

  Future<void> init();

  /// Releases timers and streams when the app switches to another backend.
  Future<void> dispose() async {}

  // ---- Auth & profile -----------------------------------------------------
  Stream<AppUser?> authChanges();
  Future<void> signIn(String email, String password);
  Future<void> signUp({
    required String name,
    required String email,
    required String phone,
    required String password,
    required UserRole role,
  });
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
  Future<void> saveProfile(AppUser user);

  // ---- Catalog --------------------------------------------------------------
  Stream<List<Restaurant>> watchRestaurants();
  Stream<List<FoodItem>> watchFoods();
  Future<void> saveFood(FoodItem food);
  Future<void> deleteFood(String foodId);
  Future<void> setRestaurantOpen(String restaurantId, bool open);
  Future<void> createRestaurant(AppUser owner, Restaurant restaurant);
  Future<void> claimRestaurant(AppUser owner, Restaurant restaurant);

  /// Moves a restaurant's pickup point (and its address text).
  Future<void> updateRestaurantLocation(String restaurantId, GeoPoint pin, String address);

  /// Called when the customer picks a delivery point. Demo mode uses it to
  /// place the sample restaurants near the customer; real backends ignore it.
  Future<void> prepareDeliveryArea(GeoPoint point) async {}

  /// Writes the sample restaurants & dishes (Firebase only; demo is pre-seeded).
  Future<void> loadSampleCatalog();

  // ---- Orders -----------------------------------------------------------------
  Future<String> placeOrder(FoodOrder order);
  Stream<FoodOrder?> watchOrder(String id);
  Stream<List<FoodOrder>> watchCustomerOrders(String customerId);
  Stream<List<FoodOrder>> watchRestaurantOrders(AppUser owner);
  Stream<List<FoodOrder>> watchAvailableJobs();
  Stream<List<FoodOrder>> watchRiderOrders(String riderId);
  Future<void> updateOrderStatus(String orderId, OrderStatus status);
  Future<void> acceptJob(String orderId, AppUser rider);
  Future<void> updateRiderProgress(String orderId, double progress);

  /// Publishes the rider's GPS position (and, after pickup, trip progress).
  Future<void> updateRiderLocation(String orderId, GeoPoint at, {double? heading, double? progress});
  Future<void> rateOrder(String orderId, int rating);

  /// Marks a delivery done once the rider has the customer's code ('otp') or,
  /// if nobody answered, a photo of where the order was left ('photo').
  /// Restaurants confirm a pickup with the customer's code ('code').
  Future<void> completeHandover(String orderId, {required String handover, String? photo});

  // ---- Delivery chat ----------------------------------------------------------
  Stream<List<ChatMessage>> watchMessages(String orderId);
  Future<void> sendMessage(String orderId, ChatMessage message);

  // ---- Rider demand map -------------------------------------------------------
  /// Orders placed in the last few hours, for the riders' demand map.
  Stream<List<FoodOrder>> watchRecentOrders();

  // ---- Group orders -----------------------------------------------------------
  Future<GroupCart> createGroup(AppUser host, Restaurant restaurant);
  Stream<GroupCart?> watchGroup(String code);
  Future<void> joinGroup(String code, AppUser user);
  Future<void> setGroupItem(String code, AppUser user, FoodItem food, int qty);
  Future<void> setGroupDetails(String code, {String? hostUpi, GroupStatus? status});
  Future<void> markGroupPaid(String code, String uid, bool paid);

  /// Places the host's order for the whole group and closes the cart.
  Future<String> placeGroupOrder(String code, FoodOrder order);

  // ---- Surplus food deals -----------------------------------------------------
  Stream<List<SurplusDeal>> watchDeals();
  Future<void> saveDeal(SurplusDeal deal);
  Future<void> deleteDeal(String dealId);

  /// Takes one portion of [dealId] and places the pickup [order] for it.
  Future<String> reserveDeal(String dealId, FoodOrder order);

  // ---- Demo-only knobs (no-ops for real backends) -------------------------
  bool get simulateFulfilment => false;
  set simulateFulfilment(bool value) {}
  Future<void> resetDemoData() async {}
}

/// Generates short, human-friendly order ids like `QB482913`.
String newOrderId() => 'QB${100000 + _rand.nextInt(900000)}';

final _rand = math.Random();

int nowMs() => DateTime.now().millisecondsSinceEpoch;

List<FoodOrder> newestFirst(Iterable<FoodOrder> orders) =>
    orders.toList()..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));

const jobStatuses = {OrderStatus.accepted, OrderStatus.preparing, OrderStatus.ready};

/// Short, easy-to-type group codes like `K7QM2D`.
String newGroupCode() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return List.generate(6, (_) => chars[_rand.nextInt(chars.length)]).join();
}

/// How far (0–1) a simulated rider moves along the route each second: longer
/// trips take longer, so the demo feels like the distance it shows.
double simulatedTripStep(FoodOrder o) => (1 / (o.tripKm * 9 + 12)).clamp(0.015, 0.06).toDouble();
