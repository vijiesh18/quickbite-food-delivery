import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../state/cart.dart';
import '../../state/catalog.dart';
import '../../state/customer_nav.dart';

/// Puts [items] (food id → quantity) from [restaurantId] in the cart,
/// replacing what was there, and opens the cart. Dishes that are sold out or
/// no longer on the menu are skipped. Returns how many dishes were added.
int fillCart(BuildContext context, String restaurantId, Map<String, int> items, {bool open = true}) {
  final catalog = context.read<Catalog>();
  final cart = context.read<CartController>();
  final r = catalog.restaurant(restaurantId);
  if (r == null || !r.canOrder) {
    showSnack(context, r == null ? 'That restaurant is no longer on QuickBite.' : '${r.name} is closed or too far right now.',
        error: true);
    return 0;
  }
  var added = 0;
  var skipped = 0;
  cart.clear(notify: false);
  for (final e in items.entries) {
    final f = catalog.food(e.key);
    if (f == null || f.restaurantId != restaurantId || !catalog.isOrderable(f)) {
      skipped++;
      continue;
    }
    cart.add(f, r, qty: e.value.clamp(1, 20));
    added++;
  }
  if (added == 0) {
    showSnack(context, 'Those dishes are not available right now.', error: true);
    return 0;
  }
  if (skipped > 0) showSnack(context, '${skipped == 1 ? 'One dish is' : '$skipped dishes are'} unavailable and left out.');
  if (open) {
    Navigator.of(context).popUntil((route) => route.isFirst);
    context.read<CustomerNav>().go(CustomerNav.cart);
  }
  return added;
}

/// Parses a cart link like `r_dosa:f_dosa_1x2,f_dosa_6x1` (from the WhatsApp
/// bot). Returns null when it isn't valid.
({String restaurantId, Map<String, int> items})? parseCartLink(String? value) {
  if (value == null) return null;
  final i = value.indexOf(':');
  if (i <= 0) return null;
  final rid = value.substring(0, i);
  final items = <String, int>{};
  for (final part in value.substring(i + 1).split(',')) {
    final m = RegExp(r'^([A-Za-z0-9_\-]{1,80})x(\d{1,2})$').firstMatch(part.trim());
    if (m == null) continue;
    items[m.group(1)!] = int.parse(m.group(2)!);
  }
  if (!RegExp(r'^[A-Za-z0-9_\-]{1,80}$').hasMatch(rid) || items.isEmpty) return null;
  return (restaurantId: rid, items: items);
}
