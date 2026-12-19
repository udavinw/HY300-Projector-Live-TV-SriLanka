import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Closes the app after a chosen time, so a projector left on overnight stops
/// playing and can fall asleep on its own. For the last [warningPeriod] a
/// warning is shown; any key press cancels the timer. Lasts for this session
/// only.
class SleepTimer extends ChangeNotifier {
  SleepTimer({this.onExpire = _closeApp, DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// The choices the Settings row steps through, in minutes (0 = off).
  static const options = [0, 30, 60, 90, 120];
  static const warningPeriod = Duration(seconds: 60);

  /// What happens when time is up. Closing the app releases the wake lock.
  final VoidCallback onExpire;

  static void _closeApp() => SystemNavigator.pop();

  int _minutes = 0;
  DateTime? _endsAt;
  Timer? _ticker;
  int? _lastShownMinutes;

  /// The chosen length in minutes, or 0 when off.
  int get minutes => _minutes;
  bool get active => _endsAt != null;
  DateTime? get endsAt => _endsAt;

  Duration get remaining {
    final end = _endsAt;
    if (end == null) return Duration.zero;
    final left = end.difference(_now());
    return left.isNegative ? Duration.zero : left;
  }

  /// In the last minute, while the warning is on screen.
  bool get warning => active && remaining <= warningPeriod;

  /// Whole minutes left, rounded up, for "Sleep in 23 min".
  int get minutesLeft => (remaining.inSeconds / 60).ceil();

  /// Settings: step to the next choice (Off → 30 → 60 → 90 → 120 → Off).
  void cycle() {
    final i = options.indexOf(_minutes);
    set(options[(i + 1) % options.length]);
  }

  void set(int minutes) {
    _ticker?.cancel();
    _minutes = minutes;
    _lastShownMinutes = null;
    if (minutes <= 0) {
      _endsAt = null;
      HardwareKeyboard.instance.removeHandler(_onKey);
    } else {
      _endsAt = _now().add(Duration(minutes: minutes));
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      HardwareKeyboard.instance
        ..removeHandler(_onKey)
        ..addHandler(_onKey);
    }
    notifyListeners();
  }

  void cancel() => set(0);

  void _tick() {
    if (remaining == Duration.zero) {
      cancel();
      onExpire();
      return;
    }
    // Every second during the warning; otherwise only when the minute changes.
    if (warning || minutesLeft != _lastShownMinutes) {
      _lastShownMinutes = minutesLeft;
      notifyListeners();
    }
  }

  /// During the warning, any key keeps watching and does nothing else.
  bool _onKey(KeyEvent event) {
    if (!warning) return false;
    if (event is KeyDownEvent) cancel();
    return true;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }
}
