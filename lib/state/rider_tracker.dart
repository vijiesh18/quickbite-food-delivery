import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';

import '../core/geo.dart';
import '../core/location.dart';
import '../data/models.dart';
import '../data/repository.dart';

enum ShareState { off, starting, live, error }

/// Shares the rider's phone GPS with the customer while a delivery is
/// active (live mode). Positions are written to the order every few seconds
/// while moving, with a heartbeat while standing still, so the customer's
/// map shows where the rider really is.
class RiderTracker extends ChangeNotifier {
  RiderTracker(this.repo) {
    // Back from the settings screen (GPS switched on, permission allowed):
    // try again straight away.
    _lifecycle = AppLifecycleListener(onResume: () {
      if (state == ShareState.error) retry();
    });
  }
  final AppRepository repo;
  late final AppLifecycleListener _lifecycle;

  StreamSubscription<Position>? _sub;
  bool _plainGps = false;
  Timer? _heartbeat;

  /// Every active order on the rider's trip (more than one when batched).
  List<FoodOrder> _orders = const [];
  bool _writing = false;
  DateTime? _sentAt;
  GeoPoint? _sentPos;

  ShareState state = ShareState.off;
  LocationException? error;

  /// The latest GPS fix.
  Position? last;

  /// When the customer last received the rider's position.
  DateTime? get lastSentAt => _sentAt;

  List<String> get orderIds => [for (final o in _orders) o.id];

  /// Starts sharing for [orders] (the rider's active trip), or keeps sharing
  /// if already doing so. Call it again whenever the orders change.
  void track(List<FoodOrder> orders) {
    if (orders.isEmpty) return stop();
    final wasTracking = _orders.isNotEmpty;
    final added = orders.where((o) => !_orders.any((x) => x.id == o.id)).isNotEmpty;
    _orders = List.unmodifiable(orders);
    if (wasTracking && state != ShareState.off) {
      // A new order joined the trip: send it our position straight away.
      if (added && last != null && state == ShareState.live) _send(last!, force: true);
      return; // running, starting, or waiting for retry()
    }
    _start();
  }

  /// Tries again after a permission or GPS problem.
  void retry() {
    if (_orders.isNotEmpty) _start();
  }

  Future<void> _start() async {
    state = ShareState.starting;
    error = null;
    _sentAt = null;
    _sentPos = null;
    notifyListeners();
    await _sub?.cancel();
    _sub = null;
    try {
      await LocationService.ensureAccess();
    } catch (e) {
      _fail(e);
      return;
    }
    if (_orders.isEmpty) return; // stopped meanwhile
    _listen();
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(const Duration(seconds: 20), (_) {
      final p = last;
      if (p != null && state == ShareState.live) _send(p, force: true);
    });
  }

  void _listen() {
    _sub?.cancel();
    _sub = LocationService.positionStream(plainGps: _plainGps).listen(_onFix, onError: _onStreamError);
  }

  Future<void> _onStreamError(Object e) async {
    if (!_plainGps && await LocationService.plainGpsWorks(e)) {
      _plainGps = true;
      if (_orders.isNotEmpty) _listen();
      return;
    }
    _fail(e);
  }

  void _fail(Object e) {
    error = LocationService.describe(e);
    state = ShareState.error;
    _sub?.cancel();
    _sub = null;
    _heartbeat?.cancel();
    notifyListeners();
  }

  void _onFix(Position p) {
    last = p;
    if (state != ShareState.live) {
      state = ShareState.live;
      error = null;
      notifyListeners();
    }
    _send(p);
  }

  Future<void> _send(Position p, {bool force = false}) async {
    final orders = _orders;
    if (orders.isEmpty || _writing) return;
    final here = (lat: p.latitude, lng: p.longitude);
    final now = DateTime.now();
    final since = _sentAt == null ? null : now.difference(_sentAt!);
    final moved = _sentPos == null ? double.infinity : Geo.meters(_sentPos!, here);
    final due = force ||
        since == null ||
        (since >= const Duration(seconds: 3) && moved >= 8) ||
        since >= const Duration(seconds: 15);
    if (!due) return;
    _writing = true;
    try {
      final heading = p.heading >= 0 && p.speed > 0.5 ? p.heading : null;
      await Future.wait([
        for (final o in orders)
          repo.updateRiderLocation(
            o.id,
            here,
            heading: heading,
            progress: o.status == OrderStatus.pickedUp ? progressAt(o, here) : null,
          ),
      ]);
      _sentAt = now;
      _sentPos = here;
      notifyListeners();
    } catch (e) {
      debugPrint('Could not share the rider location: $e');
    } finally {
      _writing = false;
    }
  }

  /// How far along the trip [here] is: 1 within 60 m of the customer.
  static double progressAt(FoodOrder o, GeoPoint here) {
    final from = o.restaurantPin, to = o.dropPin;
    if (to == null) return o.riderProgress;
    final left = Geo.meters(here, to);
    if (left <= 60) return 1;
    if (from == null) return o.riderProgress;
    final total = Geo.meters(from, to);
    return total <= 0 ? 1 : (1 - left / total).clamp(0.0, 0.99).toDouble();
  }

  void stop() {
    if (_orders.isEmpty && state == ShareState.off) return;
    _sub?.cancel();
    _sub = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    _orders = const [];
    state = ShareState.off;
    error = null;
    _sentAt = null;
    _sentPos = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _sub?.cancel();
    _heartbeat?.cancel();
    super.dispose();
  }
}
