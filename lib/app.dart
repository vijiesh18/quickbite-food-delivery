import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/config.dart';
import 'core/theme.dart';
import 'data/models.dart';
import 'data/repository.dart';
import 'features/auth/onboarding_page.dart';
import 'features/auth/sign_in_page.dart';
import 'features/auth/splash_page.dart';
import 'features/customer/customer_shell.dart';
import 'features/restaurant/restaurant_setup_page.dart';
import 'features/restaurant/restaurant_shell.dart';
import 'features/rider/rider_shell.dart';
import 'state/cart.dart';
import 'state/catalog.dart';
import 'state/customer_nav.dart';
import 'state/session.dart';

class QuickBiteApp extends StatelessWidget {
  const QuickBiteApp({super.key, required this.repo, required this.prefs});

  final AppRepository repo;
  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppRepository>.value(value: repo),
        ChangeNotifierProvider(create: (_) => Session(repo, prefs)),
        ChangeNotifierProvider(create: (context) => Catalog(repo, session: context.read<Session>())),
        ChangeNotifierProvider(create: (_) => CartController()),
        ChangeNotifierProvider(create: (_) => CustomerNav()),
      ],
      child: MaterialApp(
        title: AppConfig.appName,
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        // On tablets, desktops and the web, show the app in a phone-width
        // column so layouts stay comfortable.
        builder: (context, child) {
          final width = MediaQuery.sizeOf(context).width;
          if (width <= 600 || child == null) return child ?? const SizedBox.shrink();
          return ColoredBox(
            color: const Color(0xFFE9E9EF),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: ClipRect(
                  child: MediaQuery(
                    data: MediaQuery.of(context).copyWith(size: Size(460, MediaQuery.sizeOf(context).height)),
                    child: child,
                  ),
                ),
              ),
            ),
          );
        },
        home: const RootGate(),
      ),
    );
  }
}

/// Picks the right home for whoever is signed in.
class RootGate extends StatelessWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context) {
    final session = context.watch<Session>();
    final user = session.user;

    final Widget child;
    if (!session.ready) {
      child = const SplashPage();
    } else if (user == null) {
      child = session.onboarded ? const SignInPage() : const OnboardingPage();
    } else {
      child = switch (user.role) {
        UserRole.customer => CustomerShell(key: ValueKey('customer-${user.id}')),
        UserRole.restaurant => user.restaurantId == null
            ? const RestaurantSetupPage()
            : RestaurantShell(key: ValueKey('restaurant-${user.id}-${user.restaurantId}')),
        UserRole.rider => RiderShell(key: ValueKey('rider-${user.id}')),
      };
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      child: KeyedSubtree(key: child.key ?? ValueKey(child.runtimeType), child: child),
    );
  }
}

/// Signs out from anywhere and returns to the root, clearing per-user state.
Future<void> signOutEverywhere(BuildContext context) async {
  final nav = Navigator.of(context);
  ScaffoldMessenger.of(context).clearSnackBars();
  context.read<CartController>().clear();
  context.read<CustomerNav>().reset();
  await context.read<Session>().signOut();
  nav.popUntil((r) => r.isFirst);
}
