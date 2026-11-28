import 'dart:math' as math;

import '../core/geo.dart';
import 'models.dart';

// Defensive parsers (same idea as in models.dart).
double _d(Object? v, [double fallback = 0]) => v is num ? v.toDouble() : fallback;
int _i(Object? v, [int fallback = 0]) => v is num ? v.toInt() : fallback;
String _s(Object? v, [String fallback = '']) => v is String ? v : fallback;
double? _dn(Object? v) => v is num ? v.toDouble() : null;
String? _sn(Object? v) => v is String && v.isNotEmpty ? v : null;
bool _b(Object? v, [bool fallback = false]) => v is bool ? v : fallback;
Map<String, dynamic> _m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _lm(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : [];

final _rand = math.Random();

/// A random 4-digit code, used for delivery handover and pickup.
String newHandoverCode() => (1000 + _rand.nextInt(9000)).toString();

// ---------------------------------------------------------------------------
// Customer <-> rider chat
// ---------------------------------------------------------------------------
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.fromId,
    required this.fromRole,
    required this.text,
    required this.atMs,
  });

  final String id;
  final String fromId;
  final UserRole fromRole;
  final String text;
  final int atMs;

  DateTime get at => DateTime.fromMillisecondsSinceEpoch(atMs);

  Map<String, dynamic> toMap() => {'fromId': fromId, 'fromRole': fromRole.name, 'text': text, 'at': atMs};

  factory ChatMessage.fromMap(String id, Map<String, dynamic> m) => ChatMessage(
        id: id,
        fromId: _s(m['fromId']),
        fromRole: UserRole.parse(m['fromRole']),
        text: _s(m['text']),
        atMs: _i(m['at'], DateTime.now().millisecondsSinceEpoch),
      );
}

/// One-tap replies in the delivery chat.
const kCustomerQuickReplies = [
  'Please ring the bell 🔔',
  'Leave it at the door 🚪',
  "I'm coming down 🏃",
  'Call me when you arrive 📞',
];

const kRiderQuickReplies = [
  "I'm at the restaurant 🍳",
  'Picked up, on my way! 🛵',
  "I've arrived 📍",
  "Can't find the address, please call 📞",
];

// ---------------------------------------------------------------------------
// Group order & split bill
// ---------------------------------------------------------------------------
enum GroupStatus { open, ordered, cancelled }

class GroupItem {
  const GroupItem({
    required this.uid,
    required this.userName,
    required this.foodId,
    required this.name,
    required this.price,
    required this.qty,
    this.emoji = '🍽️',
    this.color = 0xFFFF8A3D,
    this.isVeg = true,
  });

  final String uid;
  final String userName;
  final String foodId;
  final String name;
  final double price;
  final int qty;
  final String emoji;
  final int color;
  final bool isVeg;

  double get total => price * qty;

  GroupItem withQty(int q) => GroupItem(
        uid: uid,
        userName: userName,
        foodId: foodId,
        name: name,
        price: price,
        qty: q,
        emoji: emoji,
        color: color,
        isVeg: isVeg,
      );

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'userName': userName,
        'foodId': foodId,
        'name': name,
        'price': price,
        'qty': qty,
        'emoji': emoji,
        'color': color,
        'isVeg': isVeg,
      };

  factory GroupItem.fromMap(Map<String, dynamic> m) => GroupItem(
        uid: _s(m['uid']),
        userName: _s(m['userName'], 'Friend'),
        foodId: _s(m['foodId']),
        name: _s(m['name'], 'Dish'),
        price: _d(m['price']),
        qty: _i(m['qty'], 1),
        emoji: _s(m['emoji'], '🍽️'),
        color: _i(m['color'], 0xFFFF8A3D),
        isVeg: _b(m['isVeg'], true),
      );
}

/// A shared cart several people fill at once; the host places one order and
/// the bill is split by what each person added.
class GroupCart {
  const GroupCart({
    required this.code,
    required this.hostId,
    required this.hostName,
    required this.restaurantId,
    required this.restaurantName,
    this.restaurantEmoji = '🍽️',
    this.status = GroupStatus.open,
    this.members = const {},
    this.items = const [],
    this.paid = const {},
    this.hostUpi = '',
    this.orderId,
    required this.createdAtMs,
  });

  final String code;
  final String hostId;
  final String hostName;
  final String restaurantId;
  final String restaurantName;
  final String restaurantEmoji;
  final GroupStatus status;

  /// uid -> display name.
  final Map<String, String> members;
  final List<GroupItem> items;

  /// uid -> has paid the host their share.
  final Map<String, bool> paid;

  /// The host's UPI ID, so friends can pay their share in one tap.
  final String hostUpi;
  final String? orderId;
  final int createdAtMs;

  bool get isOpen => status == GroupStatus.open;
  int qtyOf(String uid, String foodId) =>
      items.where((i) => i.uid == uid && i.foodId == foodId).fold(0, (s, i) => s + i.qty);
  List<GroupItem> itemsOf(String uid) => items.where((i) => i.uid == uid).toList();
  double subtotalOf(String uid) => itemsOf(uid).fold(0.0, (s, i) => s + i.total);
  double get subtotal => items.fold(0.0, (s, i) => s + i.total);

  /// The web link friends open to join.
  String get shareLink => 'https://food-delivery-app-48893.web.app/?group=$code';

  GroupCart copyWith({
    GroupStatus? status,
    Map<String, String>? members,
    List<GroupItem>? items,
    Map<String, bool>? paid,
    String? hostUpi,
    String? orderId,
  }) =>
      GroupCart(
        code: code,
        hostId: hostId,
        hostName: hostName,
        restaurantId: restaurantId,
        restaurantName: restaurantName,
        restaurantEmoji: restaurantEmoji,
        status: status ?? this.status,
        members: members ?? this.members,
        items: items ?? this.items,
        paid: paid ?? this.paid,
        hostUpi: hostUpi ?? this.hostUpi,
        orderId: orderId ?? this.orderId,
        createdAtMs: createdAtMs,
      );

  /// Sets [user]'s quantity of [food] (0 removes it).
  GroupCart withItem(AppUser user, FoodItem food, int qty) {
    final next = [
      for (final i in items)
        if (!(i.uid == user.id && i.foodId == food.id)) i,
      if (qty > 0)
        GroupItem(
          uid: user.id,
          userName: user.firstName,
          foodId: food.id,
          name: food.name,
          price: food.price,
          qty: qty,
          emoji: food.emoji,
          color: food.color,
          isVeg: food.isVeg,
        ),
    ];
    return copyWith(items: next, members: {...members, user.id: user.firstName});
  }

  Map<String, dynamic> toMap() => {
        'code': code,
        'hostId': hostId,
        'hostName': hostName,
        'restaurantId': restaurantId,
        'restaurantName': restaurantName,
        'restaurantEmoji': restaurantEmoji,
        'status': status.name,
        'members': members,
        'items': items.map((i) => i.toMap()).toList(),
        'paid': paid,
        'hostUpi': hostUpi,
        'orderId': orderId,
        'createdAt': createdAtMs,
      };

  factory GroupCart.fromMap(String code, Map<String, dynamic> m) => GroupCart(
        code: code,
        hostId: _s(m['hostId']),
        hostName: _s(m['hostName'], 'Host'),
        restaurantId: _s(m['restaurantId']),
        restaurantName: _s(m['restaurantName'], 'Restaurant'),
        restaurantEmoji: _s(m['restaurantEmoji'], '🍽️'),
        status: GroupStatus.values.firstWhere((s) => s.name == m['status'], orElse: () => GroupStatus.open),
        members: _m(m['members']).map((k, v) => MapEntry(k, _s(v, 'Friend'))),
        items: _lm(m['items']).map(GroupItem.fromMap).toList(),
        paid: _m(m['paid']).map((k, v) => MapEntry(k, _b(v))),
        hostUpi: _s(m['hostUpi']),
        orderId: _sn(m['orderId']),
        createdAtMs: _i(m['createdAt'], DateTime.now().millisecondsSinceEpoch),
      );
}

/// Each person's share: their own dishes, plus an equal part of the delivery,
/// platform and tax lines, minus a part of any discount in proportion to
/// what they ordered.
List<OrderSplit> splitBill({
  required Map<String, String> members,
  required Map<String, double> subtotals,
  required double deliveryFee,
  required double platformFee,
  required double taxes,
  required double discount,
}) {
  final people = members.keys.where((uid) => (subtotals[uid] ?? 0) > 0).toList();
  if (people.isEmpty) return const [];
  final food = people.fold<double>(0, (s, uid) => s + subtotals[uid]!);
  final shared = (deliveryFee + platformFee) / people.length;
  double round2(double v) => (v * 100).round() / 100;
  return [
    for (final uid in people)
      OrderSplit(
        uid: uid,
        name: members[uid] ?? 'Friend',
        amount: round2(subtotals[uid]! +
            shared +
            (food <= 0 ? 0 : (taxes - discount) * subtotals[uid]! / food)),
      ),
  ];
}

// ---------------------------------------------------------------------------
// Surplus food deals
// ---------------------------------------------------------------------------
class SurplusDeal {
  const SurplusDeal({
    required this.id,
    required this.restaurantId,
    required this.restaurantName,
    this.restaurantEmoji = '🍽️',
    this.color = 0xFF3DBE6C,
    required this.title,
    this.description = '',
    required this.originalPrice,
    required this.price,
    required this.qtyLeft,
    required this.pickupFromMs,
    required this.pickupUntilMs,
    this.isVeg = true,
    this.latitude,
    this.longitude,
    this.address = '',
    required this.createdAtMs,
  });

  final String id;
  final String restaurantId;
  final String restaurantName;
  final String restaurantEmoji;
  final int color;
  final String title;
  final String description;
  final double originalPrice;
  final double price;
  final int qtyLeft;
  final int pickupFromMs;
  final int pickupUntilMs;
  final bool isVeg;
  final double? latitude;
  final double? longitude;
  final String address;
  final int createdAtMs;

  GeoPoint? get pin => latitude != null && longitude != null ? (lat: latitude!, lng: longitude!) : null;
  DateTime get pickupFrom => DateTime.fromMillisecondsSinceEpoch(pickupFromMs);
  DateTime get pickupUntil => DateTime.fromMillisecondsSinceEpoch(pickupUntilMs);
  int get percentOff => originalPrice <= 0 ? 0 : ((1 - price / originalPrice) * 100).round();
  bool get isLive => qtyLeft > 0 && DateTime.now().millisecondsSinceEpoch < pickupUntilMs;

  SurplusDeal copyWith({int? qtyLeft, int? pickupFromMs, int? pickupUntilMs, double? latitude, double? longitude, String? address}) =>
      SurplusDeal(
        id: id,
        restaurantId: restaurantId,
        restaurantName: restaurantName,
        restaurantEmoji: restaurantEmoji,
        color: color,
        title: title,
        description: description,
        originalPrice: originalPrice,
        price: price,
        qtyLeft: qtyLeft ?? this.qtyLeft,
        pickupFromMs: pickupFromMs ?? this.pickupFromMs,
        pickupUntilMs: pickupUntilMs ?? this.pickupUntilMs,
        isVeg: isVeg,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        address: address ?? this.address,
        createdAtMs: createdAtMs,
      );

  Map<String, dynamic> toMap() => {
        'restaurantId': restaurantId,
        'restaurantName': restaurantName,
        'restaurantEmoji': restaurantEmoji,
        'color': color,
        'title': title,
        'description': description,
        'originalPrice': originalPrice,
        'price': price,
        'qtyLeft': qtyLeft,
        'pickupFrom': pickupFromMs,
        'pickupUntil': pickupUntilMs,
        'isVeg': isVeg,
        'lat': latitude,
        'lng': longitude,
        'address': address,
        'createdAt': createdAtMs,
      };

  factory SurplusDeal.fromMap(String id, Map<String, dynamic> m) => SurplusDeal(
        id: id,
        restaurantId: _s(m['restaurantId']),
        restaurantName: _s(m['restaurantName'], 'Restaurant'),
        restaurantEmoji: _s(m['restaurantEmoji'], '🍽️'),
        color: _i(m['color'], 0xFF3DBE6C),
        title: _s(m['title'], 'Surprise bag'),
        description: _s(m['description']),
        originalPrice: _d(m['originalPrice']),
        price: _d(m['price']),
        qtyLeft: _i(m['qtyLeft']),
        pickupFromMs: _i(m['pickupFrom']),
        pickupUntilMs: _i(m['pickupUntil']),
        isVeg: _b(m['isVeg'], true),
        latitude: _dn(m['lat']),
        longitude: _dn(m['lng']),
        address: _s(m['address']),
        createdAtMs: _i(m['createdAt'], DateTime.now().millisecondsSinceEpoch),
      );
}

/// Roughly 2.5 kg CO2e is avoided for each meal that is eaten instead of wasted.
const kCo2PerMealKg = 2.5;

// ---------------------------------------------------------------------------
// Rider demand heatmap
// ---------------------------------------------------------------------------
class DemandSpot {
  const DemandSpot({required this.point, required this.label, required this.orders});
  final GeoPoint point;
  final String label;
  final int orders;
}
