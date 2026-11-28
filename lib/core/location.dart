import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import 'config.dart';

/// Why the current location could not be read.
enum LocationProblem {
  /// The phone's location service (GPS) is switched off.
  serviceOff,

  /// The user declined the permission prompt (it can be asked again).
  denied,

  /// The permission is blocked; only the system/browser settings can change it.
  blocked,

  /// No GPS fix in time.
  timeout,

  /// Anything else (no GPS hardware, browser without geolocation, ...).
  unavailable,
}

class LocationException implements Exception {
  const LocationException(this.problem);
  final LocationProblem problem;

  String get message => switch (problem) {
        LocationProblem.serviceOff => 'Your location (GPS) is turned off. Turn it on to detect your address.',
        LocationProblem.denied => 'Location permission was not given. You can type your address instead.',
        LocationProblem.blocked => kIsWeb
            ? 'Location is blocked for this site. Allow it in your browser\'s site settings, then try again.'
            : 'Location permission is turned off for QuickBite. Allow it in app settings, then try again.',
        LocationProblem.timeout => "Couldn't get a GPS fix. Move near a window or outdoors and try again.",
        LocationProblem.unavailable => "Location isn't available on this device. Please type your address.",
      };

  /// Whether a settings screen can fix it (not possible from a web page).
  bool get canOpenSettings => !kIsWeb && (problem == LocationProblem.serviceOff || problem == LocationProblem.blocked);

  @override
  String toString() => message;
}

/// A GPS position plus the street address found for it (if any).
class DetectedLocation {
  const DetectedLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    this.line1 = '',
    this.line2 = '',
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;

  /// House number / building, when the map data has it.
  final String line1;

  /// Street, area, city and PIN code.
  final String line2;

  bool get hasAddress => line2.isNotEmpty;

  /// Phones on "approximate location" report accuracy in kilometres.
  bool get isApproximate => accuracyMeters > 150;
}

/// Reads the device position (GPS / network / browser) and turns it into a
/// postal address.
class LocationService {
  const LocationService._();

  /// Current position, asking for permission if needed.
  static Future<Position> currentPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationException(LocationProblem.serviceOff);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const LocationException(LocationProblem.blocked);
      }
      if (permission == LocationPermission.denied) {
        throw const LocationException(LocationProblem.denied);
      }
      try {
        return await _fix();
      } on LocationServiceDisabledException {
        // On Android, declining Google's "Location Accuracy" prompt is reported
        // as "location off" even though GPS is on: retry with plain GPS.
        if (_isAndroid && await Geolocator.isLocationServiceEnabled()) return await _fix(plainGps: true);
        rethrow;
      }
    } on LocationException {
      rethrow;
    } on TimeoutException {
      // Fall back to the last fix the phone already has, if it is recent.
      final last = kIsWeb ? null : await Geolocator.getLastKnownPosition();
      if (last != null && DateTime.now().difference(last.timestamp) < const Duration(minutes: 5)) return last;
      throw const LocationException(LocationProblem.timeout);
    } on PermissionDeniedException {
      throw const LocationException(LocationProblem.blocked);
    } on LocationServiceDisabledException {
      throw const LocationException(LocationProblem.serviceOff);
    } catch (e) {
      debugPrint('Location error: $e');
      throw const LocationException(LocationProblem.unavailable);
    }
  }

  static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// One position fix. The time limit is generous because it also covers any
  /// system prompt the user is reading.
  static Future<Position> _fix({bool plainGps = false}) {
    const limit = Duration(seconds: 45);
    return Geolocator.getCurrentPosition(
      locationSettings: _isAndroid
          ? AndroidSettings(accuracy: LocationAccuracy.best, timeLimit: limit, forceLocationManager: plainGps)
          : const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: limit),
    );
  }

  /// Detects the current position and looks up its address. The address is
  /// best-effort: if the lookup fails, the coordinates are still returned.
  static Future<DetectedLocation> detect() async {
    final pos = await currentPosition();
    final address = await reverseGeocode(pos.latitude, pos.longitude);
    return DetectedLocation(
      latitude: pos.latitude,
      longitude: pos.longitude,
      accuracyMeters: pos.accuracy,
      line1: address?.line1 ?? '',
      line2: address?.line2 ?? '',
    );
  }

  /// Address for a coordinate, via OpenStreetMap Nominatim ([AppConfig.reverseGeocodeUrl]).
  static Future<({String line1, String line2})?> reverseGeocode(double lat, double lng) async {
    final uri = Uri.parse(AppConfig.reverseGeocodeUrl).replace(queryParameters: {
      'format': 'jsonv2',
      'lat': lat.toStringAsFixed(6),
      'lon': lng.toStringAsFixed(6),
      'zoom': '18',
      'addressdetails': '1',
    });
    try {
      // Browsers send their own User-Agent; apps must identify themselves.
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! Map<String, dynamic>) return null;
      return parseNominatim(body);
    } catch (e) {
      debugPrint('Reverse geocoding failed: $e');
      return null;
    }
  }

  /// Coordinates for a typed address, or null if it can't be found.
  static Future<({double latitude, double longitude})?> geocode(String query) async {
    final q = query.trim().replaceAll(RegExp(r'^,\s*|\s*,$'), '');
    if (q.length < 3) return null;
    final uri = Uri.parse(AppConfig.geocodeSearchUrl).replace(queryParameters: {
      'format': 'jsonv2',
      'q': q,
      'limit': '1',
      'countrycodes': AppConfig.geocodeCountries,
    });
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is! List || body.isEmpty || body.first is! Map) return null;
      final hit = body.first as Map;
      final lat = double.tryParse('${hit['lat']}');
      final lng = double.tryParse('${hit['lon']}');
      return lat == null || lng == null ? null : (latitude: lat, longitude: lng);
    } catch (e) {
      debugPrint('Geocoding failed: $e');
      return null;
    }
  }

  /// Road route between two points: the path to draw plus distance (metres)
  /// and driving time (seconds). Null if no route service is reachable.
  static Future<({List<(double, double)> points, double meters, double seconds})?> route(
    (double, double) from,
    (double, double) to,
  ) async {
    final key = '${from.$1},${from.$2}>${to.$1},${to.$2}';
    final cached = _routeCache[key];
    if (cached != null) return cached;
    final uri = Uri.parse('${AppConfig.routeUrl}/${from.$2},${from.$1};${to.$2},${to.$1}')
        .replace(queryParameters: {'overview': 'full', 'geometries': 'geojson'});
    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final routes = body is Map ? body['routes'] : null;
      if (routes is! List || routes.isEmpty) return null;
      final r = routes.first as Map;
      final coords = (r['geometry'] as Map)['coordinates'] as List;
      final result = (
        points: [for (final c in coords) ((c[1] as num).toDouble(), (c[0] as num).toDouble())],
        meters: (r['distance'] as num).toDouble(),
        seconds: (r['duration'] as num).toDouble(),
      );
      if (result.points.length < 2) return null;
      _routeCache[key] = result;
      return result;
    } catch (e) {
      debugPrint('Routing failed: $e');
      return null;
    }
  }

  static final _routeCache = <String, ({List<(double, double)> points, double meters, double seconds})>{};

  static Map<String, String> get _headers => {
        'Accept-Language': 'en',
        if (!kIsWeb) 'User-Agent': '${AppConfig.appName}/1.0 (food delivery app)',
      };

  /// Splits a Nominatim reply into "house/building" and "street, area, city PIN".
  @visibleForTesting
  static ({String line1, String line2})? parseNominatim(Map<String, dynamic> body) {
    final a = body['address'];
    if (a is! Map) {
      final name = body['display_name'];
      return name is String && name.isNotEmpty ? (line1: '', line2: name) : null;
    }
    String? pick(List<String> keys) {
      for (final k in keys) {
        final v = a[k];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return null;
    }

    final house = pick(['house_number']);
    final building = pick(['building', 'amenity', 'shop', 'office', 'tourism']);
    final road = pick(['road', 'pedestrian', 'footway', 'street']);
    final area = pick(['neighbourhood', 'residential', 'quarter', 'hamlet']);
    final suburb = pick(['suburb', 'city_district']);
    final city = pick(['city', 'town', 'village', 'municipality', 'county', 'state_district']);
    final postcode = pick(['postcode']);

    final line1Parts = <String>[?house, ?building];
    final parts = <String>[];
    for (final p in [road, area, suburb, city]) {
      if (p != null && !parts.contains(p)) parts.add(p);
    }
    var line2 = parts.join(', ');
    if (postcode != null) line2 = line2.isEmpty ? postcode : '$line2 $postcode';
    if (line2.isEmpty) {
      final name = body['display_name'];
      if (name is String) line2 = name;
    }
    if (line2.isEmpty && line1Parts.isEmpty) return null;
    return (line1: line1Parts.join(', '), line2: line2);
  }
}
