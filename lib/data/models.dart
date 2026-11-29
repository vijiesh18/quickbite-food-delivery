import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/geo.dart';

export 'social_models.dart';

// ---------------------------------------------------------------------------
// Small, defensive parsers so documents written by older app versions (or by
// hand in the Firebase console) never crash the app.
// ---------------------------------------------------------------------------
double _d(Object? v, [double fallback = 0]) => v is num ? v.toDouble() : fallback;
int _i(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;
String _s(Object? v, [String fallback = '']) => v is String ? v : fallback;
double? _dn(Object? v) => v is num ? v.toDouble() : null;
String? _sn(Object? v) => v is String && v.isNotEmpty ? v : null;
bool _b(Object? v, [bool fallback = false]) => v is bool ? v : fallback;
List<String> _ls(Object? v) => v is List ? v.whereType<String>().toList() : <String>[];
Map<String, dynamic> _m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _lm(Object? v) => v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];

// ---------------------------------------------------------------------------
// Roles
// ---------------------------------------------------------------------------
enum UserRole {
  customer,
  restaurant,
  rider;

  String get label => switch (this) {
        UserRole.customer => 'Customer',
        UserRole.restaurant => 'Restaurant partner',
        UserRole.rider => 'Delivery partner',
      };

  String get blurb => switch (this) {
        UserRole.customer => 'Order from the best restaurants near you',
        UserRole.restaurant => 'Receive orders and manage your menu',
        UserRole.rider => 'Pick up and deliver orders, earn per trip',
      };

  IconData get icon => switch (this) {
        UserRole.customer => Icons.person_rounded,
        UserRole.restaurant => Icons.storefront_rounded,
        UserRole.rider => Icons.delivery_dining_rounded,
      };

  static UserRole parse(Object? v) =>
      UserRole.values.firstWhere((r) => r.name == v, orElse: () => UserRole.customer);
}

// ---------------------------------------------------------------------------
// Categories
// ---------------------------------------------------------------------------
class FoodCategory {
  const FoodCategory(this.id, this.name, this.emoji, this.color);
  final String id;
  final String name;
  final String emoji;
  final int color;
}

const kCategories = <FoodCategory>[
  FoodCategory('biryani', 'Biryani', '🍛', 0xFFFF8A3D),
  FoodCategory('burger', 'Burgers', '🍔', 0xFFFFB020),
  FoodCategory('pizza', 'Pizza', '🍕', 0xFFF0533F),
  FoodCategory('north_indian', 'North Indian', '🍲', 0xFFE0703A),
  FoodCategory('south_indian', 'South Indian', '🥞', 0xFF5B7CFA),
  FoodCategory('chinese', 'Chinese', '🥡', 0xFFB55DE0),
  FoodCategory('sushi', 'Sushi', '🍣', 0xFF1FB5A8),
  FoodCategory('rolls', 'Rolls', '🌯', 0xFFC7834F),
  FoodCategory('healthy', 'Healthy', '🥗', 0xFF3DBE6C),
  FoodCategory('dessert', 'Desserts', '🍰', 0xFFF25C9A),
  FoodCategory('drinks', 'Drinks', '🥤', 0xFF3BA4F5),
];

FoodCategory categoryById(String id) =>
    kCategories.firstWhere((c) => c.id == id, orElse: () => kCategories.first);

// ---------------------------------------------------------------------------
// Address
// ---------------------------------------------------------------------------
class Address {
  const Address({
    required this.id,
    required this.label,
    required this.line1,
    this.line2 = '',
    this.instructions = '',
    this.latitude,
    this.longitude,
  });

  final String id;
  final String label;
  final String line1;
  final String line2;
  final String instructions;

  /// GPS pin, when the address was detected from the device location.
  final double? latitude;
  final double? longitude;

  bool get hasPin => latitude != null && longitude != null;

  GeoPoint? get pin => hasPin ? (lat: latitude!, lng: longitude!) : null;

  Address withPin(double lat, double lng) =>
      Address(id: id, label: label, line1: line1, line2: line2, instructions: instructions, latitude: lat, longitude: lng);

  String get full => line2.isEmpty ? line1 : '$line1, $line2';

  IconData get icon => switch (label.toLowerCase()) {
        'home' => Icons.home_rounded,
        'work' => Icons.work_rounded,
        _ => Icons.place_rounded,
      };

  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'line1': line1,
        'line2': line2,
        'instructions': instructions,
        if (hasPin) 'lat': latitude,
        if (hasPin) 'lng': longitude,
      };

  factory Address.fromMap(Map<String, dynamic> m) => Address(
        id: _s(m['id'], 'addr'),
        label: _s(m['label'], 'Other'),
        line1: _s(m['line1']),
        line2: _s(m['line2']),
        instructions: _s(m['instructions']),
        latitude: _dn(m['lat']),
        longitude: _dn(m['lng']),
      );
}

// ---------------------------------------------------------------------------
// User
// ---------------------------------------------------------------------------
class AppUser {
  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    this.phone = '',
    this.role = UserRole.customer,
    this.restaurantId,
    this.favorites = const [],
    this.addresses = const [],
    this.allergies = const [],
    this.mealCalorieGoal = 0,
    this.weeklyProteinGoal = 0,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final UserRole role;
  final String? restaurantId;
  final List<String> favorites;
  final List<Address> addresses;

  /// Ingredients to avoid (ids from [kAllergens]); QuickBite AI never suggests
  /// dishes whose description mentions them.
  final List<String> allergies;

  /// Nutrition goals (0 = not set): calories per meal, protein per week (g).
  final int mealCalorieGoal;
  final int weeklyProteinGoal;

  String get firstName {
    final parts = name.trim().split(RegExp(r'\s+'));
    return parts.isEmpty || parts.first.isEmpty ? 'there' : parts.first;
  }

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  AppUser copyWith({
    String? name,
    String? phone,
    String? restaurantId,
    List<String>? favorites,
    List<Address>? addresses,
    List<String>? allergies,
    int? mealCalorieGoal,
    int? weeklyProteinGoal,
  }) =>
      AppUser(
        id: id,
        name: name ?? this.name,
        email: email,
        phone: phone ?? this.phone,
        role: role,
        restaurantId: restaurantId ?? this.restaurantId,
        favorites: favorites ?? this.favorites,
        addresses: addresses ?? this.addresses,
        allergies: allergies ?? this.allergies,
        mealCalorieGoal: mealCalorieGoal ?? this.mealCalorieGoal,
        weeklyProteinGoal: weeklyProteinGoal ?? this.weeklyProteinGoal,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'email': email,
        'phone': phone,
        'role': role.name,
        'restaurantId': restaurantId,
        'favorites': favorites,
        'addresses': addresses.map((a) => a.toMap()).toList(),
        'allergies': allergies,
        'mealCalorieGoal': mealCalorieGoal,
        'weeklyProteinGoal': weeklyProteinGoal,
      };

  factory AppUser.fromMap(String id, Map<String, dynamic> m) => AppUser(
        id: id,
        name: _s(m['name'], 'Guest'),
        email: _s(m['email']),
        phone: _s(m['phone']),
        role: UserRole.parse(m['role']),
        restaurantId: _sn(m['restaurantId']),
        favorites: _ls(m['favorites']),
        addresses: _lm(m['addresses']).map(Address.fromMap).toList(),
        allergies: _ls(m['allergies']),
        mealCalorieGoal: _i(m['mealCalorieGoal']),
        weeklyProteinGoal: _i(m['weeklyProteinGoal']),
      );
}

// ---------------------------------------------------------------------------
// Restaurant
// ---------------------------------------------------------------------------
class Restaurant {
  const Restaurant({
    required this.id,
    required this.name,
    this.tagline = '',
    this.cuisines = const [],
    this.rating = 4.5,
    this.ratingCount = 0,
    this.deliveryMinutes = 30,
    this.deliveryFee = 29,
    this.distanceKm = 2,
    this.emoji = '🍽️',
    this.color = 0xFFFF4B3A,
    this.isOpen = true,
    this.isPureVeg = false,
    this.ownerId,
    this.address = '',
    this.offer,
    this.latitude,
    this.longitude,
    this.prepMinutes = 0,
    this.tooFar = false,
  });

  final String id;
  final String name;
  final String tagline;
  final List<String> cuisines;
  final double rating;
  final int ratingCount;
  final int deliveryMinutes;
  final double deliveryFee;
  final double distanceKm;
  final String emoji;
  final int color;
  final bool isOpen;
  final bool isPureVeg;
  final String? ownerId;
  final String address;
  final String? offer;

  /// Pickup point on the map.
  final double? latitude;
  final double? longitude;

  /// Kitchen time for a typical order (0 = derive from [deliveryMinutes]).
  final int prepMinutes;

  /// Set by the catalog when the selected delivery address is out of range.
  /// Not stored.
  final bool tooFar;

  bool get hasPin => latitude != null && longitude != null;
  GeoPoint? get pin => hasPin ? (lat: latitude!, lng: longitude!) : null;

  /// Whether a customer can order from here right now.
  bool get canOrder => isOpen && !tooFar;

  /// Kitchen time in minutes.
  int get prep => prepMinutes > 0 ? prepMinutes : (deliveryMinutes * 0.55).round().clamp(10, 25);

  Color get colorValue => Color(color);
  String get cuisineLine => cuisines.join(' • ');
  String get etaLabel => '$deliveryMinutes-${deliveryMinutes + 5} min';
  String get distanceLabel => '${distanceKm.toStringAsFixed(1)} km';

  /// Distance, delivery time and range for delivering to [drop].
  Restaurant deliveringTo(GeoPoint drop) {
    final here = pin;
    if (here == null) return this;
    final km = DeliveryModel.roadKm(here, drop);
    return copyWith(
      distanceKm: (km * 10).round() / 10,
      deliveryMinutes: prep + DeliveryModel.travelMinutes(km),
      prepMinutes: prep,
      tooFar: km > DeliveryModel.maxDeliveryKm,
    );
  }

  Restaurant copyWith({
    bool? isOpen,
    String? ownerId,
    double? latitude,
    double? longitude,
    String? address,
    double? distanceKm,
    int? deliveryMinutes,
    int? prepMinutes,
    bool? tooFar,
  }) =>
      Restaurant(
        id: id,
        name: name,
        tagline: tagline,
        cuisines: cuisines,
        rating: rating,
        ratingCount: ratingCount,
        deliveryMinutes: deliveryMinutes ?? this.deliveryMinutes,
        deliveryFee: deliveryFee,
        distanceKm: distanceKm ?? this.distanceKm,
        emoji: emoji,
        color: color,
        isOpen: isOpen ?? this.isOpen,
        isPureVeg: isPureVeg,
        ownerId: ownerId ?? this.ownerId,
        address: address ?? this.address,
        offer: offer,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        prepMinutes: prepMinutes ?? this.prepMinutes,
        tooFar: tooFar ?? this.tooFar,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'tagline': tagline,
        'cuisines': cuisines,
        'rating': rating,
        'ratingCount': ratingCount,
        'deliveryMinutes': deliveryMinutes,
        'deliveryFee': deliveryFee,
        'distanceKm': distanceKm,
        'emoji': emoji,
        'color': color,
        'isOpen': isOpen,
        'isPureVeg': isPureVeg,
        'ownerId': ownerId,
        'address': address,
        'offer': offer,
        if (hasPin) 'lat': latitude,
        if (hasPin) 'lng': longitude,
        if (prepMinutes > 0) 'prepMinutes': prepMinutes,
      };

  factory Restaurant.fromMap(String id, Map<String, dynamic> m) => Restaurant(
        id: id,
        name: _s(m['name'], 'Restaurant'),
        tagline: _s(m['tagline']),
        cuisines: _ls(m['cuisines']),
        rating: _d(m['rating'], 4.5),
        ratingCount: _i(m['ratingCount']),
        deliveryMinutes: _i(m['deliveryMinutes'], 30),
        deliveryFee: _d(m['deliveryFee'], 29),
        distanceKm: _d(m['distanceKm'], 2),
        emoji: _s(m['emoji'], '🍽️'),
        color: _i(m['color'], 0xFFFF4B3A),
        isOpen: _b(m['isOpen'], true),
        isPureVeg: _b(m['isPureVeg']),
        ownerId: _sn(m['ownerId']),
        address: _s(m['address']),
        offer: _sn(m['offer']),
        latitude: _dn(m['lat']),
        longitude: _dn(m['lng']),
        prepMinutes: _i(m['prepMinutes']),
      );
}

// ---------------------------------------------------------------------------
// Food item
// ---------------------------------------------------------------------------
class FoodItem {
  const FoodItem({
    required this.id,
    required this.restaurantId,
    required this.name,
    this.description = '',
    required this.price,
    required this.category,
    this.emoji = '🍽️',
    this.color = 0xFFFF8A3D,
    this.rating = 4.3,
    this.ratingCount = 0,
    this.isVeg = true,
    this.isAvailable = true,
    this.isPopular = false,
    this.calories = 0,
    this.protein = 0,
    this.imageUrl,
  });

  final String id;
  final String restaurantId;
  final String name;
  final String description;
  final double price;
  final String category;
  final String emoji;
  final int color;
  final double rating;
  final int ratingCount;
  final bool isVeg;
  final bool isAvailable;
  final bool isPopular;
  final int calories;

  /// Grams of protein per portion (0 = unknown).
  final int protein;
  final String? imageUrl;

  Color get colorValue => Color(color);

  FoodItem copyWith({
    String? name,
    String? description,
    double? price,
    String? category,
    String? emoji,
    int? color,
    bool? isVeg,
    bool? isAvailable,
    bool? isPopular,
    int? calories,
    int? protein,
  }) =>
      FoodItem(
        id: id,
        restaurantId: restaurantId,
        name: name ?? this.name,
        description: description ?? this.description,
        price: price ?? this.price,
        category: category ?? this.category,
        emoji: emoji ?? this.emoji,
        color: color ?? this.color,
        rating: rating,
        ratingCount: ratingCount,
        isVeg: isVeg ?? this.isVeg,
        isAvailable: isAvailable ?? this.isAvailable,
        isPopular: isPopular ?? this.isPopular,
        calories: calories ?? this.calories,
        protein: protein ?? this.protein,
        imageUrl: imageUrl,
      );

  Map<String, dynamic> toMap() => {
        'restaurantId': restaurantId,
        'name': name,
        'description': description,
        'price': price,
        'category': category,
        'emoji': emoji,
        'color': color,
        'rating': rating,
        'ratingCount': ratingCount,
        'isVeg': isVeg,
        'isAvailable': isAvailable,
        'isPopular': isPopular,
        'calories': calories,
        'protein': protein,
        'imageUrl': imageUrl,
      };

  factory FoodItem.fromMap(String id, Map<String, dynamic> m) => FoodItem(
        id: id,
        restaurantId: _s(m['restaurantId']),
        name: _s(m['name'], 'Dish'),
        description: _s(m['description']),
        price: _d(m['price']),
        category: _s(m['category'], kCategories.first.id),
        emoji: _s(m['emoji'], '🍽️'),
        color: _i(m['color'], 0xFFFF8A3D),
        rating: _d(m['rating'], 4.3),
        ratingCount: _i(m['ratingCount']),
        isVeg: _b(m['isVeg'], true),
        isAvailable: _b(m['isAvailable'], true),
        isPopular: _b(m['isPopular']),
        calories: _i(m['calories']),
        protein: _i(m['protein']),
        imageUrl: _sn(m['imageUrl']),
      );
}

// ---------------------------------------------------------------------------
// Orders
// ---------------------------------------------------------------------------
enum OrderStatus {
  placed,
  accepted,
  preparing,
  ready,
  pickedUp,
  delivered,
  cancelled;

  bool get isActive => this != OrderStatus.delivered && this != OrderStatus.cancelled;

  /// Steps shown on the tracking timeline (cancelled is not a step).
  static const timeline = [
    OrderStatus.placed,
    OrderStatus.accepted,
    OrderStatus.preparing,
    OrderStatus.ready,
    OrderStatus.pickedUp,
    OrderStatus.delivered,
  ];

  String get label => switch (this) {
        OrderStatus.placed => 'Order placed',
        OrderStatus.accepted => 'Confirmed',
        OrderStatus.preparing => 'Preparing',
        OrderStatus.ready => 'Ready for pickup',
        OrderStatus.pickedUp => 'On the way',
        OrderStatus.delivered => 'Delivered',
        OrderStatus.cancelled => 'Cancelled',
      };

  String get headline => switch (this) {
        OrderStatus.placed => 'Waiting for the restaurant',
        OrderStatus.accepted => 'Order confirmed',
        OrderStatus.preparing => 'Your food is being prepared',
        OrderStatus.ready => 'Packed & ready for pickup',
        OrderStatus.pickedUp => 'Your order is on the way',
        OrderStatus.delivered => 'Delivered. Enjoy your meal!',
        OrderStatus.cancelled => 'This order was cancelled',
      };

  String get detail => switch (this) {
        OrderStatus.placed => 'The restaurant will confirm your order shortly.',
        OrderStatus.accepted => 'The restaurant has accepted your order.',
        OrderStatus.preparing => 'The kitchen is cooking your order fresh.',
        OrderStatus.ready => 'Your rider will pick it up any moment now.',
        OrderStatus.pickedUp => 'Your rider has picked up the food.',
        OrderStatus.delivered => 'Hope you loved it. Rate your order below.',
        OrderStatus.cancelled => 'Any amount paid online will be refunded.',
      };

  IconData get icon => switch (this) {
        OrderStatus.placed => Icons.receipt_long_rounded,
        OrderStatus.accepted => Icons.thumb_up_alt_rounded,
        OrderStatus.preparing => Icons.soup_kitchen_rounded,
        OrderStatus.ready => Icons.shopping_bag_rounded,
        OrderStatus.pickedUp => Icons.delivery_dining_rounded,
        OrderStatus.delivered => Icons.check_circle_rounded,
        OrderStatus.cancelled => Icons.cancel_rounded,
      };

  static OrderStatus parse(Object? v) =>
      OrderStatus.values.firstWhere((s) => s.name == v, orElse: () => OrderStatus.placed);
}

enum PaymentMethod {
  cod,
  upi,
  card;

  String get label => switch (this) {
        PaymentMethod.cod => 'Cash on delivery',
        PaymentMethod.upi => 'UPI',
        PaymentMethod.card => 'Credit / Debit card',
      };

  String get subtitle => switch (this) {
        PaymentMethod.cod => 'Pay the rider in cash or by scanning their QR',
        PaymentMethod.upi => 'GPay, PhonePe, Paytm or any UPI app',
        PaymentMethod.card => 'Visa, Mastercard, RuPay',
      };

  IconData get icon => switch (this) {
        PaymentMethod.cod => Icons.payments_rounded,
        PaymentMethod.upi => Icons.qr_code_2_rounded,
        PaymentMethod.card => Icons.credit_card_rounded,
      };

  static PaymentMethod parse(Object? v) =>
      PaymentMethod.values.firstWhere((p) => p.name == v, orElse: () => PaymentMethod.cod);
}

class OrderLine {
  const OrderLine({
    required this.foodId,
    required this.name,
    required this.emoji,
    required this.color,
    required this.price,
    required this.qty,
    required this.isVeg,
    this.calories = 0,
    this.protein = 0,
  });

  final String foodId;
  final String name;
  final String emoji;
  final int color;
  final double price;
  final int qty;
  final bool isVeg;

  /// Per portion, copied from the dish when ordered (0 = unknown).
  final int calories;
  final int protein;

  double get total => price * qty;

  Map<String, dynamic> toMap() => {
        'foodId': foodId,
        'name': name,
        'emoji': emoji,
        'color': color,
        'price': price,
        'qty': qty,
        'isVeg': isVeg,
        'calories': calories,
        'protein': protein,
      };

  factory OrderLine.fromMap(Map<String, dynamic> m) => OrderLine(
        foodId: _s(m['foodId']),
        name: _s(m['name'], 'Item'),
        emoji: _s(m['emoji'], '🍽️'),
        color: _i(m['color'], 0xFFFF8A3D),
        price: _d(m['price']),
        qty: _i(m['qty'], 1),
        isVeg: _b(m['isVeg'], true),
        calories: _i(m['calories']),
        protein: _i(m['protein']),
      );
}

/// Delivered by a rider, or collected by the customer (surplus deals).
enum Fulfilment {
  delivery,
  pickup;

  static Fulfilment parse(Object? v) => v == 'pickup' ? Fulfilment.pickup : Fulfilment.delivery;
}

/// One person's share of a group order.
class OrderSplit {
  const OrderSplit({required this.uid, required this.name, required this.amount});
  final String uid;
  final String name;
  final double amount;

  Map<String, dynamic> toMap() => {'uid': uid, 'name': name, 'amount': amount};
  factory OrderSplit.fromMap(Map<String, dynamic> m) =>
      OrderSplit(uid: _s(m['uid']), name: _s(m['name'], 'Friend'), amount: _d(m['amount']));
}

class FoodOrder {
  const FoodOrder({
    required this.id,
    required this.customerId,
    required this.customerName,
    required this.customerPhone,
    required this.restaurantId,
    required this.restaurantName,
    required this.restaurantEmoji,
    required this.restaurantColor,
    required this.restaurantAddress,
    this.restaurantLat,
    this.restaurantLng,
    this.restaurantOwnerId,
    this.riderId,
    this.riderName,
    this.riderPhone,
    required this.lines,
    required this.subtotal,
    required this.deliveryFee,
    required this.platformFee,
    required this.taxes,
    required this.discount,
    required this.total,
    this.promoCode,
    required this.address,
    required this.payment,
    required this.status,
    required this.createdAtMs,
    required this.statusTimes,
    this.riderProgress = 0,
    this.note = '',
    this.rating,
    this.prepMinutes = 15,
    this.travelMinutes = 15,
    this.distanceKm = 0,
    this.riderLat,
    this.riderLng,
    this.riderHeading,
    this.riderLocAtMs,
    this.fulfilment = Fulfilment.delivery,
    this.handoverCode = '',
    this.handover,
    this.proofPhoto,
    this.groupId,
    this.splits = const [],
    this.memberIds = const [],
    this.dealId,
    this.pickupUntilMs,
    this.eco = false,
  });

  final String id;
  final String customerId;
  final String customerName;
  final String customerPhone;
  final String restaurantId;
  final String restaurantName;
  final String restaurantEmoji;
  final int restaurantColor;
  final String restaurantAddress;

  /// Pickup pin (copied from the restaurant when the order is placed).
  final double? restaurantLat;
  final double? restaurantLng;
  final String? restaurantOwnerId;
  final String? riderId;
  final String? riderName;
  final String? riderPhone;
  final List<OrderLine> lines;
  final double subtotal;
  final double deliveryFee;
  final double platformFee;
  final double taxes;
  final double discount;
  final double total;
  final String? promoCode;
  final Address address;
  final PaymentMethod payment;
  final OrderStatus status;
  final int createdAtMs;
  final Map<String, int> statusTimes;
  final double riderProgress;
  final String note;
  final int? rating;
  final int prepMinutes;
  final int travelMinutes;

  /// Road distance from the restaurant to the customer, worked out at checkout.
  final double distanceKm;

  /// The rider's last GPS position (live mode), its heading and when it was sent.
  final double? riderLat;
  final double? riderLng;
  final double? riderHeading;
  final int? riderLocAtMs;

  /// Delivery (rider) or collection at the restaurant (surplus deals).
  final Fulfilment fulfilment;

  /// 4-digit code the customer gives the rider (or the restaurant, for a
  /// pickup) to confirm they received the order.
  final String handoverCode;

  /// How the handover was confirmed: 'otp', 'photo' or 'code'.
  final String? handover;

  /// Small JPEG (base64) the rider took as proof, when the customer was away.
  final String? proofPhoto;

  /// Set when this order came from a group cart.
  final String? groupId;
  final List<OrderSplit> splits;

  /// Everyone who can see this order (the host and group members).
  final List<String> memberIds;

  /// Surplus deal reserved by this pickup order.
  final String? dealId;
  final int? pickupUntilMs;

  /// Eco delivery: cheaper, and the rider may carry another eco order on the
  /// same trip.
  final bool eco;

  bool get isPickup => fulfilment == Fulfilment.pickup;
  bool get isGroup => groupId != null && splits.isNotEmpty;

  /// Steps for this kind of order (a pickup has no "On the way").
  List<OrderStatus> get timeline =>
      isPickup ? OrderStatus.timeline.where((s) => s != OrderStatus.pickedUp).toList() : OrderStatus.timeline;

  String labelOf(OrderStatus s) => isPickup
      ? switch (s) {
          OrderStatus.ready => 'Ready to collect',
          OrderStatus.delivered => 'Collected',
          _ => s.label,
        }
      : s.label;

  String get headline => isPickup
      ? switch (status) {
          OrderStatus.ready => 'Ready! Collect it before it closes',
          OrderStatus.delivered => 'Collected. Thanks for saving food! 🌱',
          _ => status.headline,
        }
      : status.headline;

  String get detail => isPickup
      ? switch (status) {
          OrderStatus.placed => 'The restaurant will confirm your reservation shortly.',
          OrderStatus.ready => 'Show your pickup code at the counter.',
          OrderStatus.delivered => 'This meal was saved from going to waste.',
          _ => status.detail,
        }
      : status.detail;

  GeoPoint? get restaurantPin =>
      restaurantLat != null && restaurantLng != null ? (lat: restaurantLat!, lng: restaurantLng!) : null;
  GeoPoint? get dropPin => address.pin;
  GeoPoint? get riderPin => riderLat != null && riderLng != null ? (lat: riderLat!, lng: riderLng!) : null;

  /// How old the rider's last GPS position is (null if never shared).
  Duration? get riderLocAge => riderLocAtMs == null || riderPin == null
      ? null
      : DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(riderLocAtMs!));

  /// The rider is sharing GPS right now (an update within the last 2 minutes).
  bool get hasLiveRider {
    final age = riderLocAge;
    return age != null && age < const Duration(minutes: 2) && riderId != null && status.isActive;
  }

  /// Road distance of the trip in km: from checkout, else estimated.
  double get tripKm {
    if (distanceKm > 0) return distanceKm;
    final a = restaurantPin, b = dropPin;
    if (a != null && b != null) return DeliveryModel.roadKm(a, b);
    return math.max(0.5, (travelMinutes - DeliveryModel.handoverMinutes) / 60 * DeliveryModel.kmPerHour);
  }

  DateTime get createdAt => DateTime.fromMillisecondsSinceEpoch(createdAtMs);
  int get itemCount => lines.fold(0, (sum, l) => sum + l.qty);
  Color get restaurantColorValue => Color(restaurantColor);

  /// Both ends of the trip are pinned, so a real map can be drawn.
  bool get hasRoutePins => restaurantLat != null && restaurantLng != null && address.hasPin;

  /// What a delivery partner earns for this trip.
  double get riderPayout => math.max(35, deliveryFee + 20).toDouble();

  String get itemsSummary => lines.map((l) => '${l.qty} × ${l.name}').join(', ');

  DateTime? timeOf(OrderStatus s) {
    final ms = statusTimes[s.name];
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  FoodOrder copyWith({
    OrderStatus? status,
    String? riderId,
    String? riderName,
    String? riderPhone,
    double? riderProgress,
    int? rating,
    Map<String, int>? statusTimes,
    double? riderLat,
    double? riderLng,
    double? riderHeading,
    int? riderLocAtMs,
    String? handover,
    String? proofPhoto,
  }) =>
      FoodOrder(
        id: id,
        customerId: customerId,
        customerName: customerName,
        customerPhone: customerPhone,
        restaurantId: restaurantId,
        restaurantName: restaurantName,
        restaurantEmoji: restaurantEmoji,
        restaurantColor: restaurantColor,
        restaurantAddress: restaurantAddress,
        restaurantLat: restaurantLat,
        restaurantLng: restaurantLng,
        restaurantOwnerId: restaurantOwnerId,
        riderId: riderId ?? this.riderId,
        riderName: riderName ?? this.riderName,
        riderPhone: riderPhone ?? this.riderPhone,
        lines: lines,
        subtotal: subtotal,
        deliveryFee: deliveryFee,
        platformFee: platformFee,
        taxes: taxes,
        discount: discount,
        total: total,
        promoCode: promoCode,
        address: address,
        payment: payment,
        status: status ?? this.status,
        createdAtMs: createdAtMs,
        statusTimes: statusTimes ?? this.statusTimes,
        riderProgress: riderProgress ?? this.riderProgress,
        note: note,
        rating: rating ?? this.rating,
        prepMinutes: prepMinutes,
        travelMinutes: travelMinutes,
        distanceKm: distanceKm,
        riderLat: riderLat ?? this.riderLat,
        riderLng: riderLng ?? this.riderLng,
        riderHeading: riderHeading ?? this.riderHeading,
        riderLocAtMs: riderLocAtMs ?? this.riderLocAtMs,
        fulfilment: fulfilment,
        handoverCode: handoverCode,
        handover: handover ?? this.handover,
        proofPhoto: proofPhoto ?? this.proofPhoto,
        groupId: groupId,
        splits: splits,
        memberIds: memberIds,
        dealId: dealId,
        pickupUntilMs: pickupUntilMs,
        eco: eco,
      );

  /// Returns a copy moved to [next], stamping the time of the change.
  FoodOrder advancedTo(OrderStatus next, {int? atMs}) => copyWith(
        status: next,
        riderProgress: next == OrderStatus.delivered ? 1 : null,
        statusTimes: {...statusTimes, next.name: atMs ?? DateTime.now().millisecondsSinceEpoch},
      );

  Map<String, dynamic> toMap() => {
        'customerId': customerId,
        'customerName': customerName,
        'customerPhone': customerPhone,
        'restaurantId': restaurantId,
        'restaurantName': restaurantName,
        'restaurantEmoji': restaurantEmoji,
        'restaurantColor': restaurantColor,
        'restaurantAddress': restaurantAddress,
        'restaurantLat': restaurantLat,
        'restaurantLng': restaurantLng,
        'restaurantOwnerId': restaurantOwnerId,
        'riderId': riderId,
        'riderName': riderName,
        'riderPhone': riderPhone,
        'lines': lines.map((l) => l.toMap()).toList(),
        'subtotal': subtotal,
        'deliveryFee': deliveryFee,
        'platformFee': platformFee,
        'taxes': taxes,
        'discount': discount,
        'total': total,
        'promoCode': promoCode,
        'address': address.toMap(),
        'payment': payment.name,
        'status': status.name,
        'createdAt': createdAtMs,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
        'statusTimes': statusTimes,
        'riderProgress': riderProgress,
        'note': note,
        'rating': rating,
        'prepMinutes': prepMinutes,
        'travelMinutes': travelMinutes,
        'distanceKm': distanceKm,
        'riderLat': riderLat,
        'riderLng': riderLng,
        'riderHeading': riderHeading,
        'riderLocAt': riderLocAtMs,
        'fulfilment': fulfilment.name,
        'handoverCode': handoverCode,
        'handover': handover,
        'proofPhoto': proofPhoto,
        'groupId': groupId,
        'splits': splits.map((x) => x.toMap()).toList(),
        'memberIds': memberIds.isEmpty ? [customerId] : memberIds,
        'dealId': dealId,
        'pickupUntil': pickupUntilMs,
        'eco': eco,
      };

  factory FoodOrder.fromMap(String id, Map<String, dynamic> m) => FoodOrder(
        id: id,
        customerId: _s(m['customerId']),
        customerName: _s(m['customerName'], 'Customer'),
        customerPhone: _s(m['customerPhone']),
        restaurantId: _s(m['restaurantId']),
        restaurantName: _s(m['restaurantName'], 'Restaurant'),
        restaurantEmoji: _s(m['restaurantEmoji'], '🍽️'),
        restaurantColor: _i(m['restaurantColor'], 0xFFFF4B3A),
        restaurantAddress: _s(m['restaurantAddress']),
        restaurantLat: _dn(m['restaurantLat']),
        restaurantLng: _dn(m['restaurantLng']),
        restaurantOwnerId: _sn(m['restaurantOwnerId']),
        riderId: _sn(m['riderId']),
        riderName: _sn(m['riderName']),
        riderPhone: _sn(m['riderPhone']),
        lines: _lm(m['lines']).map(OrderLine.fromMap).toList(),
        subtotal: _d(m['subtotal']),
        deliveryFee: _d(m['deliveryFee']),
        platformFee: _d(m['platformFee']),
        taxes: _d(m['taxes']),
        discount: _d(m['discount']),
        total: _d(m['total']),
        promoCode: _sn(m['promoCode']),
        address: Address.fromMap(_m(m['address'])),
        payment: PaymentMethod.parse(m['payment']),
        status: OrderStatus.parse(m['status']),
        createdAtMs: _i(m['createdAt'], DateTime.now().millisecondsSinceEpoch),
        statusTimes: _m(m['statusTimes']).map((k, v) => MapEntry(k, _i(v))),
        riderProgress: _d(m['riderProgress']).clamp(0, 1).toDouble(),
        note: _s(m['note']),
        rating: m['rating'] is num ? (m['rating'] as num).toInt() : null,
        prepMinutes: _i(m['prepMinutes'], 15),
        travelMinutes: _i(m['travelMinutes'], 15),
        distanceKm: _d(m['distanceKm']),
        riderLat: _dn(m['riderLat']),
        riderLng: _dn(m['riderLng']),
        riderHeading: _dn(m['riderHeading']),
        riderLocAtMs: m['riderLocAt'] is num ? (m['riderLocAt'] as num).toInt() : null,
        fulfilment: Fulfilment.parse(m['fulfilment']),
        handoverCode: _s(m['handoverCode']),
        handover: _sn(m['handover']),
        proofPhoto: _sn(m['proofPhoto']),
        groupId: _sn(m['groupId']),
        splits: _lm(m['splits']).map(OrderSplit.fromMap).toList(),
        memberIds: _ls(m['memberIds']),
        dealId: _sn(m['dealId']),
        pickupUntilMs: m['pickupUntil'] is num ? (m['pickupUntil'] as num).toInt() : null,
        eco: _b(m['eco']),
      );
}

// ---------------------------------------------------------------------------
// Allergens (matched against dish names and descriptions)
// ---------------------------------------------------------------------------
class Allergen {
  const Allergen(this.id, this.label, this.emoji, this.words);
  final String id;
  final String label;
  final String emoji;

  /// Words in a dish's name or description that suggest it contains this.
  final List<String> words;
}

const kAllergens = <Allergen>[
  Allergen('nuts', 'Nuts', '🥜', ['nut', 'cashew', 'almond', 'peanut', 'pista', 'walnut', 'praline', 'kaju', 'badam']),
  Allergen('dairy', 'Dairy', '🥛', ['milk', 'cream', 'butter', 'cheese', 'paneer', 'ghee', 'yogurt', 'curd', 'raita', 'mozzarella', 'cheddar', 'parmesan', 'mascarpone', 'ice cream', 'gelato', 'latte', 'makhani', 'shake', 'malai', 'khoya']),
  Allergen('gluten', 'Gluten', '🌾', ['wheat', 'naan', 'bread', 'bun', 'brioche', 'pizza', 'crust', 'noodle', 'pasta', 'waffle', 'pastry', 'cake', 'brownie', 'panko', 'wrap', 'roti', 'semolina', 'rava', 'cookie', 'oreo', 'granola', 'breadstick', 'ramen', 'momo', 'dumpling', 'ladyfinger']),
  Allergen('egg', 'Egg', '🥚', ['egg', 'mayo', 'omelette', 'katsu', 'tiramisu']),
  Allergen('seafood', 'Fish & seafood', '🐟', ['fish', 'salmon', 'tuna', 'prawn', 'shrimp', 'crab', 'seafood', 'nori', 'sushi']),
  Allergen('soy', 'Soy', '🫘', ['soy', 'tofu', 'miso', 'edamame']),
];

Allergen? allergenById(String id) {
  for (final a in kAllergens) {
    if (a.id == id) return a;
  }
  return null;
}

/// The allergens (from [avoid]) that [food] seems to contain, going by its
/// name and description. A hint, not a guarantee: kitchens can't promise this.
List<Allergen> allergensIn(FoodItem food, Iterable<String> avoid) {
  final text = '${food.name} ${food.description}'.toLowerCase();
  return [
    for (final id in avoid)
      if (allergenById(id) case final a? when a.words.any(text.contains)) a,
  ];
}

// ---------------------------------------------------------------------------
// Promo codes
// ---------------------------------------------------------------------------
class Promo {
  const Promo({
    required this.code,
    required this.title,
    required this.description,
    this.percent = 0,
    this.flat = 0,
    this.maxDiscount = 0,
    this.minOrder = 0,
    this.freeDelivery = false,
    this.emoji = '🎁',
    this.color = 0xFFFF4B3A,
  });

  final String code;
  final String title;
  final String description;
  final double percent;
  final double flat;
  final double maxDiscount;
  final double minOrder;
  final bool freeDelivery;
  final String emoji;
  final int color;

  bool isEligible(double subtotal) => subtotal >= minOrder;

  /// Discount on the food subtotal (free delivery is applied separately).
  double discountFor(double subtotal) {
    if (!isEligible(subtotal)) return 0;
    var d = flat + subtotal * percent / 100;
    if (maxDiscount > 0) d = math.min(d, maxDiscount);
    return math.min(d, subtotal);
  }
}

const kPromos = <Promo>[
  Promo(
    code: 'WELCOME50',
    title: '50% OFF',
    description: '50% off up to ₹100 on orders above ₹199',
    percent: 50,
    maxDiscount: 100,
    minOrder: 199,
    emoji: '🎉',
    color: 0xFFFF4B3A,
  ),
  Promo(
    code: 'FLAT75',
    title: '₹75 OFF',
    description: 'Flat ₹75 off on orders above ₹399',
    flat: 75,
    minOrder: 399,
    emoji: '💸',
    color: 0xFF5B7CFA,
  ),
  Promo(
    code: 'FREEDEL',
    title: 'FREE DELIVERY',
    description: 'Free delivery on orders above ₹249',
    freeDelivery: true,
    minOrder: 249,
    emoji: '🛵',
    color: 0xFF1FB5A8,
  ),
];

Promo? promoByCode(String code) {
  final c = code.trim().toUpperCase();
  for (final p in kPromos) {
    if (p.code == c) return p;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Reviews (sample content for the food details "Reviews" tab)
// ---------------------------------------------------------------------------
class Review {
  const Review(this.author, this.rating, this.text, this.daysAgo);
  final String author;
  final int rating;
  final String text;
  final int daysAgo;
}

const _reviewPool = <Review>[
  Review('Aisha K.', 5, 'Arrived piping hot and the portion was generous. Will order again!', 2),
  Review('Rahul V.', 4, 'Really tasty. Packaging was neat and nothing spilled.', 4),
  Review('Meera S.', 5, 'Exactly like eating at the restaurant. Loved it.', 6),
  Review('Karthik R.', 4, 'Good flavours, slightly spicy for me but still great.', 9),
  Review('Neha P.', 5, 'My go-to comfort food. Delivery was super quick too.', 12),
  Review('Imran A.', 3, 'Decent, but I have had better from this place before.', 15),
  Review('Sneha D.', 5, 'Fresh, well seasoned and worth every rupee.', 21),
];

List<Review> sampleReviewsFor(FoodItem f) {
  final start = f.id.codeUnits.fold<int>(0, (a, b) => a + b) % _reviewPool.length;
  return List.generate(4, (i) => _reviewPool[(start + i) % _reviewPool.length]);
}
