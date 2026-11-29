import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../state/rider_tracker.dart';
import '../../state/session.dart';
import '../shared/profile_page.dart';
import 'rider_active_page.dart';
import 'rider_earnings_page.dart';
import 'rider_jobs_page.dart';

/// Demo mode only: moves the rider along the route on a timer (one phone
/// can't drive the route). Live mode uses the phone's GPS ([RiderTracker]).
class TripController extends ChangeNotifier {
  TripController(this.repo);
  final AppRepository repo;

  /// One simulated ride per order (a batched trip has several).
  final Map<String, Timer> _timers = {};
  final Map<String, double> _progress = {};

  bool isRunning(String id) => _timers.containsKey(id);
  double progressOf(String id) => _progress[id] ?? 0;

  void start(FoodOrder order, {double from = 0}) {
    final id = order.id;
    stop(id);
    final step = simulatedTripStep(order);
    _progress[id] = from;
    _timers[id] = Timer.periodic(const Duration(seconds: 1), (_) {
      final p = math.min(1.0, (_progress[id] ?? 0) + step);
      _progress[id] = p;
      repo.updateRiderProgress(id, p);
      if (p >= 1) stop(id);
      notifyListeners();
    });
    notifyListeners();
  }

  /// Stops the ride for [id], or every ride when [id] is null.
  void stop([String? id]) {
    if (id == null) {
      for (final t in _timers.values) {
        t.cancel();
      }
      _timers.clear();
    } else {
      _timers.remove(id)?.cancel();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    for (final t in _timers.values) {
      t.cancel();
    }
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
  late final RiderTracker _tracker = RiderTracker(context.read<AppRepository>());

  @override
  void initState() {
    super.initState();
    final user = context.read<Session>().user!;
    final repo = context.read<AppRepository>();
    _sub = repo.watchRiderOrders(user.id).listen((list) {
      if (!mounted) return;
      setState(() => _mine = list);
      // Live mode: share this phone's GPS for as long as a delivery is active
      // (with every order on the trip, when batched).
      final active = list.where((o) => o.status.isActive).toList();
      if (active.isNotEmpty && !repo.isDemo) {
        _tracker.track(active);
      } else {
        _tracker.stop();
      }
    }, onError: (Object e) {
      if (!mounted) return;
      setState(() => _mine ??= const []);
      showSnack(context, 'Could not load your deliveries: $e', error: true);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _trip.dispose();
    _tracker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine;
    // Oldest first: the order they took first leads the trip.
    final active = (mine ?? const <FoodOrder>[]).where((o) => o.status.isActive).toList().reversed.toList();
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _trip),
        ChangeNotifierProvider.value(value: _tracker),
      ],
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            RiderJobsPage(
              online: _online,
              onOnlineChanged: (v) => setState(() => _online = v),
              active: active,
              onAccepted: () => setState(() => _tab = 1),
            ),
            RiderActivePage(orders: active, loading: mine == null, onFindJobs: () => setState(() => _tab = 0)),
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
              icon: Badge(
                isLabelVisible: active.isNotEmpty,
                label: active.length > 1 ? Text('${active.length}') : null,
                smallSize: 9,
                child: const Icon(Icons.delivery_dining_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: active.isNotEmpty,
                label: active.length > 1 ? Text('${active.length}') : null,
                smallSize: 9,
                child: const Icon(Icons.delivery_dining_rounded),
              ),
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
