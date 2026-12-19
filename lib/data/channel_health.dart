import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import '../models/channel.dart';

enum ChannelStatus { checking, online, offline }

/// Keeps track of which channels are on air right now. Every channel is
/// checked at start-up and again every few minutes while the app is open,
/// so the guide marks dead channels "Off air" and brings them back when
/// they return. The player uses it to skip dead channels and to try the
/// source that answered first.
class ChannelHealth extends ChangeNotifier {
  ChannelHealth(this.channels);

  /// How often every channel is checked again while the app is in front.
  static const recheckInterval = Duration(minutes: 3);

  final List<Channel> channels;
  final Map<String, ChannelStatus> _status = {};
  final Map<String, int> _workingSource = {};
  final Map<String, Future<bool>> _checkingOne = {};
  bool _running = false;
  String? _watchingId;
  Timer? _timer;
  AppLifecycleListener? _lifecycle;

  ChannelStatus statusOf(Channel c) => _status[c.id] ?? ChannelStatus.checking;

  bool isOffline(Channel c) => statusOf(c) == ChannelStatus.offline;

  /// True while a full check is in progress.
  bool get running => _running;

  /// True until the first full check has given every channel a status.
  bool get firstCheckPending => channels.any((c) => !_status.containsKey(c.id) || _status[c.id] == ChannelStatus.checking);

  /// Checks now, then every [recheckInterval] while the app is in front.
  void startAutoCheck() {
    _lifecycle ??= AppLifecycleListener(
      onResume: () {
        checkAll();
        _schedule();
      },
      onPause: () => _timer?.cancel(),
    );
    checkAll();
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer.periodic(recheckInterval, (_) => checkAll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  /// The channel on screen. The player knows best whether it is working, so
  /// background checks leave it alone.
  set watching(Channel? c) => _watchingId = c?.id;

  /// The channel's sources with the one that last answered moved to the front.
  List<StreamSource> orderedSources(Channel c) {
    final first = _workingSource[c.id];
    if (first == null || first == 0 || first >= c.sources.length) return c.sources;
    return [c.sources[first], ...c.sources.take(first), ...c.sources.skip(first + 1)];
  }

  /// Called by the player: a source played (or every source failed).
  void reportPlayed(Channel c, StreamSource source) {
    final i = c.sources.indexOf(source);
    if (i >= 0) _workingSource[c.id] = i;
    _set(c, ChannelStatus.online);
  }

  void reportAllFailed(Channel c) => _set(c, ChannelStatus.offline);

  /// Checks every channel. Channels keep their last known status while
  /// they're re-checked, so the guide doesn't flicker.
  Future<void> checkAll() async {
    if (_running) return;
    _running = true;
    notifyListeners();

    final queue = [...channels];
    Future<void> worker() async {
      while (queue.isNotEmpty) {
        final c = queue.removeAt(0);
        if (c.id == _watchingId && _status[c.id] == ChannelStatus.online) continue;
        await _check(c);
      }
    }

    await Future.wait(List.generate(6, (_) => worker()));
    _running = false;
    notifyListeners();
  }

  /// Checks one channel now, e.g. when the viewer picks one marked off air.
  /// Returns whether it is on air.
  Future<bool> checkOne(Channel c) {
    return _checkingOne[c.id] ??= () async {
      try {
        await _check(c);
      } finally {
        _checkingOne.remove(c.id);
      }
      return statusOf(c) == ChannelStatus.online;
    }();
  }

  Future<void> _check(Channel c) async {
    final working = await _firstWorkingSource(c);
    if (working != null) _workingSource[c.id] = working;
    // The viewer may have started watching it meanwhile; the player decides.
    if (c.id == _watchingId && working == null) return;
    _set(c, working != null ? ChannelStatus.online : ChannelStatus.offline);
  }

  void _set(Channel c, ChannelStatus s) {
    if (_status[c.id] == s) return;
    _status[c.id] = s;
    notifyListeners();
  }

  Future<int?> _firstWorkingSource(Channel c) async {
    // The source that worked last time is the most likely to work again.
    final order = [
      if (_workingSource[c.id] case final i? when i < c.sources.length) i,
      for (var i = 0; i < c.sources.length; i++)
        if (i != _workingSource[c.id]) i,
    ];
    for (final i in order) {
      if (await _answers(c.sources[i])) return i;
    }
    return null;
  }

  /// A source answers if its playlist downloads and looks like HLS.
  Future<bool> _answers(StreamSource s) async {
    try {
      final r = await http
          .get(Uri.parse(s.url), headers: s.headers)
          .timeout(const Duration(seconds: 15));
      return r.statusCode == 200 && r.body.trimLeft().startsWith('#EXTM3U');
    } catch (_) {
      return false;
    }
  }
}
