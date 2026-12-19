import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Viewer preferences, kept on the device between launches.
class ViewSettings extends ChangeNotifier {
  static const _showInternationalKey = 'show_international';
  static const _startOnLastChannelKey = 'start_on_last_channel';
  static const _lastChannelKey = 'last_channel';

  /// Also read by BootReceiver.kt (as "flutter.start_on_boot"): keep in step.
  static const _startOnBootKey = 'start_on_boot';

  bool _showInternational = true;
  bool _startOnLastChannel = true;
  String? _lastChannelId;
  bool _startOnBoot = false;

  /// Open the app when the projector powers on.
  bool get startOnBoot => _startOnBoot;

  /// Show foreign (international news and sports) channels.
  bool get showInternational => _showInternational;

  /// Open straight on the last channel watched, like a TV, instead of the guide.
  bool get startOnLastChannel => _startOnLastChannel;

  /// The last channel that actually played.
  String? get lastChannelId => _lastChannelId;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _showInternational = prefs.getBool(_showInternationalKey) ?? true;
      _startOnLastChannel = prefs.getBool(_startOnLastChannelKey) ?? true;
      _lastChannelId = prefs.getString(_lastChannelKey);
      _startOnBoot = prefs.getBool(_startOnBootKey) ?? false;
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

  Future<void> setStartOnLastChannel(bool value) async {
    if (value == _startOnLastChannel) return;
    _startOnLastChannel = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_startOnLastChannelKey, value);
    } catch (_) {}
  }

  Future<void> setStartOnBoot(bool value) async {
    if (value == _startOnBoot) return;
    _startOnBoot = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_startOnBootKey, value);
    } catch (_) {}
  }

  /// Remembered quietly: nothing on screen depends on it.
  Future<void> setLastChannel(String id) async {
    if (id == _lastChannelId) return;
    _lastChannelId = id;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastChannelKey, id);
    } catch (_) {}
  }
}
