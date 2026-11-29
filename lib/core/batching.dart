import '../data/models.dart';
import 'geo.dart';

/// One stop on a batched trip: a pickup at a restaurant or a drop at a customer.
typedef TripStop = ({FoodOrder order, bool pickup});

/// Whether a job can join the rider's current trip, and what it costs them.
class BatchFit {
  const BatchFit({required this.ok, required this.extraKm, required this.extraMinutes, this.reason});
  final bool ok;
  final double extraKm;
  final int extraMinutes;

  /// Why it can't be added (shown on the job card), when [ok] is false.
  final String? reason;
}

/// Batched ("eco") delivery: one rider carries up to [maxOrders] eco orders
/// whose restaurants are close together and whose customers lie roughly the
/// same way, so the extra riding stays small.
class Batching {
  const Batching._();

  static const maxOrders = 3;

  /// Every restaurant on the trip must be this close to the first one.
  static const maxPickupGapKm = 2.5;

  /// The new order may add at most this much road to the trip.
  static const maxExtraKm = 4.0;

  static BatchFit fit(List<FoodOrder> active, FoodOrder job) {
    if (active.isEmpty) return const BatchFit(ok: true, extraKm: 0, extraMinutes: 0);
    BatchFit no(String why) => BatchFit(ok: false, extraKm: 0, extraMinutes: 0, reason: why);
    if (active.length >= maxOrders) return no('Your trip is full ($maxOrders orders)');
    if (!job.eco || active.any((o) => !o.eco)) return no('Only eco orders can share a trip');
    if (active.any((o) => o.status == OrderStatus.pickedUp)) return no('You already left with an order');
    final all = [...active, job];
    if (all.any((o) => o.restaurantPin == null || o.dropPin == null)) return no('Missing map pins');
    final first = active.first.restaurantPin!;
    if (all.any((o) => Geo.meters(first, o.restaurantPin!) / 1000 * DeliveryModel.roadFactor > maxPickupGapKm)) {
      return no('Restaurant is too far from your pickup');
    }
    final before = tripKm(plan(active));
    final after = tripKm(plan(all));
    final extra = (after - before).clamp(0.0, double.infinity).toDouble();
    if (extra > maxExtraKm) return no('Too far off your route');
    return BatchFit(
      ok: true,
      extraKm: (extra * 10).round() / 10,
      extraMinutes: DeliveryModel.rideMinutes(extra) + DeliveryModel.handoverMinutes,
    );
  }

  /// Best order of stops: restaurants in the order the jobs were taken, then
  /// the drops in the order that gives the shortest ride.
  static List<TripStop> plan(List<FoodOrder> orders) {
    final pickups = [for (final o in orders) if (o.status != OrderStatus.pickedUp) (order: o, pickup: true)];
    final toDrop = orders.where((o) => o.status.isActive || o.status == OrderStatus.delivered).toList();
    List<TripStop>? best;
    var bestKm = double.infinity;
    for (final perm in _permutations(toDrop)) {
      final stops = [...pickups, for (final o in perm) (order: o, pickup: false)];
      final km = tripKm(stops);
      if (km < bestKm) {
        bestKm = km;
        best = stops;
      }
    }
    return best ?? pickups;
  }

  /// Road km along [stops] (estimated from straight lines).
  static double tripKm(List<TripStop> stops) {
    var km = 0.0;
    GeoPoint? prev;
    for (final s in stops) {
      final at = s.pickup ? s.order.restaurantPin : s.order.dropPin;
      if (at == null) continue;
      if (prev != null) km += DeliveryModel.roadKm(prev, at);
      prev = at;
    }
    return km;
  }

  static Iterable<List<T>> _permutations<T>(List<T> items) sync* {
    if (items.length <= 1) {
      yield items;
      return;
    }
    for (var i = 0; i < items.length; i++) {
      final rest = [...items]..removeAt(i);
      for (final p in _permutations(rest)) {
        yield [items[i], ...p];
      }
    }
  }
}
