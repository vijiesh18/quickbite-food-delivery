import 'dart:math' as math;

import '../core/geo.dart';
import '../core/location.dart';
import 'models.dart';

/// Where a delivery stands on the map: how long the trip is, how much is
/// left, and where to draw the rider. The tracking header, the map chip and
/// the rider screen all read this, so their numbers always agree.
class TripSnapshot {
  const TripSnapshot({
    required this.totalMeters,
    required this.remainingMeters,
    required this.progress,
    this.rider,
    this.live = false,
    this.toPickupMeters,
  });

  /// Restaurant → customer, by road.
  final double totalMeters;

  /// Restaurant → customer distance the rider still has to cover.
  final double remainingMeters;

  /// 0–1 along the route (after pickup).
  final double progress;

  /// Where the rider is; null when no rider is on the way yet.
  final GeoPoint? rider;

  /// [rider] comes from the rider's phone GPS (live mode).
  final bool live;

  /// Before pickup, with live GPS: how far the rider is from the restaurant.
  final double? toPickupMeters;

  /// The rider is at the customer's door.
  bool get arrived => remainingMeters < 60;
}

/// Works out the [TripSnapshot] of [o]. Uses the road [route] (restaurant →
/// customer) when known (by default, the one the map already fetched);
/// otherwise distances are estimated.
TripSnapshot tripOf(FoodOrder o, {List<GeoPoint>? route}) {
  route ??= LocationService.cachedRoute(o.restaurantPin, o.dropPin);
  final hasRoute = route != null && route.length >= 2;
  final total = hasRoute ? Geo.length(route) : o.tripKm * 1000;
  final from = o.restaurantPin, to = o.dropPin;
  final live = o.hasLiveRider ? o.riderPin : null;

  switch (o.status) {
    case OrderStatus.delivered:
      return TripSnapshot(totalMeters: total, remainingMeters: 0, progress: 1, rider: to);
    case OrderStatus.cancelled:
    case OrderStatus.placed:
      return TripSnapshot(totalMeters: total, remainingMeters: total, progress: 0);
    case OrderStatus.accepted:
    case OrderStatus.preparing:
    case OrderStatus.ready:
      if (o.riderId == null) return TripSnapshot(totalMeters: total, remainingMeters: total, progress: 0);
      if (live != null) {
        final toPickup = from == null ? null : Geo.meters(live, from) * DeliveryModel.roadFactor;
        return TripSnapshot(
          totalMeters: total,
          remainingMeters: total,
          progress: 0,
          rider: live,
          live: true,
          toPickupMeters: toPickup,
        );
      }
      // Simulated / no GPS: the rider waits at the restaurant.
      return TripSnapshot(totalMeters: total, remainingMeters: total, progress: 0, rider: from);
    case OrderStatus.pickedUp:
      if (live != null) {
        if (hasRoute) {
          final p = Geo.project(route, live);
          final remaining = math.max(0.0, total - p.alongMeters) + p.offRouteMeters * DeliveryModel.roadFactor;
          final progress = total <= 0 ? 1.0 : (p.alongMeters / total).clamp(0.0, 1.0);
          return TripSnapshot(totalMeters: total, remainingMeters: remaining, progress: progress, rider: live, live: true);
        }
        final remaining = to == null ? total * (1 - o.riderProgress) : Geo.meters(live, to) * DeliveryModel.roadFactor;
        final progress = total <= 0 ? 1.0 : (1 - remaining / total).clamp(0.0, 1.0);
        return TripSnapshot(totalMeters: total, remainingMeters: remaining, progress: progress, rider: live, live: true);
      }
      final progress = o.riderProgress.clamp(0.0, 1.0);
      return TripSnapshot(
        totalMeters: total,
        remainingMeters: total * (1 - progress),
        progress: progress,
        rider: hasRoute ? pointAlong(route, progress) : null,
      );
  }
}

/// The point [t] (0–1) of the way along [route].
GeoPoint pointAlong(List<GeoPoint> route, double t) {
  if (route.length < 2) return route.first;
  final total = Geo.length(route);
  var target = t.clamp(0.0, 1.0) * total;
  for (var i = 1; i < route.length; i++) {
    final seg = Geo.meters(route[i - 1], route[i]);
    if (target <= seg || i == route.length - 1) {
      final f = seg <= 0 ? 0.0 : (target / seg).clamp(0.0, 1.0);
      final a = route[i - 1], b = route[i];
      return (lat: a.lat + (b.lat - a.lat) * f, lng: a.lng + (b.lng - a.lng) * f);
    }
    target -= seg;
  }
  return route.last;
}

/// Riding minutes left for [meters] of road, including the handover.
int minutesLeft(double meters) =>
    meters < 60 ? 1 : DeliveryModel.rideMinutes(meters / 1000) + DeliveryModel.handoverMinutes;

/// Best estimate of minutes until the food reaches the customer.
int etaMinutes(FoodOrder o, {List<GeoPoint>? route}) {
  final trip = tripOf(o, route: route);
  final travel = DeliveryModel.travelMinutes(trip.totalMeters / 1000);
  switch (o.status) {
    case OrderStatus.placed:
      return o.prepMinutes + travel + 2;
    case OrderStatus.accepted:
      return o.prepMinutes + travel;
    case OrderStatus.preparing:
      final started = o.timeOf(OrderStatus.preparing) ?? DateTime.now();
      final elapsed = DateTime.now().difference(started).inMinutes;
      return math.max(2, o.prepMinutes - elapsed) + travel;
    case OrderStatus.ready:
      final toPickup = trip.toPickupMeters;
      final wait = toPickup == null ? 3 : (toPickup < 100 ? 1 : DeliveryModel.rideMinutes(toPickup / 1000));
      return wait + travel;
    case OrderStatus.pickedUp:
      return minutesLeft(trip.remainingMeters);
    case OrderStatus.delivered:
    case OrderStatus.cancelled:
      return 0;
  }
}

/// "850 m" / "3.2 km".
String distanceText(double meters) =>
    meters < 1000 ? '${(meters / 10).round() * 10} m' : '${(meters / 1000).toStringAsFixed(1)} km';
