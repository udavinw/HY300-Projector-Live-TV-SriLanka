import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Favourite channels, kept on the device between launches.
class Favourites extends ChangeNotifier {
  static const _key = 'favourite_channels';

  final Set<String> _ids = {};

  bool contains(String id) => _ids.contains(id);

  bool get isEmpty => _ids.isEmpty;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _ids
        ..clear()
        ..addAll(prefs.getStringList(_key) ?? const []);
      notifyListeners();
    } catch (_) {
      // Storage unavailable: favourites just won't persist.
    }
  }

  Future<void> toggle(String id) async {
    if (!_ids.remove(id)) _ids.add(id);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_key, _ids.toList());
    } catch (_) {}
  }
}
