import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/routes.dart';
import '../../state/cart.dart';
import '../../state/catalog.dart';
import '../../state/customer_nav.dart';
import 'group_order_page.dart';
import '../shared/profile_page.dart';
import 'cart_page.dart';
import 'home_page.dart';
import 'orders_page.dart';
import 'reorder.dart';
import 'search_page.dart';

class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key});

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  @override
  void initState() {
    super.initState();
    // Opened from a group invite link: join that group straight away.
    final code = pendingGroupCode;
    if (code != null) {
      pendingGroupCode = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).push(slideRoute(GroupOrderPage(code: code)));
      });
    }
    // Opened from a WhatsApp bot link: fill the cart once the menu is in.
    final link = parseCartLink(pendingCartLink);
    pendingCartLink = null;
    if (link != null) {
      final catalog = context.read<Catalog>();
      void apply() {
        if (!mounted || catalog.loading) return;
        catalog.removeListener(apply);
        fillCart(context, link.restaurantId, link.items);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (catalog.loading) {
          catalog.addListener(apply);
        } else {
          apply();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final nav = context.watch<CustomerNav>();
    final count = context.select<CartController, int>((c) => c.count);

    Widget cartIcon(IconData icon) => Badge(
          isLabelVisible: count > 0,
          label: Text('$count'),
          child: Icon(icon),
        );

    return Scaffold(
      body: IndexedStack(
        index: nav.tab,
        children: [
          const HomePage(),
          SearchPage(key: ValueKey('search-${nav.searchNonce}'), initialCategory: nav.searchCategory),
          const CartPage(),
          const OrdersPage(),
          const ProfilePage(),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          boxShadow: [BoxShadow(color: Color(0x11000000), blurRadius: 20, offset: Offset(0, -4))],
        ),
        child: NavigationBar(
          selectedIndex: nav.tab,
          onDestinationSelected: nav.go,
          destinations: [
            const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
            const NavigationDestination(icon: Icon(Icons.search_rounded), label: 'Search'),
            NavigationDestination(
              icon: cartIcon(Icons.shopping_bag_outlined),
              selectedIcon: cartIcon(Icons.shopping_bag_rounded),
              label: 'Cart',
            ),
            const NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long_rounded),
              label: 'Orders',
            ),
            const NavigationDestination(
              icon: Icon(Icons.person_outline_rounded),
              selectedIcon: Icon(Icons.person_rounded),
              label: 'Account',
            ),
          ],
        ),
      ),
    );
  }
}
