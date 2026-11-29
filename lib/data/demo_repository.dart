import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/batching.dart';
import '../core/geo.dart';
import '../core/location.dart';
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
  final Map<String, List<ChatMessage>> _messages = {};
  final Map<String, GroupCart> _groups = {};
  final List<SurplusDeal> _deals = [];
  String? _sessionUid;
  Timer? _simTimer;

  static const _kState = 'qb_demo_state_v1';
  static const _kSession = 'qb_demo_session';
  static const _kSim = 'qb_demo_simulate';
  static const _kOwnerPins = 'qb_demo_owner_pins';
  static const _kHistory = 'qb_demo_history_v1';

  /// Restaurants whose partner pinned the pickup point by hand; the demo
  /// never moves those.
  Set<String> get _ownerPinned => (_prefs.getStringList(_kOwnerPins) ?? const []).toSet();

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
      _messages
        ..clear()
        ..addAll(((m['messages'] as Map?) ?? {}).map((k, v) => MapEntry(
              k as String,
              (v as List).cast<Map>().map((e) {
                final map = Map<String, dynamic>.from(e);
                return ChatMessage.fromMap(map['id'] as String, map);
              }).toList(),
            )));
      _groups
        ..clear()
        ..addAll(((m['groups'] as Map?) ?? {}).map((k, v) => MapEntry(
              k as String,
              GroupCart.fromMap(k, Map<String, dynamic>.from(v as Map)),
            )));
      _deals
        ..clear()
        ..addAll(((m['deals'] as List?) ?? seedDeals().map((d) => {'id': d.id, ...d.toMap()}).toList())
            .cast<Map>()
            .map((e) {
          final map = Map<String, dynamic>.from(e);
          return SurplusDeal.fromMap(map['id'] as String, map);
        }));
      _addMissingPins();
      _addMissingNutrition();
      _addHistoryOnce();
      _refreshSampleDeals();
    } catch (_) {
      _seed();
    }
  }

  /// Sample surplus deals always have a pickup window open "this evening".
  void _refreshSampleDeals() {
    final seeds = {for (final d in seedDeals()) d.id: d};
    final now = nowMs();
    var changed = false;
    for (var i = 0; i < _deals.length; i++) {
      final seed = seeds[_deals[i].id];
      if (seed != null && (_deals[i].pickupUntilMs < now + 30 * 60000 || _deals[i].qtyLeft == 0)) {
        _deals[i] = _deals[i].copyWith(
          qtyLeft: seed.qtyLeft,
          pickupFromMs: seed.pickupFromMs,
          pickupUntilMs: seed.pickupUntilMs,
        );
        changed = true;
      }
    }
    if (changed) _save();
  }

  /// Demo data saved before v2.1 has no protein figures: copy them from the seed.
  void _addMissingNutrition() {
    final seeded = {for (final f in seedFoods()) f.id: f};
    var changed = false;
    for (var i = 0; i < _foods.length; i++) {
      final seed = seeded[_foods[i].id];
      if (_foods[i].protein == 0 && seed != null && seed.protein > 0) {
        _foods[i] = _foods[i].copyWith(protein: seed.protein, calories: _foods[i].calories == 0 ? seed.calories : null);
        changed = true;
      }
    }
    if (changed) _save();
  }

  /// Adds the demo customer's past orders once (older demo data has none).
  void _addHistoryOnce() {
    if (_prefs.getBool(_kHistory) ?? false) return;
    _prefs.setBool(_kHistory, true);
    final have = _orders.map((o) => o.id).toSet();
    _orders.addAll(seedHistory().where((o) => !have.contains(o.id)));
    _save();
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
    _orders
      ..clear()
      ..addAll(seedHistory());
    _prefs.setBool(_kHistory, true);
    _messages.clear();
    _groups.clear();
    _deals
      ..clear()
      ..addAll(seedDeals());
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
        'messages': _messages.map((k, v) => MapEntry(k, v.map((m) => {'id': m.id, ...m.toMap()}).toList())),
        'groups': _groups.map((k, v) => MapEntry(k, v.toMap())),
        'deals': _deals.map((d) => {'id': d.id, ...d.toMap()}).toList(),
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
  Future<void> updateRestaurantLocation(String restaurantId, GeoPoint pin, String address) async {
    final i = _restaurants.indexWhere((r) => r.id == restaurantId);
    if (i < 0) throw const AppException('Restaurant not found');
    _restaurants[i] = _restaurants[i].copyWith(latitude: pin.lat, longitude: pin.lng, address: address);
    _prefs.setStringList(_kOwnerPins, {..._ownerPinned, restaurantId}.toList());
    _emit();
  }

  @override
  Future<void> loadSampleCatalog() async {}

  // ---------------------------------------------------------------------------
  // Demo area: the sample restaurants follow the customer, so the demo works
  // in any city. Their layout is kept, centred on the delivery address, and
  // each one is snapped onto a real road and given its real street address.
  // ---------------------------------------------------------------------------
  int _areaRun = 0;

  /// Network lookups used to place the sample restaurants (replaceable in tests).
  @visibleForTesting
  Future<({GeoPoint point, double meters})?> Function(GeoPoint p) nearestRoad = LocationService.nearestRoad;
  @visibleForTesting
  Future<({String line1, String line2})?> Function(double lat, double lng) reverseGeocode = LocationService.reverseGeocode;
  @visibleForTesting
  Duration geocodeGap = const Duration(milliseconds: 1100);

  @override
  Future<void> prepareDeliveryArea(GeoPoint point) async {
    final pinned = _ownerPinned;
    final seeds = {
      for (final r in seedRestaurants())
        if (r.hasPin && !pinned.contains(r.id)) r.id: r,
    };
    final movable = _restaurants.where((r) => seeds.containsKey(r.id)).toList();
    if (movable.isEmpty) return;
    final inRange = movable.where((r) => r.hasPin && DeliveryModel.roadKm(r.pin!, point) <= DeliveryModel.maxDeliveryKm * 0.8);
    if (inRange.length > movable.length ~/ 2) return; // already serving this area
    final run = ++_areaRun;

    final home = _centreOf(seedRestaurants().where((r) => r.hasPin));
    if (DeliveryModel.roadKm(home, point) <= DeliveryModel.maxDeliveryKm) {
      // Back in the original city: restore the original layout.
      _placeSamples({for (final s in seeds.values) s.id: s.pin!}, addresses: {for (final s in seeds.values) s.id: s.address});
      _emit();
      return;
    }

    final placed = {for (final s in seeds.values) s.id: _shifted(s.pin!, home, point)};
    _placeSamples(placed, addresses: {for (final id in placed.keys) id: ''});
    _emit();

    // Snap onto roads, one request at a time (polite to the free server).
    for (final id in placed.keys.toList()) {
      final snapped = await _snapToRoad(placed[id]!, point);
      if (run != _areaRun) return;
      if (snapped != null) placed[id] = snapped;
    }
    _placeSamples(placed);
    _emit();

    // Street addresses (the free geocoder allows one request per second).
    for (final id in placed.keys) {
      final a = await reverseGeocode(placed[id]!.lat, placed[id]!.lng);
      if (run != _areaRun) return;
      if (a != null) {
        _placeSamples({id: placed[id]!}, addresses: {id: [a.line1, a.line2].where((p) => p.isNotEmpty).join(', ')});
        _emit();
      }
      await Future<void>.delayed(geocodeGap);
      if (run != _areaRun) return;
    }
  }

  static GeoPoint _centreOf(Iterable<Restaurant> rs) {
    var lat = 0.0, lng = 0.0;
    for (final r in rs) {
      lat += r.latitude!;
      lng += r.longitude!;
    }
    return (lat: lat / rs.length, lng: lng / rs.length);
  }

  /// [p]'s position relative to [from], moved to be relative to [to]. Very
  /// close spots are pushed out a little so every trip is a real ride.
  static GeoPoint _shifted(GeoPoint p, GeoPoint from, GeoPoint to) {
    var dLat = p.lat - from.lat, dLng = p.lng - from.lng;
    final km = Geo.meters(from, p) / 1000;
    const minKm = 0.9;
    if (km < minKm) {
      final angle = km < 0.01 ? p.lat * 1000 % (2 * math.pi) : math.atan2(dLat, dLng);
      final degLat = minKm / 111.32, degLng = minKm / (111.32 * math.cos(to.lat * math.pi / 180));
      dLat = math.sin(angle) * degLat;
      dLng = math.cos(angle) * degLng;
    }
    return (lat: to.lat + dLat, lng: to.lng + dLng);
  }

  /// The nearest road to [p]; if that is far (water, fields), the road
  /// nearest to the mirror-image spot on the other side of [centre].
  Future<GeoPoint?> _snapToRoad(GeoPoint p, GeoPoint centre) async {
    final a = await nearestRoad(p);
    if (a != null && a.meters < 400) return a.point;
    final mirror = (lat: 2 * centre.lat - p.lat, lng: 2 * centre.lng - p.lng);
    final b = await nearestRoad(mirror);
    if (b != null && (a == null || b.meters < a.meters)) return b.point;
    return a?.point;
  }

  void _placeSamples(Map<String, GeoPoint> pins, {Map<String, String>? addresses}) {
    for (var i = 0; i < _restaurants.length; i++) {
      final r = _restaurants[i];
      final pin = pins[r.id];
      if (pin == null) continue;
      _restaurants[i] = r.copyWith(latitude: pin.lat, longitude: pin.lng, address: addresses?[r.id]);
    }
  }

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
  Stream<List<FoodOrder>> watchCustomerOrders(String customerId) => _watch(
      () => newestFirst(_orders.where((o) => o.customerId == customerId || o.memberIds.contains(customerId))));

  @override
  Stream<List<FoodOrder>> watchRestaurantOrders(AppUser owner) =>
      _watch(() => newestFirst(_orders.where((o) => o.restaurantId == owner.restaurantId)));

  @override
  Stream<List<FoodOrder>> watchAvailableJobs() => _watch(() =>
      newestFirst(_orders.where((o) => o.riderId == null && !o.isPickup && jobStatuses.contains(o.status))));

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
    final i = _orderIndex(orderId);
    final o = _orders[i];
    if (o.riderId != null) throw const AppException('Another rider already took this order.');
    if (!jobStatuses.contains(o.status)) throw const AppException('This order is no longer available.');
    final active = _orders.where((x) => x.riderId == rider.id && x.status.isActive).toList();
    final fit = Batching.fit(active, o);
    if (!fit.ok) {
      throw AppException(active.length == 1 && !o.eco
          ? 'Finish your current delivery before accepting another.'
          : "Can't add this order to your trip: ${fit.reason}.");
    }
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
  Future<void> updateRiderLocation(String orderId, GeoPoint at, {double? heading, double? progress}) async {
    final i = _orderIndex(orderId);
    _orders[i] = _orders[i].copyWith(
      riderLat: at.lat,
      riderLng: at.lng,
      riderHeading: heading,
      riderLocAtMs: nowMs(),
      riderProgress: progress?.clamp(0, 1).toDouble(),
    );
    _emit();
  }

  @override
  Future<void> rateOrder(String orderId, int rating) async {
    final i = _orderIndex(orderId);
    _orders[i] = _orders[i].copyWith(rating: rating);
    _emit();
  }

  @override
  Future<void> completeHandover(String orderId, {required String handover, String? photo}) async {
    final i = _orderIndex(orderId);
    _orders[i] = _orders[i]
        .copyWith(riderProgress: 1, handover: handover, proofPhoto: photo)
        .advancedTo(OrderStatus.delivered);
    _emit();
  }

  // ---------------------------------------------------------------------------
  // Delivery chat
  // ---------------------------------------------------------------------------
  @override
  Stream<List<ChatMessage>> watchMessages(String orderId) =>
      _watch(() => List.of(_messages[orderId] ?? const <ChatMessage>[]));

  @override
  Future<void> sendMessage(String orderId, ChatMessage message) async {
    final msg = ChatMessage(
      id: 'm_${nowMs()}_${(_messages[orderId] ?? const []).length}',
      fromId: message.fromId,
      fromRole: message.fromRole,
      text: message.text,
      atMs: nowMs(),
    );
    _messages.putIfAbsent(orderId, () => []).add(msg);
    _emit();
    // The built-in rider answers the customer in demo mode.
    final o = _orders.where((o) => o.id == orderId).firstOrNull;
    if (o != null && o.riderId == kSimRiderId && message.fromRole == UserRole.customer) {
      Timer(const Duration(seconds: 2), () => _simRiderSays(orderId, _simReplyTo(message.text)));
    }
  }

  void _simRiderSays(String orderId, String text) {
    if (_changes.isClosed) return;
    _messages.putIfAbsent(orderId, () => []).add(ChatMessage(
          id: 'm_${nowMs()}_sim',
          fromId: kSimRiderId,
          fromRole: UserRole.rider,
          text: text,
          atMs: nowMs(),
        ));
    _emit();
  }

  static String _simReplyTo(String text) {
    final t = text.toLowerCase();
    if (t.contains('call')) return "Sure, I'll call you when I reach 👍";
    if (t.contains('door') || t.contains('leave')) return "Okay, I'll leave it at the door and send a photo 📸";
    if (t.contains('bell')) return 'Noted, will ring the bell 🔔';
    if (t.contains('coming')) return "Great, I'll wait at the gate 🙂";
    return 'Got it 👍';
  }

  // ---------------------------------------------------------------------------
  // Rider demand map
  // ---------------------------------------------------------------------------
  @override
  Stream<List<FoodOrder>> watchRecentOrders() {
    return _watch(() {
      final since = nowMs() - const Duration(hours: 3).inMilliseconds;
      return _orders.where((o) => o.createdAtMs >= since && !o.isPickup).toList();
    });
  }

  // ---------------------------------------------------------------------------
  // Group orders (demo friends join and add dishes by themselves)
  // ---------------------------------------------------------------------------
  @override
  Future<GroupCart> createGroup(AppUser host, Restaurant restaurant) async {
    await _latency(300);
    var code = newGroupCode();
    while (_groups.containsKey(code)) {
      code = newGroupCode();
    }
    final group = GroupCart(
      code: code,
      hostId: host.id,
      hostName: host.firstName,
      restaurantId: restaurant.id,
      restaurantName: restaurant.name,
      restaurantEmoji: restaurant.emoji,
      members: {host.id: host.firstName},
      createdAtMs: nowMs(),
    );
    _groups[code] = group;
    _emit();
    _simFriends(code, restaurant.id);
    return group;
  }

  /// Two demo friends join a few seconds apart and pick a dish or two.
  void _simFriends(String code, String restaurantId) {
    final menu = _foods.where((f) => f.restaurantId == restaurantId && f.isAvailable).toList()
      ..sort((a, b) => b.rating.compareTo(a.rating));
    if (menu.isEmpty) return;
    const friends = [('u_bot_arjun', 'Arjun'), ('u_bot_meera', 'Meera')];
    for (var n = 0; n < friends.length; n++) {
      final (id, name) = friends[n];
      final friend = AppUser(id: id, name: name, email: '$id@demo.app');
      Timer(Duration(seconds: 4 + n * 4), () {
        final g = _groups[code];
        if (g == null || !g.isOpen || _changes.isClosed) return;
        var next = g.copyWith(members: {...g.members, id: name});
        next = next.withItem(friend, menu[(n * 2) % menu.length], 1);
        if (n == 1 && menu.length > 3) next = next.withItem(friend, menu[3], 2);
        _groups[code] = next;
        _emit();
      });
    }
  }

  GroupCart _group(String code) {
    final g = _groups[code.toUpperCase()];
    if (g == null) throw const AppException('No group order with that code. Check the code and try again.');
    return g;
  }

  @override
  Stream<GroupCart?> watchGroup(String code) => _watch(() => _groups[code.toUpperCase()]);

  @override
  Future<void> joinGroup(String code, AppUser user) async {
    await _latency(250);
    final g = _group(code);
    if (!g.isOpen && !g.members.containsKey(user.id)) {
      throw const AppException('This group order has already been placed.');
    }
    _groups[g.code] = g.copyWith(members: {...g.members, user.id: user.firstName});
    _emit();
  }

  @override
  Future<void> setGroupItem(String code, AppUser user, FoodItem food, int qty) async {
    final g = _group(code);
    if (!g.isOpen) throw const AppException('This group order has already been placed.');
    _groups[g.code] = g.withItem(user, food, qty);
    _emit();
  }

  @override
  Future<void> setGroupDetails(String code, {String? hostUpi, GroupStatus? status}) async {
    final g = _group(code);
    _groups[g.code] = g.copyWith(hostUpi: hostUpi, status: status);
    _emit();
  }

  @override
  Future<void> markGroupPaid(String code, String uid, bool paid) async {
    final g = _group(code);
    _groups[g.code] = g.copyWith(paid: {...g.paid, uid: paid});
    _emit();
  }

  @override
  Future<String> placeGroupOrder(String code, FoodOrder order) async {
    final g = _group(code);
    if (!g.isOpen) throw const AppException('This group order has already been placed.');
    final id = await placeOrder(order);
    _groups[g.code] = g.copyWith(status: GroupStatus.ordered, orderId: id, paid: {...g.paid, g.hostId: true});
    _emit();
    return id;
  }

  // ---------------------------------------------------------------------------
  // Surplus food deals
  // ---------------------------------------------------------------------------
  @override
  Stream<List<SurplusDeal>> watchDeals() => _watch(() {
        // Deals sit at their restaurant's (possibly moved) pickup point.
        final pins = {for (final r in _restaurants) r.id: r};
        return [
          for (final d in _deals)
            if (pins[d.restaurantId] case final r?)
              d.copyWith(latitude: r.latitude, longitude: r.longitude, address: r.address)
            else
              d,
        ];
      });

  @override
  Future<void> saveDeal(SurplusDeal deal) async {
    final i = _deals.indexWhere((d) => d.id == deal.id);
    if (i < 0) {
      _deals.add(deal);
    } else {
      _deals[i] = deal;
    }
    _emit();
  }

  @override
  Future<void> deleteDeal(String dealId) async {
    _deals.removeWhere((d) => d.id == dealId);
    _emit();
  }

  @override
  Future<String> reserveDeal(String dealId, FoodOrder order) async {
    final i = _deals.indexWhere((d) => d.id == dealId);
    if (i < 0) throw const AppException('This deal is no longer available.');
    final d = _deals[i];
    if (!d.isLive) throw const AppException('Sorry, this deal just sold out or closed.');
    _deals[i] = d.copyWith(qtyLeft: d.qtyLeft - 1);
    return placeOrder(order);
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
    _prefs.remove(_kOwnerPins);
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
        case OrderStatus.ready when o.isPickup:
          // The customer "collects" it a little later.
          if (since > 20000) {
            next = o.copyWith(handover: 'code').advancedTo(OrderStatus.delivered, atMs: now);
          }
        case OrderStatus.ready:
          if (o.riderId == null && since > 2000) {
            next = o.copyWith(riderId: kSimRiderId, riderName: kSimRiderName, riderPhone: kSimRiderPhone);
          } else if (o.riderId == kSimRiderId && since > 5000) {
            next = o.advancedTo(OrderStatus.pickedUp, atMs: now).copyWith(riderProgress: 0);
            final id = o.id;
            Timer(const Duration(seconds: 1), () => _simRiderSays(id, 'Picked up your order, on my way! 🛵'));
          }
        case OrderStatus.pickedUp:
          if (simRider) {
            final p = math.min(1.0, o.riderProgress + simulatedTripStep(o));
            next = p >= 1
                ? o.copyWith(riderProgress: 1, handover: 'otp').advancedTo(OrderStatus.delivered, atMs: now)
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
