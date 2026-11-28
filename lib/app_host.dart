import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/theme.dart';
import 'data/demo_repository.dart';
import 'data/firebase_repository.dart';
import 'data/repository.dart';
import 'features/auth/splash_page.dart';

/// Owns the active backend and lets the app switch, while running, between
/// the live Firebase backend and the on-device demo, so the same build can be
/// used for client pitches ("Try the demo") and for real accounts.
class AppHost extends StatefulWidget {
  const AppHost({super.key, required this.prefs, required this.liveAvailable, this.startInDemo = false});

  final SharedPreferences prefs;

  /// Firebase initialised successfully, so the live backend can be used.
  final bool liveAvailable;

  /// Start in demo mode regardless of the saved choice (e.g. a `?demo` link).
  final bool startInDemo;

  static AppHostState of(BuildContext context) => context.findAncestorStateOfType<AppHostState>()!;

  @override
  State<AppHost> createState() => AppHostState();
}

class AppHostState extends State<AppHost> {
  static const _modeKey = 'qb_mode';

  AppRepository? _repo;
  int _generation = 0;

  /// Whether the live (Firebase) backend can be switched to.
  bool get liveAvailable => widget.liveAvailable;

  @override
  void initState() {
    super.initState();
    final savedDemo = widget.prefs.getString(_modeKey) == 'demo';
    _start(demo: !widget.liveAvailable || widget.startInDemo || savedDemo);
  }

  Future<void> _start({required bool demo}) async {
    final AppRepository repo = demo ? DemoRepository(widget.prefs) : FirebaseRepository();
    await repo.init();
    if (!mounted) {
      await repo.dispose();
      return;
    }
    setState(() {
      _repo = repo;
      _generation++;
    });
  }

  /// Switches backend. The whole app is rebuilt with fresh state.
  Future<void> switchTo({required bool demo}) async {
    if (!demo && !widget.liveAvailable) return;
    if (_repo?.isDemo == demo) return;
    await widget.prefs.setString(_modeKey, demo ? 'demo' : 'live');
    final old = _repo;
    setState(() => _repo = null);
    // Let the old app tree unmount (and cancel its listeners) first.
    await WidgetsBinding.instance.endOfFrame;
    await old?.dispose();
    await _start(demo: demo);
  }

  @override
  void dispose() {
    _repo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = _repo;
    if (repo == null) {
      return MaterialApp(debugShowCheckedModeBanner: false, theme: buildAppTheme(), home: const SplashPage());
    }
    return QuickBiteApp(key: ValueKey(_generation), repo: repo, prefs: widget.prefs);
  }
}
