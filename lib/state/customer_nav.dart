import 'package:flutter/foundation.dart';

/// Lets any screen (including pushed routes) switch the customer's bottom tab.
class CustomerNav extends ChangeNotifier {
  static const home = 0;
  static const search = 1;
  static const cart = 2;
  static const orders = 3;
  static const account = 4;

  int tab = home;
  String? searchCategory;
  int searchNonce = 0;

  void go(int index) {
    if (tab == index) return;
    tab = index;
    notifyListeners();
  }

  void openSearch({String? category}) {
    searchCategory = category;
    searchNonce++;
    tab = search;
    notifyListeners();
  }

  void reset() {
    tab = home;
    searchCategory = null;
  }
}
