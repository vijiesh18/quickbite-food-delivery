import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_host.dart';
import 'state/customer_nav.dart';
import 'firebase_options.dart';

/// Pass `--dart-define=DEMO=true` to build a demo-only app (no Firebase).
const _forceDemo = bool.fromEnvironment('DEMO');

/// Pass `--dart-define=EMULATORS=true` to use the local Firebase emulators
/// (`firebase emulators:start`) instead of the live project — for testing.
const _useEmulators = bool.fromEnvironment('EMULATORS');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  var liveAvailable = false;
  if (!_forceDemo) {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      if (_useEmulators) {
        await FirebaseAuth.instance.useAuthEmulator('localhost', 9099);
        FirebaseFirestore.instance.useFirestoreEmulator('localhost', 8181);
      }
      liveAvailable = true;
    } catch (e) {
      debugPrint('Firebase not available, using demo data: $e');
    }
  }

  // On the web, a link ending in `?demo` opens straight into the demo.
  final demoLink = kIsWeb && Uri.base.queryParameters.containsKey('demo');
  // A group-order invite link: `?group=K7QM2D`.
  final group = kIsWeb ? Uri.base.queryParameters['group'] : null;
  if (group != null && RegExp(r'^[A-Za-z0-9]{6}$').hasMatch(group)) pendingGroupCode = group.toUpperCase();
  // A cart sent by the WhatsApp ordering bot.
  if (kIsWeb) pendingCartLink = Uri.base.queryParameters['cart'];

  runApp(AppHost(prefs: prefs, liveAvailable: liveAvailable, startInDemo: demoLink));
}
