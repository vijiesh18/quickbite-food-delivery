import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'repository.dart';
import 'seed_data.dart';

/// Fully working backend that keeps everything on this device.
///
/// All three roles share the same store, so you can place an order as a
/// customer, sign out, accept it as the restaurant, then deliver it as the
/// rider. With [simulateFulfilment] on, a built-in restaurant + rider move
/// every order along automatically so live tracking can be seen end to end.
class DemoRepository extends AppRepository {
  DemoRepository(this._prefs);

  final SharedPreferences _prefs;
  final _changes = StreamController<void>.broadcast();
  final _authChanges = StreamController<AppUser?>.broadcast();

  final Map<String, AppUser> _users = {};
  final List<Restaurant> _restaurants = [];
  final List<FoodItem> _foods = [];
  final List<FoodOrder> _orders = [];
  String? _sessionUid;
  Timer? _simTimer;

  static const _kState = 'qb_demo_state_v1';
  static const _kSession = 'qb_demo_session';
  static const _kSim = 'qb_demo_simulate';

  AppUser? get _me => _sessionUid == null ? null : _users[_sessionUid];

  @override
  bool get isDemo => true;

  @override
  String get backendLabel => 'Demo data (stored on this device)';

  @override
  Future<void> init() async {
    _load();
    _sessionUid = _prefs.getString(_kSession);
    if (_me == null) _sessionUid = null;
    _syncSimTimer();
  }

  @override
  Future<void> dispose() async {
    _simTimer?.cancel();
    _simTimer = null;
    await _changes.close();
    await _authChanges.close();
  }

  // ---------------------------------------------------------------------------
  // Persistence
  // ---------------------------------------------------------------------------
  void _load() {
    final raw = _prefs.getString(_kState);
    if (raw == null) {
      _seed();
      return;
    }
    try {
      final m = jsonDecode(raw) as Map<String, dynamic>;
      _users
        ..clear()
        ..addEntries((m['users'] as List).cast<Map>().map((e) {
          final map = Map<String, dynamic>.from(e);
          final id = map['id'] as String;
          return MapEntry(id, AppUser.fromMap(id, map));
        }));
      _restaurants
        ..clear()
        ..addAll((m['restaurants'] as List).cast<Map>().map((e) {
          final map = Map<String, dynamic>.from(e);
          return Restaurant.fromMap(map['id'] as String, map);
        }));
      _foods
        ..clear()
        ..addAll((m['foods'] as List).cast<Map>().map((e) {
          final map = Map<String, dynamic>.from(e);
          return FoodItem.fromMap(map['id'] as String, map);
        }));
      _orders
        ..clear()
        ..addAll((m['orders'] as List).cast<Map>().map((e) {
          final map = Map<String, dynamic>.from(e);
          return FoodOrder.fromMap(map['id'] as String, map);
        }));
      _addMissingPins();
    } catch (_) {
      _seed();
    }
  }

  /// Demo data saved by older versions has no map pins: copy them from the seed.
  void _addMissingPins() {
    var changed = false;
    final seededRestaurants = {for (final r in seedRestaurants()) r.id: r};
    for (var i = 0; i < _restaurants.length; i++) {
      final seed = seededRestaurants[_restaurants[i].id];
      if (!_restaurants[i].hasPin && seed != null && seed.hasPin) {
        _restaurants[i] = _restaurants[i].copyWith(latitude: seed.latitude, longitude: seed.longitude);
        changed = true;
      }
    }
    final seededAddresses = {
      for (final u in seedUsers())
        for (final a in u.addresses) a.id: a,
    };
    for (final u in _users.values.toList()) {
      var touched = false;
      final addresses = [
        for (final a in u.addresses)
          if (!a.hasPin && (seededAddresses[a.id]?.hasPin ?? false))
            (() {
              touched = true;
              final seed = seededAddresses[a.id]!;
              return a.withPin(seed.latitude!, seed.longitude!);
            })()
          else
            a,
      ];
      if (touched) {
        _users[u.id] = u.copyWith(addresses: addresses);
        changed = true;
      }
    }
    if (changed) _save();
  }

  void _seed() {
    _users
      ..clear()
      ..addEntries(seedUsers().map((u) => MapEntry(u.id, u)));
    _restaurants
      ..clear()
      ..addAll(seedRestaurants());
    _foods
      ..clear()
      ..addAll(seedFoods());
    _orders.clear();
    _save();
  }

  void _save() {
    _prefs.setString(
      _kState,
      jsonEncode({
        'users': _users.values.map((u) => {'id': u.id, ...u.toMap()}).toList(),
        'restaurants': _restaurants.map((r) => {'id': r.id, ...r.toMap()}).toList(),
        'foods': _foods.map((f) => {'id': f.id, ...f.toMap()}).toList(),
        'orders': _orders.map((o) => {'id': o.id, ...o.toMap()}).toList(),
      }),
    );
  }

  void _emit() {
    _save();
    _changes.add(null);
  }

  Stream<T> _watch<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  Future<void> _latency([int ms = 350]) => Future.delayed(Duration(milliseconds: ms));

  int _orderIndex(String id) {
    final i = _orders.indexWhere((o) => o.id == id);
    if (i < 0) throw const AppException('Order not found');
    return i;
  }

  // ---------------------------------------------------------------------------
  // Auth
  // ---------------------------------------------------------------------------
  @override
  Stream<AppUser?> authChanges() async* {
    yield _me;
    yield* _authChanges.stream;
  }

  void _setSession(AppUser? user) {
    _sessionUid = user?.id;
    if (user == null) {
      _prefs.remove(_kSession);
    } else {
      _prefs.setString(_kSession, user.id);
    }
    _authChanges.add(user);
  }

  @override
  Future<void> signIn(String email, String password) async {
    await _latency(500);
    final e = email.trim().toLowerCase();
    final user = _users.values.where((u) => u.email.toLowerCase() == e).firstOrNull;
    if (user == null) {
      throw const AppException('No account found for that email. Sign up, or try a demo account below.');
    }
    if (password.isEmpty) throw const AppException('Enter your password');
    _setSession(user);
  }

  @override
  Future<void> signUp({
    required String name,
    required String email,
    required String phone,
    required String password,
    required UserRole role,
  }) async {
    await _latency(600);
    final e = email.trim().toLowerCase();
    if (_users.values.any((u) => u.email.toLowerCase() == e)) {
      throw const AppException('An account with this email already exists. Try signing in.');
    }
    final user = AppUser(
      id: 'u_${nowMs()}',
      name: name.trim(),
      email: e,
      phone: phone.trim(),
      role: role,
    );
    _users[user.id] = user;
    _emit();
    _setSession(user);
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    await _latency();
  }

  @override
  Future<void> signOut() async {
    _setSession(null);
  }

  @override
  Future<void> saveProfile(AppUser user) async {
    _users[user.id] = user;
    _emit();
    if (user.id == _sessionUid) _authChanges.add(user);
  }

  // ---------------------------------------------------------------------------
  // Catalog
  // ---------------------------------------------------------------------------
  @override
  Stream<List<Restaurant>> watchRestaurants() => _watch(() => List.of(_restaurants));

  @override
  Stream<List<FoodItem>> watchFoods() => _watch(() => List.of(_foods));

  @override
  Future<void> saveFood(FoodItem food) async {
    final i = _foods.indexWhere((f) => f.id == food.id);
    if (i < 0) {
      _foods.add(food);
    } else {
      _foods[i] = food;
    }
    _emit();
  }

  @override
  Future<void> deleteFood(String foodId) async {
    _foods.removeWhere((f) => f.id == foodId);
    _emit();
  }

  @override
  Future<void> setRestaurantOpen(String restaurantId, bool open) async {
    final i = _restaurants.indexWhere((r) => r.id == restaurantId);
    if (i < 0) return;
    _restaurants[i] = _restaurants[i].copyWith(isOpen: open);
    _emit();
  }

  @override
  Future<void> createRestaurant(AppUser owner, Restaurant restaurant) async {
    await _latency();
    _restaurants.add(restaurant.copyWith(ownerId: owner.id));
    final updated = owner.copyWith(restaurantId: restaurant.id);
    _users[owner.id] = updated;
    _emit();
    _authChanges.add(updated);
  }

  @override
  Future<void> claimRestaurant(AppUser owner, Restaurant restaurant) async {
    await _latency();
    final i = _restaurants.indexWhere((r) => r.id == restaurant.id);
    if (i < 0) throw const AppException('Restaurant not found');
    if (_restaurants[i].ownerId != null) {
      throw const AppException('This restaurant has already been claimed');
    }
    _restaurants[i] = _restaurants[i].copyWith(ownerId: owner.id);
    final updated = owner.copyWith(restaurantId: restaurant.id);
    _users[owner.id] = updated;
    _emit();
    _authChanges.add(updated);
  }

  @override
  Future<void> loadSampleCatalog() async {}

  // ---------------------------------------------------------------------------
  // Orders
  // ---------------------------------------------------------------------------
  @override
  Future<String> placeOrder(FoodOrder order) async {
    await _latency(700);
    var id = order.id;
    while (_orders.any((o) => o.id == id)) {
      id = newOrderId();
    }
    final r = _restaurants.where((r) => r.id == order.restaurantId).firstOrNull;
    final stored = FoodOrder.fromMap(id, {
      ...order.toMap(),
      'restaurantOwnerId': r?.ownerId,
    });
    _orders.add(stored);
    _emit();
    return id;
  }

  @override
  Stream<FoodOrder?> watchOrder(String id) =>
      _watch(() => _orders.where((o) => o.id == id).firstOrNull);

  @override
  Stream<List<FoodOrder>> watchCustomerOrders(String customerId) =>
      _watch(() => newestFirst(_orders.where((o) => o.customerId == customerId)));

  @override
  Stream<List<FoodOrder>> watchRestaurantOrders(AppUser owner) =>
      _watch(() => newestFirst(_orders.where((o) => o.restaurantId == owner.restaurantId)));

  @override
  Stream<List<FoodOrder>> watchAvailableJobs() => _watch(
      () => newestFirst(_orders.where((o) => o.riderId == null && jobStatuses.contains(o.status))));

  @override
  Stream<List<FoodOrder>> watchRiderOrders(String riderId) =>
      _watch(() => newestFirst(_orders.where((o) => o.riderId == riderId)));

  @override
  Future<void> updateOrderStatus(String orderId, OrderStatus status) async {
    final i = _orderIndex(orderId);
    _orders[i] = _orders[i].advancedTo(status);
    _emit();
  }

  @override
  Future<void> acceptJob(String orderId, AppUser rider) async {
    await _latency();
    final busy = _orders.any((o) => o.riderId == rider.id && o.status.isActive);
    if (busy) throw const AppException('Finish your current delivery before accepting another.');
    final i = _orderIndex(orderId);
    final o = _orders[i];
    if (o.riderId != null) throw const AppException('Another rider already took this order.');
    if (!jobStatuses.contains(o.status)) throw const AppException('This order is no longer available.');
    _orders[i] = o.copyWith(riderId: rider.id, riderName: rider.name, riderPhone: rider.phone);
    _emit();
  }

  @override
  Future<void> updateRiderProgress(String orderId, double progress) async {
    final i = _orderIndex(orderId);
    _orders[i] = _orders[i].copyWith(riderProgress: progress.clamp(0, 1).toDouble());
    _emit();
  }

  @override
  Future<void> rateOrder(String orderId, int rating) async {
    final i = _orderIndex(orderId);
    _orders[i] = _orders[i].copyWith(rating: rating);
    _emit();
  }

  // ---------------------------------------------------------------------------
  // Demo knobs & auto-simulation
  // ---------------------------------------------------------------------------
  @override
  bool get simulateFulfilment => _prefs.getBool(_kSim) ?? true;

  @override
  set simulateFulfilment(bool value) {
    _prefs.setBool(_kSim, value);
    _syncSimTimer();
    _changes.add(null);
  }

  @override
  Future<void> resetDemoData() async {
    final uid = _sessionUid;
    _seed();
    _changes.add(null);
    final me = uid == null ? null : _users[uid];
    _setSession(me);
  }

  void _syncSimTimer() {
    _simTimer?.cancel();
    _simTimer = null;
    if (simulateFulfilment) {
      _simTimer = Timer.periodic(const Duration(seconds: 1), (_) => _simTick());
    }
  }

  /// Moves every active order one realistic step forward, based on how long it
  /// has been in its current status. Orders handled by a real (signed-in)
  /// rider are left alone once that rider has accepted them.
  void _simTick() {
    final now = nowMs();
    var changed = false;
    for (var i = 0; i < _orders.length; i++) {
      final o = _orders[i];
      if (!o.status.isActive) continue;
      final since = now - (o.statusTimes[o.status.name] ?? o.createdAtMs);
      final simRider = o.riderId == null || o.riderId == kSimRiderId;
      FoodOrder? next;
      switch (o.status) {
        case OrderStatus.placed:
          if (since > 5000) next = o.advancedTo(OrderStatus.accepted, atMs: now);
        case OrderStatus.accepted:
          if (since > 4000) next = o.advancedTo(OrderStatus.preparing, atMs: now);
        case OrderStatus.preparing:
          if (since > 9000) next = o.advancedTo(OrderStatus.ready, atMs: now);
        case OrderStatus.ready:
          if (o.riderId == null && since > 2000) {
            next = o.copyWith(riderId: kSimRiderId, riderName: kSimRiderName, riderPhone: kSimRiderPhone);
          } else if (o.riderId == kSimRiderId && since > 5000) {
            next = o.advancedTo(OrderStatus.pickedUp, atMs: now).copyWith(riderProgress: 0);
          }
        case OrderStatus.pickedUp:
          if (simRider) {
            final p = math.min(1.0, o.riderProgress + 0.04);
            next = p >= 1
                ? o.copyWith(riderProgress: 1).advancedTo(OrderStatus.delivered, atMs: now)
                : o.copyWith(riderProgress: p);
          }
        case OrderStatus.delivered:
        case OrderStatus.cancelled:
          break;
      }
      if (next != null) {
        _orders[i] = next;
        changed = true;
      }
    }
    if (changed) _emit();
  }
}
