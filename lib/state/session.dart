import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../data/repository.dart';

/// Who is signed in, plus their favourites and saved addresses.
class Session extends ChangeNotifier {
  Session(this.repo, this._prefs) {
    _sub = repo.authChanges().listen(
      (u) {
        user = u;
        ready = true;
        _ensureAddressSelection();
        notifyListeners();
      },
      onError: (Object e) {
        debugPrint('Auth stream error: $e');
        ready = true;
        notifyListeners();
      },
    );
  }

  final AppRepository repo;
  final SharedPreferences _prefs;
  late final StreamSubscription<AppUser?> _sub;

  AppUser? user;
  bool ready = false;
  String? _selectedAddressId;

  static const _kOnboarded = 'qb_onboarded';

  bool get onboarded => _prefs.getBool(_kOnboarded) ?? false;

  Future<void> finishOnboarding() async {
    await _prefs.setBool(_kOnboarded, true);
    notifyListeners();
  }

  String _addressKey(String uid) => 'qb_address_$uid';

  void _ensureAddressSelection() {
    final u = user;
    if (u == null) {
      _selectedAddressId = null;
      return;
    }
    // The address picked last time on this device, if it still exists.
    _selectedAddressId ??= _prefs.getString(_addressKey(u.id));
    if (!u.addresses.any((a) => a.id == _selectedAddressId)) {
      _selectedAddressId = u.addresses.isEmpty ? null : u.addresses.first.id;
    }
  }

  void _rememberAddress(String id) {
    final u = user;
    if (u != null) _prefs.setString(_addressKey(u.id), id);
  }

  Address? get selectedAddress {
    final u = user;
    if (u == null) return null;
    for (final a in u.addresses) {
      if (a.id == _selectedAddressId) return a;
    }
    return u.addresses.isEmpty ? null : u.addresses.first;
  }

  void selectAddress(String id) {
    _selectedAddressId = id;
    _rememberAddress(id);
    notifyListeners();
  }

  bool isFavorite(String foodId) => user?.favorites.contains(foodId) ?? false;

  Future<void> _update(AppUser next) async {
    user = next;
    _ensureAddressSelection();
    notifyListeners();
    await repo.saveProfile(next);
  }

  /// Allergies to avoid and nutrition goals (customers).
  Future<void> savePreferences({List<String>? allergies, int? mealCalorieGoal, int? weeklyProteinGoal}) async {
    final u = user;
    if (u == null) return;
    await _update(u.copyWith(
      allergies: allergies,
      mealCalorieGoal: mealCalorieGoal,
      weeklyProteinGoal: weeklyProteinGoal,
    ));
  }

  Future<void> toggleFavorite(String foodId) async {
    final u = user;
    if (u == null) return;
    final favs = [...u.favorites];
    favs.contains(foodId) ? favs.remove(foodId) : favs.add(foodId);
    await _update(u.copyWith(favorites: favs));
  }

  Future<void> saveAddress(Address address) async {
    final u = user;
    if (u == null) return;
    final list = [...u.addresses];
    final i = list.indexWhere((a) => a.id == address.id);
    if (i < 0) {
      list.add(address);
    } else {
      list[i] = address;
    }
    _selectedAddressId = address.id;
    _rememberAddress(address.id);
    await _update(u.copyWith(addresses: list));
  }

  Future<void> deleteAddress(String id) async {
    final u = user;
    if (u == null) return;
    await _update(u.copyWith(addresses: u.addresses.where((a) => a.id != id).toList()));
  }

  Future<void> updateProfile({required String name, required String phone}) async {
    final u = user;
    if (u == null) return;
    await _update(u.copyWith(name: name.trim(), phone: phone.trim()));
  }

  Future<void> signOut() => repo.signOut();

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
