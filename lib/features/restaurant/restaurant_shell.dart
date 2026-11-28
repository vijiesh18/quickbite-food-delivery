import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/session.dart';
import '../shared/profile_page.dart';
import 'restaurant_deals_page.dart';
import 'restaurant_menu_page.dart';
import 'restaurant_orders_page.dart';

/// Home for restaurant partners. Owns the live order subscription so a new
/// order alerts the kitchen whichever tab is open.
class RestaurantShell extends StatefulWidget {
  const RestaurantShell({super.key});

  @override
  State<RestaurantShell> createState() => _RestaurantShellState();
}

class _RestaurantShellState extends State<RestaurantShell> {
  int _tab = 0;
  List<FoodOrder>? _orders;
  StreamSubscription<List<FoodOrder>>? _sub;
  final Set<String> _seen = {};
  bool _primed = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<Session>().user!;
    _sub = context.read<AppRepository>().watchRestaurantOrders(user).listen(_onOrders, onError: (Object e) {
      if (mounted) showSnack(context, 'Could not load orders: $e', error: true);
    });
  }

  void _onOrders(List<FoodOrder> list) {
    final fresh = list.where((o) => o.status == OrderStatus.placed && !_seen.contains(o.id)).toList();
    _seen.addAll(list.map((o) => o.id));
    if (_primed && fresh.isNotEmpty && mounted) {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          backgroundColor: AppColors.primary,
          content: Text('🔔 New order #${fresh.first.id} • ${plural(fresh.first.itemCount, 'item')}'),
          persist: false,
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: 'VIEW', textColor: Colors.white, onPressed: () => setState(() => _tab = 0)),
        ));
    }
    _primed = true;
    if (mounted) setState(() => _orders = list);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pending = _orders?.where((o) => o.status == OrderStatus.placed).length ?? 0;
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          RestaurantOrdersPage(orders: _orders),
          const RestaurantMenuPage(),
          const RestaurantDealsPage(),
          const ProfilePage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: Badge(isLabelVisible: pending > 0, label: Text('$pending'), child: const Icon(Icons.receipt_long_outlined)),
            selectedIcon: Badge(isLabelVisible: pending > 0, label: Text('$pending'), child: const Icon(Icons.receipt_long_rounded)),
            label: 'Orders',
          ),
          const NavigationDestination(
            icon: Icon(Icons.restaurant_menu_outlined),
            selectedIcon: Icon(Icons.restaurant_menu_rounded),
            label: 'Menu',
          ),
          const NavigationDestination(
            icon: Icon(Icons.eco_outlined),
            selectedIcon: Icon(Icons.eco_rounded),
            label: 'Surplus',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Account',
          ),
        ],
      ),
    );
  }
}
