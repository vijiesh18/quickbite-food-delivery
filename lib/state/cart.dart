import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../core/geo.dart';
import '../data/models.dart';
import '../data/repository.dart';

class CartLine {
  CartLine(this.item, this.qty);
  FoodItem item;
  int qty;
  double get total => item.price * qty;
}

/// Single-restaurant cart with promo codes and a full bill breakdown.
class CartController extends ChangeNotifier {
  Restaurant? restaurant;
  final Map<String, CartLine> _lines = {};
  Promo? promo;
  PaymentMethod payment = PaymentMethod.cod;
  String note = '';

  /// Eco delivery (batched with another order on the way, cheaper).
  bool eco = false;

  List<CartLine> get lines => _lines.values.toList();
  bool get isEmpty => _lines.isEmpty;
  int get count => _lines.values.fold(0, (s, l) => s + l.qty);
  int qtyOf(String foodId) => _lines[foodId]?.qty ?? 0;

  /// True when [item] can be added without replacing the current cart.
  bool fits(FoodItem item) => restaurant == null || restaurant!.id == item.restaurantId;

  void add(FoodItem item, Restaurant from, {int qty = 1}) {
    if (!fits(item)) clear(notify: false);
    restaurant = from;
    final line = _lines[item.id];
    if (line == null) {
      _lines[item.id] = CartLine(item, qty);
    } else {
      line.item = item;
      line.qty += qty;
    }
    _revalidatePromo();
    notifyListeners();
  }

  void setQty(String foodId, int qty) {
    final line = _lines[foodId];
    if (line == null) return;
    if (qty <= 0) {
      _lines.remove(foodId);
    } else {
      line.qty = qty;
    }
    if (_lines.isEmpty) {
      restaurant = null;
      promo = null;
    }
    _revalidatePromo();
    notifyListeners();
  }

  void increment(String foodId) => setQty(foodId, qtyOf(foodId) + 1);
  void decrement(String foodId) => setQty(foodId, qtyOf(foodId) - 1);

  void clear({bool notify = true}) {
    _lines.clear();
    restaurant = null;
    promo = null;
    note = '';
    eco = false;
    if (notify) notifyListeners();
  }

  /// Applies [code]; returns an error message, or null on success.
  String? applyPromo(String code) {
    final p = promoByCode(code);
    if (p == null) return 'That code is not valid';
    if (!p.isEligible(subtotal)) {
      return 'Add items worth ${_rupees(p.minOrder - subtotal)} more to use ${p.code}';
    }
    promo = p;
    notifyListeners();
    return null;
  }

  void removePromo() {
    promo = null;
    notifyListeners();
  }

  void setEco(bool value) {
    eco = value;
    notifyListeners();
  }

  void setPayment(PaymentMethod method) {
    payment = method;
    notifyListeners();
  }

  void _revalidatePromo() {
    if (promo != null && !promo!.isEligible(subtotal)) promo = null;
  }

  // ---- Bill -------------------------------------------------------------
  double get subtotal => _lines.values.fold(0.0, (s, l) => s + l.total);
  double get baseDeliveryFee => restaurant?.deliveryFee ?? 0;
  bool get freeDelivery => promo?.freeDelivery ?? false;
  double get ecoSaving => eco && !freeDelivery ? math.min(AppConfig.ecoSaving, baseDeliveryFee) : 0;
  double get deliveryFee => freeDelivery ? 0 : baseDeliveryFee - ecoSaving;
  double get platformFee => isEmpty ? 0 : AppConfig.platformFee;
  double get discount => promo?.discountFor(subtotal) ?? 0;
  double get taxes => _round(math.max(0, subtotal - discount) * AppConfig.taxRate);
  double get total => _round(subtotal - discount + deliveryFee + platformFee + taxes);
  double get savings => discount + (freeDelivery ? baseDeliveryFee : ecoSaving);

  /// Nutrition of the whole cart.
  int get calories => _lines.values.fold(0, (s, l) => s + l.item.calories * l.qty);
  int get protein => _lines.values.fold(0, (s, l) => s + l.item.protein * l.qty);

  static double _round(double v) => (v * 100).round() / 100;
  static String _rupees(double v) => '₹${v.ceil()}';

  /// Snapshot of the cart as an order ready to be placed. [from] is the
  /// up-to-date restaurant and [tripKm] the road distance to [address], when
  /// known; delivery time is worked out from that distance.
  FoodOrder buildOrder(AppUser customer, Address address, {Restaurant? from, double? tripKm}) {
    final r = from ?? restaurant!;
    final prep = r.prep;
    final pin = r.pin, drop = address.pin;
    final km = tripKm ?? (pin != null && drop != null ? DeliveryModel.roadKm(pin, drop) : null);
    return FoodOrder(
      id: newOrderId(),
      customerId: customer.id,
      customerName: customer.name,
      customerPhone: customer.phone,
      restaurantId: r.id,
      restaurantName: r.name,
      restaurantEmoji: r.emoji,
      restaurantColor: r.color,
      restaurantAddress: r.address,
      restaurantLat: r.latitude,
      restaurantLng: r.longitude,
      restaurantOwnerId: r.ownerId,
      lines: _lines.values
          .map((l) => OrderLine(
                foodId: l.item.id,
                name: l.item.name,
                emoji: l.item.emoji,
                color: l.item.color,
                price: l.item.price,
                qty: l.qty,
                isVeg: l.item.isVeg,
                calories: l.item.calories,
                protein: l.item.protein,
              ))
          .toList(),
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      platformFee: platformFee,
      taxes: taxes,
      discount: discount,
      total: total,
      promoCode: promo?.code,
      address: address,
      payment: payment,
      status: OrderStatus.placed,
      createdAtMs: nowMs(),
      statusTimes: {OrderStatus.placed.name: nowMs()},
      handoverCode: newHandoverCode(),
      memberIds: [customer.id],
      note: note.trim(),
      prepMinutes: prep,
      travelMinutes: (km == null ? math.max(8, r.deliveryMinutes - prep) : DeliveryModel.travelMinutes(km)) +
          (eco ? AppConfig.ecoExtraMinutes : 0),
      eco: eco,
      distanceKm: km == null ? 0 : (km * 100).round() / 100,
    );
  }
}
