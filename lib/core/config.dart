/// App-wide constants. Rename the brand here.
class AppConfig {
  static const appName = 'QuickBite';
  static const brandStart = 'Quick';
  static const brandEnd = 'Bite';
  static const tagline = 'Hot food, delivered fast';

  /// 5% GST on food, plus a small flat platform fee per order.
  static const taxRate = 0.05;
  static const platformFee = 5.0;

  /// Turns GPS coordinates into a street address ("Detect my location").
  /// OpenStreetMap's free Nominatim service suits demos and light use (max
  /// 1 request/second). For production volume, switch to a paid geocoder
  /// such as Google Maps Geocoding.
  static const reverseGeocodeUrl = 'https://nominatim.openstreetmap.org/reverse';

  /// Finds coordinates for a typed address (same service as above).
  static const geocodeSearchUrl = 'https://nominatim.openstreetmap.org/search';

  /// Countries searched for typed addresses (ISO codes, comma separated).
  static const geocodeCountries = 'in';

  /// Road route between restaurant and customer, for the tracking map.
  /// The public OSRM server is for demos; use your own OSRM, Mapbox or
  /// Google Directions in production.
  static const routeUrl = 'https://router.project-osrm.org/route/v1/driving';

  /// Snaps a point to the nearest road (same OSRM server as [routeUrl]).
  static const nearestUrl = 'https://router.project-osrm.org/nearest/v1/driving';

  /// Street map tiles. OpenStreetMap's own servers need no API key and are
  /// fine for demos and light use (attribution required; no bulk use). Before
  /// a large launch, switch to a commercial provider (MapTiler, Mapbox,
  /// Stadia or Google) by changing these three values.
  static const mapTilesUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
  static const mapTilesSubdomains = <String>[];
  static const mapAttribution = '© OpenStreetMap contributors';

  /// QuickBite AI: the Cloudflare Worker in `server/assistant-worker` that
  /// asks Claude for dish suggestions. Leave empty to use only the on-device
  /// matcher. Override at build time with --dart-define=ASSISTANT_URL=...
  static const assistantUrl = String.fromEnvironment('ASSISTANT_URL');
}
