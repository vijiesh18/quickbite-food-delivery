import 'dart:math' as math;

/// A latitude/longitude pair (degrees).
typedef GeoPoint = ({double lat, double lng});

/// Distance and position maths shared by the catalog, checkout, tracking map
/// and the rider's GPS sharing. Pure Dart, so it is easy to test.
class Geo {
  const Geo._();

  static const _earthRadius = 6371008.8; // metres

  /// Great-circle ("as the crow flies") distance in metres.
  static double meters(GeoPoint a, GeoPoint b) {
    final dLat = _rad(b.lat - a.lat);
    final dLng = _rad(b.lng - a.lng);
    final h = math.pow(math.sin(dLat / 2), 2) +
        math.cos(_rad(a.lat)) * math.cos(_rad(b.lat)) * math.pow(math.sin(dLng / 2), 2);
    return 2 * _earthRadius * math.asin(math.min(1, math.sqrt(h)));
  }

  static double _rad(double deg) => deg * math.pi / 180;

  /// Where [p] sits along the polyline [route]: the closest point on it, the
  /// metres travelled along the route up to that point, and how far [p] is
  /// from the route.
  static ({GeoPoint point, int segment, double alongMeters, double offRouteMeters}) project(
    List<GeoPoint> route,
    GeoPoint p,
  ) {
    if (route.length < 2) {
      final only = route.isEmpty ? p : route.first;
      return (point: only, segment: 0, alongMeters: 0, offRouteMeters: meters(only, p));
    }
    // Work in a local flat projection (metres), accurate at city scale.
    final cosLat = math.cos(_rad(p.lat));
    const mPerDeg = 111320.0;
    double x(GeoPoint q) => (q.lng - p.lng) * mPerDeg * cosLat;
    double y(GeoPoint q) => (q.lat - p.lat) * mPerDeg;

    var best = double.infinity;
    var bestSeg = 0;
    var bestT = 0.0;
    for (var i = 0; i < route.length - 1; i++) {
      final ax = x(route[i]), ay = y(route[i]);
      final bx = x(route[i + 1]), by = y(route[i + 1]);
      final dx = bx - ax, dy = by - ay;
      final len2 = dx * dx + dy * dy;
      final t = len2 == 0 ? 0.0 : ((-ax) * dx + (-ay) * dy) / len2;
      final tc = t.clamp(0.0, 1.0);
      final cx = ax + dx * tc, cy = ay + dy * tc;
      final d2 = cx * cx + cy * cy;
      if (d2 < best) {
        best = d2;
        bestSeg = i;
        bestT = tc;
      }
    }
    final a = route[bestSeg], b = route[bestSeg + 1];
    final point = (lat: a.lat + (b.lat - a.lat) * bestT, lng: a.lng + (b.lng - a.lng) * bestT);
    var along = 0.0;
    for (var i = 0; i < bestSeg; i++) {
      along += meters(route[i], route[i + 1]);
    }
    along += meters(a, point);
    return (point: point, segment: bestSeg, alongMeters: along, offRouteMeters: math.sqrt(best));
  }

  /// Total length of a polyline in metres.
  static double length(List<GeoPoint> route) {
    var total = 0.0;
    for (var i = 1; i < route.length; i++) {
      total += meters(route[i - 1], route[i]);
    }
    return total;
  }
}

/// How delivery distance turns into delivery time. One model is used
/// everywhere (restaurant cards, checkout, tracking header and map), so the
/// numbers always agree.
class DeliveryModel {
  const DeliveryModel._();

  /// City roads are roughly 30% longer than the straight line.
  static const roadFactor = 1.3;

  /// Average two-wheeler speed in city traffic.
  static const kmPerHour = 20.0;

  /// Parking, walking up and handing over the order.
  static const handoverMinutes = 2;

  /// Restaurants farther than this (by road) do not deliver to an address.
  static const maxDeliveryKm = 12.0;

  /// Estimated road distance (km) between two points.
  static double roadKm(GeoPoint a, GeoPoint b) => Geo.meters(a, b) / 1000 * roadFactor;

  /// Riding time for [km] of road, in whole minutes (at least 1).
  static int rideMinutes(double km) => math.max(1, (km / kmPerHour * 60).ceil());

  /// Riding time plus handover.
  static int travelMinutes(double km) => rideMinutes(km) + handoverMinutes;
}
