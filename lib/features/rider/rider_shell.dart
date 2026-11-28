import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/session.dart';
import '../shared/profile_page.dart';
import 'rider_active_page.dart';
import 'rider_earnings_page.dart';
import 'rider_jobs_page.dart';

/// Drives the rider's position along the route while a trip is running.
/// In production, replace the timer with real GPS updates (e.g. geolocator)
/// and write lat/lng instead of a 0–1 progress value.
class TripController extends ChangeNotifier {
  TripController(this.repo);
  final AppRepository repo;

  Timer? _timer;
  String? orderId;
  double progress = 0;

  bool isRunning(String id) => _timer != null && orderId == id;

  void start(String id, {double from = 0}) {
    stop();
    orderId = id;
    progress = from;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      progress = math.min(1, progress + 0.035);
      repo.updateRiderProgress(id, progress);
      if (progress >= 1) stop();
      notifyListeners();
    });
    notifyListeners();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

class RiderShell extends StatefulWidget {
  const RiderShell({super.key});

  @override
  State<RiderShell> createState() => _RiderShellState();
}

class _RiderShellState extends State<RiderShell> {
  int _tab = 0;
  bool _online = true;
  List<FoodOrder>? _mine;
  StreamSubscription<List<FoodOrder>>? _sub;
  late final TripController _trip = TripController(context.read<AppRepository>());

  @override
  void initState() {
    super.initState();
    final user = context.read<Session>().user!;
    _sub = context.read<AppRepository>().watchRiderOrders(user.id).listen((list) {
      if (mounted) setState(() => _mine = list);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _trip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    final active = mine?.where((o) => o.status.isActive).firstOrNull;
    return ChangeNotifierProvider.value(
      value: _trip,
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            RiderJobsPage(
              online: _online,
              onOnlineChanged: (v) => setState(() => _online = v),
              hasActiveJob: active != null,
              onAccepted: () => setState(() => _tab = 1),
            ),
            RiderActivePage(order: active, loading: mine == null, onFindJobs: () => setState(() => _tab = 0)),
            RiderEarningsPage(orders: mine),
            const ProfilePage(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: [
            const NavigationDestination(icon: Icon(Icons.work_outline_rounded), selectedIcon: Icon(Icons.work_rounded), label: 'Jobs'),
            NavigationDestination(
              icon: Badge(isLabelVisible: active != null, smallSize: 9, child: const Icon(Icons.delivery_dining_outlined)),
              selectedIcon: Badge(isLabelVisible: active != null, smallSize: 9, child: const Icon(Icons.delivery_dining_rounded)),
              label: 'Active',
            ),
            const NavigationDestination(
              icon: Icon(Icons.account_balance_wallet_outlined),
              selectedIcon: Icon(Icons.account_balance_wallet_rounded),
              label: 'Earnings',
            ),
            const NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'Account'),
          ],
        ),
      ),
    );
  }
}
