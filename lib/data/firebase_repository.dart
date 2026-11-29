import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' hide GeoPoint;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../core/batching.dart';
import '../core/geo.dart';
import 'models.dart';
import 'repository.dart';
import 'seed_data.dart';

/// Real-time backend on Firebase Auth + Cloud Firestore.
///
/// Collections:
///  * `users/{uid}`         profile, role, favourites, addresses
///  * `restaurants/{id}`    restaurant cards (ownerId = partner uid, or null if unclaimed)
///  * `foods/{id}`          dishes, linked by `restaurantId`
///  * `orders/{id}`         orders, status history and live rider progress
///
/// See `firestore.rules` in the project root for the matching security rules.
class FirebaseRepository extends AppRepository {
  FirebaseRepository({FirebaseAuth? auth, FirebaseFirestore? db})
      : _auth = auth ?? FirebaseAuth.instance,
        _db = db ?? FirebaseFirestore.instance;

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// True while [signUp] is writing the new profile, so [authChanges] does not
  /// race it with a default customer profile (which would lock the wrong role).
  bool _signingUp = false;

  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _restaurants => _db.collection('restaurants');
  CollectionReference<Map<String, dynamic>> get _foods => _db.collection('foods');
  CollectionReference<Map<String, dynamic>> get _orders => _db.collection('orders');
  CollectionReference<Map<String, dynamic>> get _groups => _db.collection('groups');
  CollectionReference<Map<String, dynamic>> get _deals => _db.collection('deals');

  @override
  bool get isDemo => false;

  @override
  String get backendLabel => 'Firebase (${_db.app.options.projectId})';

  @override
  Future<void> init() async {}

  /// Wraps a per-user listener:
  ///  * After sign-out the security rules reject it. That is expected, so the
  ///    error is dropped instead of being shown on the sign-in screen.
  ///  * A permission error while still signed in is usually a race (e.g. the
  ///    rules ran a moment before a new account's profile was saved), so the
  ///    listener is opened again a few times before giving up.
  Stream<T> _whileSignedIn<T>(Stream<T> Function() open) {
    final uid = _auth.currentUser?.uid;
    StreamSubscription<T>? sub;
    var retries = 0;
    late final StreamController<T> out;
    void listen() {
      sub = open().listen(
        (v) {
          retries = 0;
          out.add(v);
        },
        onError: (Object e, StackTrace st) {
          if (_auth.currentUser?.uid != uid) return;
          if (e is FirebaseException && e.code == 'permission-denied' && retries < 5) {
            retries++;
            Future<void>.delayed(Duration(milliseconds: 500 * retries), () {
              if (!out.isClosed && _auth.currentUser?.uid == uid) listen();
            });
            return;
          }
          out.addError(e, st);
        },
      );
    }

    out = StreamController<T>(
      onListen: listen,
      onCancel: () => sub?.cancel(),
    );
    return out.stream;
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on FirebaseAuthException catch (e) {
      throw AppException(_authMessage(e));
    } on FirebaseException catch (e) {
      throw AppException(e.message ?? 'Something went wrong (${e.code}).');
    }
  }

  String _authMessage(FirebaseAuthException e) => switch (e.code) {
        'invalid-email' => 'That email address looks invalid.',
        'user-not-found' || 'invalid-credential' || 'wrong-password' => 'Incorrect email or password.',
        'email-already-in-use' => 'An account with this email already exists. Try signing in.',
        'weak-password' => 'Choose a stronger password (at least 6 characters).',
        'too-many-requests' => 'Too many attempts. Please wait a moment and try again.',
        'network-request-failed' => 'No internet connection.',
        _ => e.message ?? 'Authentication failed (${e.code}).',
      };

  // ---------------------------------------------------------------------------
  // Auth
  // ---------------------------------------------------------------------------
  @override
  Stream<AppUser?> authChanges() {
    StreamSubscription<User?>? authSub;
    StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? docSub;
    late final StreamController<AppUser?> controller;
    controller = StreamController<AppUser?>(
      onListen: () {
        authSub = _auth.authStateChanges().listen((user) {
          docSub?.cancel();
          if (user == null) {
            controller.add(null);
            return;
          }
          String? shown; // last profile sent to the app, to skip metadata-only events
          docSub = _users.doc(user.uid).snapshots(includeMetadataChanges: true).listen((doc) async {
            final data = doc.data();
            // A brand-new profile that is not saved on the server yet: wait,
            // or the first listeners would be checked against a missing role.
            if (data != null && shown == null && doc.metadata.hasPendingWrites) return;
            if (data != null) {
              final key = jsonEncode(data);
              if (key == shown) return;
              shown = key;
              controller.add(AppUser.fromMap(doc.id, data));
            } else if (!doc.metadata.isFromCache && !_signingUp) {
              // Signed in but no profile yet (e.g. sign-up was interrupted):
              // create a basic customer profile so the app never gets stuck.
              await _users.doc(user.uid).set(AppUser(
                id: user.uid,
                name: user.displayName ?? (user.email ?? 'Guest').split('@').first,
                email: user.email ?? '',
                phone: user.phoneNumber ?? '',
              ).toMap());
            }
          }, onError: (Object e) {
            // Expected after sign-out: the profile is no longer readable.
            if (_auth.currentUser?.uid == user.uid) controller.addError(e);
          });
        }, onError: controller.addError);
      },
      onCancel: () async {
        await docSub?.cancel();
        await authSub?.cancel();
      },
    );
    return controller.stream;
  }

  @override
  Future<void> signIn(String email, String password) => _guard(() async {
        await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
      });

  @override
  Future<void> signUp({
    required String name,
    required String email,
    required String phone,
    required String password,
    required UserRole role,
  }) =>
      _guard(() async {
        _signingUp = true;
        try {
          final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
          final user = cred.user!;
          try {
            await _users.doc(user.uid).set(AppUser(
              id: user.uid,
              name: name.trim(),
              email: email.trim().toLowerCase(),
              phone: phone.trim(),
              role: role,
            ).toMap());
          } catch (_) {
            // Without a profile the account is unusable: remove it so the
            // person can simply try signing up again.
            await user.delete().catchError((_) {});
            rethrow;
          }
          await user.updateDisplayName(name.trim()).catchError((_) {});
        } finally {
          _signingUp = false;
        }
      });

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Future<void> saveProfile(AppUser user) =>
      _guard(() => _users.doc(user.id).set(user.toMap(), SetOptions(merge: true)));

  // ---------------------------------------------------------------------------
  // Catalog
  // ---------------------------------------------------------------------------
  /// Restaurants no partner manages yet are shown as closed: with a real
  /// backend there is nobody to accept their orders.
  @override
  Stream<List<Restaurant>> watchRestaurants() => _restaurants.snapshots().map((s) => s.docs.map((d) {
        final r = Restaurant.fromMap(d.id, d.data());
        return r.ownerId == null ? r.copyWith(isOpen: false) : r;
      }).toList());

  @override
  Stream<List<FoodItem>> watchFoods() =>
      _foods.snapshots().map((s) => s.docs.map((d) => FoodItem.fromMap(d.id, d.data())).toList());

  @override
  Future<void> saveFood(FoodItem food) => _guard(() => _foods.doc(food.id).set(food.toMap()));

  @override
  Future<void> deleteFood(String foodId) => _guard(() => _foods.doc(foodId).delete());

  @override
  Future<void> setRestaurantOpen(String restaurantId, bool open) =>
      _guard(() => _restaurants.doc(restaurantId).update({'isOpen': open}));

  @override
  Future<void> createRestaurant(AppUser owner, Restaurant restaurant) => _guard(() async {
        final batch = _db.batch();
        batch.set(_restaurants.doc(restaurant.id), restaurant.copyWith(ownerId: owner.id).toMap());
        batch.set(_users.doc(owner.id), {'restaurantId': restaurant.id}, SetOptions(merge: true));
        await batch.commit();
      });

  @override
  Future<void> claimRestaurant(AppUser owner, Restaurant restaurant) => _guard(() async {
        await _db.runTransaction((tx) async {
          final ref = _restaurants.doc(restaurant.id);
          final snap = await tx.get(ref);
          if (!snap.exists) throw const AppException('Restaurant not found');
          if (snap.data()?['ownerId'] != null) {
            throw const AppException('This restaurant has already been claimed');
          }
          tx.update(ref, {'ownerId': owner.id});
          tx.set(_users.doc(owner.id), {'restaurantId': restaurant.id}, SetOptions(merge: true));
        });
      });

  @override
  Future<void> updateRestaurantLocation(String restaurantId, GeoPoint pin, String address) =>
      _guard(() => _restaurants.doc(restaurantId).update({'lat': pin.lat, 'lng': pin.lng, 'address': address}));

  @override
  Future<void> loadSampleCatalog() => _guard(() async {
        final existing = (await _restaurants.get()).docs.map((d) => d.id).toSet();
        final batch = _db.batch();
        for (final r in seedRestaurants(ownerForSpice: null)) {
          if (existing.contains(r.id)) continue;
          batch.set(_restaurants.doc(r.id), r.toMap());
        }
        await batch.commit();
        final foodBatch = _db.batch();
        for (final f in seedFoods()) {
          if (existing.contains(f.restaurantId)) continue;
          foodBatch.set(_foods.doc(f.id), f.toMap());
        }
        await foodBatch.commit();
      });

  // ---------------------------------------------------------------------------
  // Orders
  // ---------------------------------------------------------------------------
  List<FoodOrder> _orderList(QuerySnapshot<Map<String, dynamic>> s) =>
      newestFirst(s.docs.map((d) => FoodOrder.fromMap(d.id, d.data())));

  @override
  Future<String> placeOrder(FoodOrder order) => _guard(() async {
        final r = await _restaurants.doc(order.restaurantId).get();
        final ownerId = r.data()?['ownerId'];
        final data = order.toMap()..['restaurantOwnerId'] = ownerId is String ? ownerId : null;
        await _orders.doc(order.id).set(data);
        return order.id;
      });

  @override
  Stream<FoodOrder?> watchOrder(String id) => _whileSignedIn(() => _orders.doc(id).snapshots().map((d) {
        final data = d.data();
        return data == null ? null : FoodOrder.fromMap(d.id, data);
      }));

  /// The customer's own orders plus group orders they are a member of.
  @override
  Stream<List<FoodOrder>> watchCustomerOrders(String customerId) {
    final own = _whileSignedIn(() => _orders.where('customerId', isEqualTo: customerId).snapshots().map(_orderList));
    final shared =
        _whileSignedIn(() => _orders.where('memberIds', arrayContains: customerId).snapshots().map(_orderList));
    return _mergeOrders(own, shared);
  }

  static Stream<List<FoodOrder>> _mergeOrders(Stream<List<FoodOrder>> a, Stream<List<FoodOrder>> b) {
    List<FoodOrder>? la, lb;
    final subs = <StreamSubscription<List<FoodOrder>>>[];
    late final StreamController<List<FoodOrder>> out;
    void push() {
      if (la == null || lb == null) return;
      final byId = {for (final o in [...la!, ...lb!]) o.id: o};
      out.add(newestFirst(byId.values));
    }

    out = StreamController<List<FoodOrder>>(
      onListen: () {
        subs.add(a.listen((v) {
          la = v;
          push();
        }, onError: out.addError));
        // Group orders are extra: if that query fails, still show own orders.
        subs.add(b.listen((v) {
          lb = v;
          push();
        }, onError: (Object e) {
          debugPrint('Group orders unavailable: $e');
          lb ??= const [];
          push();
        }));
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }

  @override
  Stream<List<FoodOrder>> watchRestaurantOrders(AppUser owner) => _whileSignedIn(() => _orders
      .where('restaurantOwnerId', isEqualTo: owner.id)
      .snapshots()
      .map((s) => _orderList(s).where((o) => o.restaurantId == owner.restaurantId).toList()));

  @override
  Stream<List<FoodOrder>> watchAvailableJobs() => _whileSignedIn(() => _orders
      .where('status', whereIn: jobStatuses.map((s) => s.name).toList())
      .snapshots()
      .map((s) => _orderList(s).where((o) => o.riderId == null && !o.isPickup).toList()));

  @override
  Stream<List<FoodOrder>> watchRiderOrders(String riderId) =>
      _whileSignedIn(() => _orders.where('riderId', isEqualTo: riderId).snapshots().map(_orderList));

  @override
  Future<void> updateOrderStatus(String orderId, OrderStatus status) => _guard(() async {
        final now = nowMs();
        await _orders.doc(orderId).update({
          'status': status.name,
          'statusTimes.${status.name}': now,
          'updatedAt': now,
          if (status == OrderStatus.delivered) 'riderProgress': 1,
        });
      });

  @override
  Future<void> acceptJob(String orderId, AppUser rider) => _guard(() async {
        final mine = await _orders.where('riderId', isEqualTo: rider.id).get();
        final active = [
          for (final d in mine.docs)
            if (OrderStatus.parse(d.data()['status']).isActive) FoodOrder.fromMap(d.id, d.data()),
        ];
        if (active.isNotEmpty) {
          final job = await _orders.doc(orderId).get();
          final data = job.data();
          if (data == null) throw const AppException('Order not found');
          final fit = Batching.fit(active, FoodOrder.fromMap(job.id, data));
          if (!fit.ok) {
            throw AppException(active.length == 1 && data['eco'] != true
                ? 'Finish your current delivery before accepting another.'
                : "Can't add this order to your trip: ${fit.reason}.");
          }
        }
        await _db.runTransaction((tx) async {
          final ref = _orders.doc(orderId);
          final snap = await tx.get(ref);
          final data = snap.data();
          if (data == null) throw const AppException('Order not found');
          if (data['riderId'] != null) throw const AppException('Another rider already took this order.');
          if (!jobStatuses.contains(OrderStatus.parse(data['status']))) {
            throw const AppException('This order is no longer available.');
          }
          tx.update(ref, {
            'riderId': rider.id,
            'riderName': rider.name,
            'riderPhone': rider.phone,
            'updatedAt': nowMs(),
          });
        });
      });

  @override
  Future<void> updateRiderProgress(String orderId, double progress) =>
      _guard(() => _orders.doc(orderId).update({'riderProgress': progress.clamp(0, 1), 'updatedAt': nowMs()}));

  @override
  Future<void> updateRiderLocation(String orderId, GeoPoint at, {double? heading, double? progress}) {
    final now = nowMs();
    return _guard(() => _orders.doc(orderId).update({
          'riderLat': at.lat,
          'riderLng': at.lng,
          'riderHeading': ?heading,
          'riderLocAt': now,
          if (progress != null) 'riderProgress': progress.clamp(0, 1),
          'updatedAt': now,
        }));
  }

  @override
  Future<void> completeHandover(String orderId, {required String handover, String? photo}) {
    final now = nowMs();
    return _guard(() => _orders.doc(orderId).update({
          'status': OrderStatus.delivered.name,
          'statusTimes.${OrderStatus.delivered.name}': now,
          'updatedAt': now,
          'riderProgress': 1,
          'handover': handover,
          'proofPhoto': ?photo,
        }));
  }

  // ---------------------------------------------------------------------------
  // Delivery chat: orders/{id}/messages
  // ---------------------------------------------------------------------------
  @override
  Stream<List<ChatMessage>> watchMessages(String orderId) => _whileSignedIn(() => _orders
      .doc(orderId)
      .collection('messages')
      .orderBy('at')
      .snapshots()
      .map((s) => s.docs.map((d) => ChatMessage.fromMap(d.id, d.data())).toList()));

  @override
  Future<void> sendMessage(String orderId, ChatMessage message) => _guard(() => _orders
      .doc(orderId)
      .collection('messages')
      .add({...message.toMap(), 'at': nowMs()}));

  // ---------------------------------------------------------------------------
  // Rider demand map
  // ---------------------------------------------------------------------------
  @override
  Stream<List<FoodOrder>> watchRecentOrders() {
    final since = nowMs() - const Duration(hours: 3).inMilliseconds;
    return _whileSignedIn(() => _orders
        .where('createdAt', isGreaterThan: since)
        .snapshots()
        .map((s) => _orderList(s).where((o) => !o.isPickup).toList()));
  }

  // ---------------------------------------------------------------------------
  // Group orders: groups/{code}
  // ---------------------------------------------------------------------------
  @override
  Future<GroupCart> createGroup(AppUser host, Restaurant restaurant) => _guard(() async {
        var code = newGroupCode();
        for (var i = 0; i < 5 && (await _groups.doc(code).get()).exists; i++) {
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
        await _groups.doc(code).set(group.toMap());
        return group;
      });

  @override
  Stream<GroupCart?> watchGroup(String code) => _whileSignedIn(() => _groups.doc(code.toUpperCase()).snapshots().map((d) {
        final data = d.data();
        return data == null ? null : GroupCart.fromMap(d.id, data);
      }));

  Future<GroupCart> _readGroup(String code, [Transaction? tx]) async {
    final ref = _groups.doc(code.toUpperCase());
    final snap = tx == null ? await ref.get() : await tx.get(ref);
    final data = snap.data();
    if (data == null) throw const AppException('No group order with that code. Check the code and try again.');
    return GroupCart.fromMap(snap.id, data);
  }

  @override
  Future<void> joinGroup(String code, AppUser user) => _guard(() async {
        final g = await _readGroup(code);
        if (!g.isOpen && !g.members.containsKey(user.id)) {
          throw const AppException('This group order has already been placed.');
        }
        await _groups.doc(g.code).update({'members.${user.id}': user.firstName});
      });

  @override
  Future<void> setGroupItem(String code, AppUser user, FoodItem food, int qty) => _guard(() async {
        await _db.runTransaction((tx) async {
          final g = await _readGroup(code, tx);
          if (!g.isOpen) throw const AppException('This group order has already been placed.');
          final next = g.withItem(user, food, qty);
          tx.update(_groups.doc(g.code), {
            'items': next.items.map((i) => i.toMap()).toList(),
            'members.${user.id}': user.firstName,
          });
        });
      });

  @override
  Future<void> setGroupDetails(String code, {String? hostUpi, GroupStatus? status}) =>
      _guard(() => _groups.doc(code.toUpperCase()).update({
            'hostUpi': ?hostUpi,
            'status': ?status?.name,
          }));

  @override
  Future<void> markGroupPaid(String code, String uid, bool paid) =>
      _guard(() => _groups.doc(code.toUpperCase()).update({'paid.$uid': paid}));

  @override
  Future<String> placeGroupOrder(String code, FoodOrder order) => _guard(() async {
        final g = await _readGroup(code);
        if (!g.isOpen) throw const AppException('This group order has already been placed.');
        final r = await _restaurants.doc(order.restaurantId).get();
        final ownerId = r.data()?['ownerId'];
        final batch = _db.batch();
        batch.set(_orders.doc(order.id), order.toMap()..['restaurantOwnerId'] = ownerId is String ? ownerId : null);
        batch.update(_groups.doc(g.code), {
          'status': GroupStatus.ordered.name,
          'orderId': order.id,
          'paid.${g.hostId}': true,
        });
        await batch.commit();
        return order.id;
      });

  // ---------------------------------------------------------------------------
  // Surplus food deals: deals/{id}
  // ---------------------------------------------------------------------------
  @override
  Stream<List<SurplusDeal>> watchDeals() =>
      _deals.snapshots().map((s) => s.docs.map((d) => SurplusDeal.fromMap(d.id, d.data())).toList());

  @override
  Future<void> saveDeal(SurplusDeal deal) => _guard(() => _deals.doc(deal.id).set(deal.toMap()));

  @override
  Future<void> deleteDeal(String dealId) => _guard(() => _deals.doc(dealId).delete());

  @override
  Future<String> reserveDeal(String dealId, FoodOrder order) => _guard(() async {
        final r = await _restaurants.doc(order.restaurantId).get();
        final ownerId = r.data()?['ownerId'];
        await _db.runTransaction((tx) async {
          final ref = _deals.doc(dealId);
          final snap = await tx.get(ref);
          final data = snap.data();
          if (data == null) throw const AppException('This deal is no longer available.');
          final deal = SurplusDeal.fromMap(snap.id, data);
          if (!deal.isLive) throw const AppException('Sorry, this deal just sold out or closed.');
          tx.update(ref, {'qtyLeft': deal.qtyLeft - 1});
          tx.set(_orders.doc(order.id), order.toMap()..['restaurantOwnerId'] = ownerId is String ? ownerId : null);
        });
        return order.id;
      });

  @override
  Future<void> rateOrder(String orderId, int rating) =>
      _guard(() => _orders.doc(orderId).update({'rating': rating}));
}
