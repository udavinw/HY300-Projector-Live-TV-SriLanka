import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Viewer preferences, kept on the device between launches.
class ViewSettings extends ChangeNotifier {
  static const _showInternationalKey = 'show_international';

  bool _showInternational = true;

  /// Show foreign (international news and sports) channels.
  bool get showInternational => _showInternational;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _showInternational = prefs.getBool(_showInternationalKey) ?? true;
      notifyListeners();
    } catch (_) {
      // Storage unavailable: defaults apply.
    }
  }

  Future<void> setShowInternational(bool value) async {
    if (value == _showInternational) return;
    _showInternational = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_showInternationalKey, value);
    } catch (_) {}
  }
}
