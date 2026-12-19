import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app/theme.dart';
import '../data/channel_health.dart';
import '../data/channel_store.dart';
import '../data/clock_check.dart';
import '../data/number_entry.dart';
import '../data/sleep_timer.dart';
import '../models/channel.dart';
import '../widgets/brand_mark.dart';
import '../widgets/channel_logo.dart';
import '../widgets/clock.dart';
import '../widgets/live_badge.dart';
import '../widgets/tv_notice.dart';

enum _Status { tuning, playing, failed }

class PlayerScreen extends StatefulWidget {
  const PlayerScreen({
    super.key,
    required this.store,
    required this.section,
    required this.initialChannel,
    required this.playlist,
  });

  final ChannelStore store;

  /// The menu section the viewer came from; the channel list opens on it.
  final GuideSection section;
  final Channel initialChannel;

  /// The channels Up/Down steps through (the guide's current view).
  final List<Channel> playlist;

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  /// How long one source gets to start before the next is tried.
  static const _sourceTimeout = Duration(seconds: 15);
  static const _overlayDuration = Duration(seconds: 5);

  ChannelStore get store => widget.store;

  late List<Channel> _playlist = widget.playlist.isEmpty ? store.channels : widget.playlist;
  late int _index = _playlist.indexOf(widget.initialChannel).clamp(0, _playlist.length - 1);

  VideoPlayerController? _controller;
  _Status _status = _Status.tuning;

  /// Sources for the current channel, in the order they're being tried.
  List<StreamSource> _sources = const [];
  int _sourceIndex = 0;

  bool _overlayVisible = true;
  bool _clockWrong = false;
  bool _clockChecking = false;
  Timer? _hideTimer;
  Timer? _timeoutTimer;
  Timer? _zapDebounce;
  Timer? _skipTimer;

  /// Direction of the last channel up/down (0 if the channel was picked from
  /// a list). A channel reached by zapping that turns out to be off air is
  /// skipped in the same direction.
  int _zapDirection = 0;

  /// Increments on every attempt so late results from an earlier one are ignored.
  int _token = 0;

  // Channel list panel
  bool _panelOpen = false;
  late GuideSection _panelSection = widget.section;
  int _panelIndex = 0;

  /// The "Home" entry before the sections in the channel list is selected.
  bool _panelHome = false;
  final ScrollController _panelScroll = ScrollController();

  /// Digits typed on the remote so far, waiting to be tuned.
  String _typedNumber = '';
  Timer? _numberTimer;
  static const _numberEntryTimeout = Duration(milliseconds: 1600);

  Channel get _channel => _playlist[_index];

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().catchError((_) {});
    store.health.addListener(_onHealthChanged);
    _tune(_index);
  }

  /// Statuses change as background checks finish: refresh "Next/Previous".
  void _onHealthChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _timeoutTimer?.cancel();
    _zapDebounce?.cancel();
    _skipTimer?.cancel();
    _numberTimer?.cancel();
    store.health.removeListener(_onHealthChanged);
    store.health.watching = null;
    _disposeController();
    _panelScroll.dispose();
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  void _disposeController() {
    _controller?.removeListener(_onControllerUpdate);
    _controller?.dispose();
    _controller = null;
  }

  // -------------------------------------------------------------------------
  // Tuning with source fallback

  void _tune(int index) {
    final channel = _playlist[index];
    _skipTimer?.cancel();
    store.health.watching = channel;
    setState(() {
      _index = index;
      _sources = store.health.orderedSources(channel);
    });
    _trySource(0);
  }

  Future<void> _trySource(int i) async {
    final token = ++_token;
    _timeoutTimer?.cancel();
    _disposeController();

    if (i >= _sources.length) {
      _fail();
      return;
    }

    final source = _sources[i];
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(source.url),
      formatHint: VideoFormat.hls,
      httpHeaders: source.headers,
    );
    setState(() {
      _sourceIndex = i;
      _controller = controller;
      _status = _Status.tuning;
    });
    _showOverlay(autoHide: false);

    _timeoutTimer = Timer(_sourceTimeout, () {
      if (token == _token && _status == _Status.tuning) _trySource(i + 1);
    });

    try {
      await controller.initialize();
      if (token != _token || !mounted) return;
      controller.addListener(_onControllerUpdate);
      await controller.play();
      if (token != _token || !mounted) return;
      _timeoutTimer?.cancel();
      store.health.reportPlayed(_channel, source);
      store.settings.setLastChannel(_channel.id);
      setState(() => _status = _Status.playing);
      _showOverlay();
    } catch (_) {
      if (token != _token || !mounted) return;
      _trySource(i + 1); // this source failed: move on to the next
    }
  }

  void _fail() {
    _timeoutTimer?.cancel();
    store.health.reportAllFailed(_channel);
    setState(() => _status = _Status.failed);
    _showOverlay(autoHide: false);
    _checkClock();
    _skipAfterFailure();
  }

  /// Reached by channel up/down and off air: move on in the same direction
  /// after a moment, so flicking through never stops on a dead channel.
  void _skipAfterFailure() {
    final direction = _zapDirection;
    if (direction == 0 || _clockWrong) return;
    final token = _token;
    _skipTimer?.cancel();
    _skipTimer = Timer(const Duration(milliseconds: 1800), () {
      if (!mounted || token != _token || _status != _Status.failed || _panelOpen || _clockWrong) return;
      if (_nextLive(_index, direction) == null) return; // nothing else on air: stay
      showTvNotice(context, '${_channel.name} is off air. Moving to the next channel.',
          icon: Icons.portable_wifi_off_rounded);
      _zap(direction);
    });
  }

  /// A wrong device date makes every secure stream fail, so on each failure
  /// check the clock and, if it is off, say so instead of "no signal".
  Future<void> _checkClock() async {
    if (_clockChecking) return;
    _clockChecking = true;
    final wrong = await isDeviceClockWrong();
    _clockChecking = false;
    if (mounted && wrong != _clockWrong) setState(() => _clockWrong = wrong);
  }

  void _onControllerUpdate() {
    final value = _controller?.value;
    if (value == null || !mounted) return;
    if (value.hasError && _status == _Status.playing) {
      _trySource(_sourceIndex + 1); // dropped mid-stream: fall back
    } else {
      setState(() {}); // buffering indicator
    }
  }

  // -------------------------------------------------------------------------
  // Overlay + zapping

  void _showOverlay({bool autoHide = true}) {
    _hideTimer?.cancel();
    if (!_overlayVisible) setState(() => _overlayVisible = true);
    if (autoHide) {
      _hideTimer = Timer(_overlayDuration, () {
        if (mounted && _status == _Status.playing) setState(() => _overlayVisible = false);
      });
    }
  }

  void _toggleOverlay() {
    if (_overlayVisible && _status == _Status.playing) {
      _hideTimer?.cancel();
      setState(() => _overlayVisible = false);
    } else {
      _showOverlay();
    }
  }

  int _wrap(int i, int length) => (i + length) % length;

  /// The next channel in [list] from [from] in [direction] that isn't off
  /// air, or null if there is none.
  int? _nextLiveIn(List<Channel> list, int from, int direction) {
    for (var step = 1; step < list.length; step++) {
      final i = _wrap(from + direction * step, list.length);
      if (!store.health.isOffline(list[i])) return i;
    }
    return null;
  }

  int? _nextLive(int from, int direction) => _nextLiveIn(_playlist, from, direction);

  /// Channel up/down. The display moves at once; the stream is only opened
  /// once the viewer stops pressing, so flicking through is instant.
  void _zap(int delta) {
    if (_playlist.length < 2) return;
    final target = _nextLive(_index, delta);
    if (target == null) {
      showTvNotice(context, 'No other channel in this list is on air right now.',
          icon: Icons.portable_wifi_off_rounded);
      return;
    }
    _zapDirection = delta;
    _token++; // cancel anything in flight
    _timeoutTimer?.cancel();
    _skipTimer?.cancel();
    _disposeController();
    setState(() {
      _index = target;
      _sources = store.health.orderedSources(_channel);
      _sourceIndex = 0;
      _status = _Status.tuning;
    });
    _showOverlay(autoHide: false);
    _zapDebounce?.cancel();
    _zapDebounce = Timer(const Duration(milliseconds: 450), () => _tune(_index));
  }

  // -------------------------------------------------------------------------
  // Channel list panel

  List<GuideSection> get _panelSections => [
        for (final s in store.sections)
          if (store.channelsIn(s).isNotEmpty) s,
      ];

  List<Channel> get _panelChannels => store.channelsIn(_panelSection);

  void _openPanel() {
    if (!_panelSections.contains(_panelSection)) _panelSection = GuideSection.all;
    final list = _panelChannels;
    final here = list.indexWhere((c) => c.id == _channel.id);
    setState(() {
      _panelOpen = true;
      _panelHome = false;
      _panelIndex = here < 0 ? 0 : here;
    });
    _hideTimer?.cancel();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollPanel(animate: false));
  }

  void _closePanel() {
    setState(() => _panelOpen = false);
    if (_status == _Status.playing) _showOverlay();
  }

  void _movePanel(int delta) {
    if (_panelHome) return;
    final list = _panelChannels;
    if (list.isEmpty) return;
    final next = _nextLiveIn(list, _panelIndex, delta);
    if (next == null) return; // nothing else on air in this list
    setState(() => _panelIndex = next);
    _scrollPanel();
  }

  /// ◀ ▶ walk Home, then each section.
  void _switchPanelSection(int delta) {
    final sections = _panelSections;
    final i = sections.indexOf(_panelSection);
    final position = _panelHome ? 0 : (i < 0 ? 0 : i) + 1;
    final target = _wrap(position + delta, sections.length + 1);
    if (target == 0) {
      setState(() => _panelHome = true);
      return;
    }
    final next = sections[target - 1];
    final list = store.channelsIn(next);
    final here = list.indexWhere((c) => c.id == _channel.id);
    setState(() {
      _panelHome = false;
      _panelSection = next;
      _panelIndex = here < 0 ? 0 : here;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollPanel(animate: false));
  }

  static const _panelItemExtent = 68.0;

  void _scrollPanel({bool animate = true}) {
    if (!_panelScroll.hasClients) return;
    final viewport = _panelScroll.position.viewportDimension;
    final target = (_panelIndex * _panelItemExtent - viewport / 2 + _panelItemExtent / 2)
        .clamp(0.0, _panelScroll.position.maxScrollExtent);
    if (animate) {
      _panelScroll.animateTo(target, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
    } else {
      _panelScroll.jumpTo(target);
    }
  }

  /// Leave the player for the home guide.
  void _goHome() {
    _skipTimer?.cancel();
    Navigator.of(context).pop();
  }

  /// A channel marked off air is checked once more before switching to it.
  /// Returns whether it is worth tuning.
  Future<bool> _confirmOnAir(Channel channel) async {
    if (!store.health.isOffline(channel) || channel.id == _channel.id) return true;
    showTvNotice(context, '${channel.name} is off air. Checking again…', icon: Icons.portable_wifi_off_rounded);
    final live = await store.health.checkOne(channel);
    if (!mounted) return false;
    if (!live) {
      showTvNotice(context, '${channel.name} is still off air.', icon: Icons.portable_wifi_off_rounded);
      return false;
    }
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    return true;
  }

  Future<void> _tuneFromPanel() async {
    if (_panelHome) {
      _goHome();
      return;
    }
    final list = _panelChannels;
    if (list.isEmpty) return;
    final channel = list[_panelIndex];
    if (!await _confirmOnAir(channel) || !_panelOpen) return;
    _zapDirection = 0;
    // Compare with the playing channel before switching lists: the same
    // position in another list is a different channel.
    final alreadyPlaying = channel.id == _channel.id && _status != _Status.failed;
    setState(() {
      _panelOpen = false;
      _playlist = list;
      if (alreadyPlaying) _index = _panelIndex;
    });
    if (alreadyPlaying) {
      _showOverlay();
      return;
    }
    _zapDebounce?.cancel();
    _tune(_panelIndex);
  }

  // -------------------------------------------------------------------------
  // Typing a channel number

  void _typeDigit(int digit) {
    _numberTimer?.cancel();
    setState(() => _typedNumber += '$digit');
    if (NumberEntry.canExtend(_typedNumber, store.channels.map((c) => c.number))) {
      _numberTimer = Timer(_numberEntryTimeout, _commitNumber);
    } else {
      _commitNumber();
    }
  }

  void _cancelNumber() {
    _numberTimer?.cancel();
    setState(() => _typedNumber = '');
  }

  /// The channel the typed digits name, if there is one.
  Channel? get _typedChannel {
    if (_typedNumber.isEmpty) return null;
    final n = int.parse(_typedNumber);
    for (final c in store.channels) {
      if (c.number == n) return c;
    }
    return null;
  }

  Future<void> _commitNumber() async {
    _numberTimer?.cancel();
    if (_typedNumber.isEmpty) return;
    final typed = int.parse(_typedNumber);
    final channel = _typedChannel;
    setState(() => _typedNumber = '');
    if (channel == null) {
      showTvNotice(context, 'There is no channel $typed.', icon: Icons.dialpad_rounded);
      return;
    }
    if (!await _confirmOnAir(channel)) return;

    // Keep zapping within the current list if the channel is in it;
    // otherwise Up/Down continue through all channels.
    var list = _playlist;
    var index = list.indexWhere((c) => c.id == channel.id);
    if (index < 0) {
      list = store.channels;
      index = list.indexWhere((c) => c.id == channel.id);
      if (index < 0) return;
    }
    final alreadyPlaying = channel.id == _channel.id && _status != _Status.failed;
    _zapDirection = 0;
    setState(() {
      _panelOpen = false;
      if (!identical(list, _playlist)) {
        _playlist = list;
        _panelSection = GuideSection.all;
      }
      if (alreadyPlaying) _index = index;
    });
    if (alreadyPlaying) {
      _showOverlay();
      return;
    }
    _zapDebounce?.cancel();
    _tune(index);
  }

  static const _digitKeys = [
    LogicalKeyboardKey.digit0, LogicalKeyboardKey.digit1, LogicalKeyboardKey.digit2,
    LogicalKeyboardKey.digit3, LogicalKeyboardKey.digit4, LogicalKeyboardKey.digit5,
    LogicalKeyboardKey.digit6, LogicalKeyboardKey.digit7, LogicalKeyboardKey.digit8,
    LogicalKeyboardKey.digit9,
  ];
  static const _numpadKeys = [
    LogicalKeyboardKey.numpad0, LogicalKeyboardKey.numpad1, LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3, LogicalKeyboardKey.numpad4, LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6, LogicalKeyboardKey.numpad7, LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];

  static int? _digitOf(LogicalKeyboardKey key) {
    final i = _digitKeys.indexOf(key);
    if (i >= 0) return i;
    final j = _numpadKeys.indexOf(key);
    return j >= 0 ? j : null;
  }

  // -------------------------------------------------------------------------
  // Keys

  bool _isSelect(LogicalKeyboardKey k) =>
      k == LogicalKeyboardKey.select ||
      k == LogicalKeyboardKey.enter ||
      k == LogicalKeyboardKey.numpadEnter ||
      k == LogicalKeyboardKey.gameButtonA;

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final down = event is KeyDownEvent;

    // Number keys work everywhere in the player, even over the channel list.
    final digit = _digitOf(key);
    if (digit != null) {
      if (down) _typeDigit(digit);
      return KeyEventResult.handled;
    }
    if (_typedNumber.isNotEmpty) {
      if (_isSelect(key) && down) {
        _commitNumber();
        return KeyEventResult.handled;
      }
      _cancelNumber(); // any other key abandons the number, then acts as usual
    }

    if (_panelOpen) {
      if (key == LogicalKeyboardKey.arrowUp) {
        _movePanel(-1);
      } else if (key == LogicalKeyboardKey.arrowDown) {
        _movePanel(1);
      } else if (key == LogicalKeyboardKey.arrowLeft && down) {
        _switchPanelSection(-1);
      } else if (key == LogicalKeyboardKey.arrowRight && down) {
        _switchPanelSection(1);
      } else if (_isSelect(key) && down) {
        _tuneFromPanel();
      } else if (key == LogicalKeyboardKey.contextMenu && down) {
        final list = _panelChannels;
        if (list.isNotEmpty && !_panelHome) store.favourites.toggle(list[_panelIndex].id);
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.channelUp) {
      _zap(1);
    } else if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.channelDown) {
      _zap(-1);
    } else if (_isSelect(key) && down) {
      _openPanel();
    } else if (key == LogicalKeyboardKey.mediaPlayPause && down) {
      _toggleOverlay();
    } else if (key == LogicalKeyboardKey.contextMenu && down) {
      _toggleOverlay(); // ≡ Menu: channel info
    } else if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
      _showOverlay();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final playing = _status == _Status.playing && controller != null && controller.value.isInitialized;
    final buffering = playing && controller.value.isBuffering;

    return PopScope(
      canPop: !_panelOpen && _typedNumber.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_typedNumber.isNotEmpty) {
          _cancelNumber();
        } else if (_panelOpen) {
          _closePanel();
        }
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Focus(
          autofocus: true,
          onKeyEvent: _onKey,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              if (_panelOpen) {
                _closePanel();
              } else if (_status == _Status.failed) {
                _zapDirection = 0; // a manual retry: don't skip if it fails again
                _tune(_index);
              } else {
                _openPanel();
              }
            },
            onVerticalDragEnd: (d) {
              final v = d.primaryVelocity ?? 0;
              if (!_panelOpen && v.abs() > 300) _zap(v < 0 ? 1 : -1);
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (playing)
                  Center(
                    child: AspectRatio(
                      aspectRatio: controller.value.aspectRatio > 0 ? controller.value.aspectRatio : 16 / 9,
                      child: VideoPlayer(controller),
                    ),
                  ),
                if (_status == _Status.tuning)
                  _TuningView(channel: _channel, sourceIndex: _sourceIndex, sourceCount: _sources.length),
                if (_status == _Status.failed)
                  _FailedView(channel: _channel, clockWrong: _clockWrong, triedSources: _sources.length),
                if (buffering)
                  const Center(
                    child: SizedBox.square(dimension: 40, child: CircularProgressIndicator(strokeWidth: 2.5)),
                  ),
                AnimatedOpacity(
                  opacity: _overlayVisible && !_panelOpen ? 1 : 0,
                  duration: const Duration(milliseconds: 300),
                  child: IgnorePointer(
                    child: _InfoOverlay(
                      channel: _channel,
                      previous: _playlist[_nextLive(_index, -1) ?? _wrap(_index - 1, _playlist.length)],
                      next: _playlist[_nextLive(_index, 1) ?? _wrap(_index + 1, _playlist.length)],
                      showZapHints: _playlist.length > 1,
                      failed: _status == _Status.failed,
                      sourceIndex: _sourceIndex,
                      sourceCount: _sources.length,
                      playing: playing,
                      sleepTimer: store.sleepTimer,
                    ),
                  ),
                ),
                Positioned(
                  left: 52,
                  top: 24,
                  child: AnimatedOpacity(
                    opacity: _overlayVisible && !_panelOpen ? 1 : 0,
                    duration: const Duration(milliseconds: 300),
                    child: IgnorePointer(
                      ignoring: !_overlayVisible || _panelOpen,
                      child: _HomeButton(onTap: _goHome),
                    ),
                  ),
                ),
                if (_typedNumber.isNotEmpty)
                  Positioned(
                    right: 52,
                    top: 76,
                    child: IgnorePointer(
                      child: _NumberEntryBox(typed: _typedNumber, channel: _typedChannel),
                    ),
                  ),
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  left: _panelOpen ? 0 : -_ChannelPanel.width - 40,
                  top: 0,
                  bottom: 0,
                  width: _ChannelPanel.width,
                  child: ListenableBuilder(
                    listenable: store.changes,
                    builder: (context, _) => _ChannelPanel(
                      sections: _panelSections,
                      homeSelected: _panelHome,
                      section: _panelSection,
                      channels: _panelChannels,
                      highlighted: _panelIndex,
                      playingId: _channel.id,
                      health: store.health,
                      isFavourite: store.favourites.contains,
                      scroll: _panelScroll,
                      itemExtent: _panelItemExtent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Channel list panel (opens over the video with OK)

class _ChannelPanel extends StatelessWidget {
  const _ChannelPanel({
    required this.sections,
    required this.homeSelected,
    required this.section,
    required this.channels,
    required this.highlighted,
    required this.playingId,
    required this.health,
    required this.isFavourite,
    required this.scroll,
    required this.itemExtent,
  });

  static const width = 470.0;

  final List<GuideSection> sections;
  final bool homeSelected;
  final GuideSection section;
  final List<Channel> channels;
  final int highlighted;
  final String playingId;
  final ChannelHealth health;
  final bool Function(String) isFavourite;
  final ScrollController scroll;
  final double itemExtent;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [const Color(0xF70E0E11), const Color(0xEB0E0E11)],
        ),
        border: const Border(right: BorderSide(color: AppColors.hairline)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 60, offset: const Offset(16, 0))],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 30, 22, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const BrandMark(size: 24),
                const SizedBox(width: 10),
                const Wordmark(fontSize: 18),
                const Spacer(),
                const Clock(showDate: false, timeSize: 20),
              ],
            ),
            const SizedBox(height: 22),
            // Section switcher: ◀ ▶ on the remote
            Row(
              children: [
                _HomeChip(active: homeSelected),
                const SizedBox(width: 6),
                for (final s in sections) ...[
                  _SectionChip(section: s, active: !homeSelected && s == section),
                  const SizedBox(width: 6),
                ],
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: homeSelected
                  ? const _HomePrompt()
                  : channels.isEmpty
                  ? Center(child: Text('No channels', style: AppText.caption))
                  : ListView.builder(
                      controller: scroll,
                      itemExtent: itemExtent,
                      padding: const EdgeInsets.only(bottom: 20),
                      itemCount: channels.length,
                      itemBuilder: (context, i) {
                        final c = channels[i];
                        return _PanelRow(
                          channel: c,
                          highlighted: i == highlighted,
                          playing: c.id == playingId,
                          offline: health.isOffline(c),
                          favourite: isFavourite(c.id),
                        );
                      },
                    ),
            ),
            Container(
              height: 56,
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.hairline))),
              child: Row(
                children: [
                  KeyHint(keyLabel: 'OK', action: homeSelected ? 'Go home' : 'Watch'),
                  const SizedBox(width: 16),
                  const KeyHint.leftRight(action: 'List'),
                  const SizedBox(width: 16),
                  const KeyHint.menu(action: 'Favourite'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Top-left of the info bar while watching: back to the home guide.
class _HomeButton extends StatelessWidget {
  const _HomeButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 40,
          padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.home_rounded, size: 22, color: AppColors.ivory),
              const SizedBox(width: 8),
              const Text(
                'Home',
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontWeight: FontWeight.w600,
                  fontSize: 17,
                  letterSpacing: 0.3,
                  color: AppColors.ivory,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surfaceRaised,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: const Text(
                  'BACK',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                    letterSpacing: 0.8,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The "Home" entry in the channel list's section row.
class _HomeChip extends StatelessWidget {
  const _HomeChip({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? AppColors.saffron.withValues(alpha: 0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: active ? AppColors.saffron.withValues(alpha: 0.6) : AppColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.home_rounded, size: 15, color: active ? AppColors.saffron : AppColors.muted),
          if (active) ...[
            const SizedBox(width: 6),
            const Text(
              'Home',
              style: TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: AppColors.ivory,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Shown in place of the channel rows while "Home" is selected.
class _HomePrompt extends StatelessWidget {
  const _HomePrompt();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: BoxDecoration(
              color: AppColors.surfaceRaised,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.saffron.withValues(alpha: 0.6)),
            ),
            child: const Icon(Icons.home_rounded, size: 40, color: AppColors.saffron),
          ),
          const SizedBox(height: 22),
          const Text(
            'Back to home',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w700,
              fontSize: 26,
              color: AppColors.ivory,
            ),
          ),
          const SizedBox(height: 8),
          Text('Press OK to leave the player', style: AppText.caption),
        ],
      ),
    );
  }
}

class _SectionChip extends StatelessWidget {
  const _SectionChip({required this.section, required this.active});

  final GuideSection section;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: active ? AppColors.saffron.withValues(alpha: 0.14) : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: active ? AppColors.saffron.withValues(alpha: 0.6) : AppColors.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(section.icon, size: 15, color: active ? AppColors.saffron : AppColors.muted),
          if (active) ...[
            const SizedBox(width: 6),
            Text(
              section.label,
              style: const TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: AppColors.ivory,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PanelRow extends StatelessWidget {
  const _PanelRow({
    required this.channel,
    required this.highlighted,
    required this.playing,
    required this.offline,
    required this.favourite,
  });

  final Channel channel;
  final bool highlighted;
  final bool playing;
  final bool offline;
  final bool favourite;

  @override
  Widget build(BuildContext context) {
    final textColor = highlighted ? AppColors.background : (offline ? AppColors.faint : AppColors.ivory);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: highlighted ? AppColors.ivory : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Container(
              width: 3,
              height: 26,
              color: playing ? AppColors.saffron : Colors.transparent,
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 34,
              child: Text(
                channel.numberLabel,
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  color: highlighted ? AppColors.background.withValues(alpha: 0.6) : AppColors.faint,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Opacity(
              opacity: offline ? 0.5 : 1,
              child: SizedBox(
                width: 64,
                height: 38,
                child: LogoPlate(
                  channel: channel,
                  radius: 6,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  monogramSize: 15,
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                channel.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppFonts.display,
                  fontWeight: FontWeight.w600,
                  fontSize: 18,
                  color: textColor,
                ),
              ),
            ),
            if (favourite)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(Icons.star_rounded, size: 16, color: highlighted ? AppColors.background : AppColors.saffron),
              ),
            if (playing)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  'NOW',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 1.2,
                    color: highlighted ? AppColors.background : AppColors.saffron,
                  ),
                ),
              )
            else if (offline)
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  'OFF AIR',
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                    letterSpacing: 1,
                    color: highlighted ? AppColors.background.withValues(alpha: 0.6) : AppColors.faint,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// States

class _TuningView extends StatelessWidget {
  const _TuningView({required this.channel, required this.sourceIndex, required this.sourceCount});

  final Channel channel;
  final int sourceIndex;
  final int sourceCount;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 240,
              height: 135,
              child: LogoPlate(
                channel: channel,
                radius: 12,
                padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 22),
                monogramSize: 44,
              ),
            ),
            const SizedBox(height: 28),
            Text(
              sourceIndex == 0 ? 'TUNING IN' : 'TRYING SOURCE ${sourceIndex + 1} OF $sourceCount',
              style: AppText.eyebrow.copyWith(fontSize: 12),
            ),
            const SizedBox(height: 14),
            const SizedBox(
              width: 160,
              child: ClipRRect(
                borderRadius: BorderRadius.all(Radius.circular(2)),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FailedView extends StatelessWidget {
  const _FailedView({required this.channel, required this.triedSources, this.clockWrong = false});

  final Channel channel;
  final int triedSources;

  /// The device's date is wrong, which breaks secure streams.
  final bool clockWrong;

  @override
  Widget build(BuildContext context) {
    final String body;
    if (clockWrong) {
      body = 'It’s set to ${formatDate(DateTime.now())}. Channels can’t connect securely until the date is '
          'correct. Open Settings → Date & time, turn on automatic time or set today’s date, then press OK.';
    } else if (channel.partTime) {
      body = 'This channel only streams during scheduled hours. Try again later, or pick another channel.';
    } else {
      final tried = triedSources > 1 ? 'All $triedSources sources were tried. ' : '';
      body = '${tried}The broadcaster’s stream may be offline right now. Try again later, or pick another channel.';
    }

    return ColoredBox(
      color: AppColors.background,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(clockWrong ? 'CHECK DATE & TIME' : 'NO SIGNAL', style: AppText.eyebrow.copyWith(color: AppColors.live)),
              const SizedBox(height: 16),
              Text(
                clockWrong ? 'This projector’s date is wrong' : '${channel.name} isn’t streaming right now',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  fontWeight: FontWeight.w600,
                  fontSize: 34,
                  height: 1.15,
                  color: AppColors.ivory,
                ),
              ),
              const SizedBox(height: 14),
              Text(body, textAlign: TextAlign.center, style: AppText.caption.copyWith(fontSize: 17, height: 1.45)),
              const SizedBox(height: 30),
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  KeyHint(keyLabel: 'OK', action: 'Channel list'),
                  SizedBox(width: 26),
                  KeyHint.upDown(action: 'Other channels'),
                  SizedBox(width: 26),
                  KeyHint(keyLabel: 'BACK', action: 'Home'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoOverlay extends StatelessWidget {
  const _InfoOverlay({
    required this.channel,
    required this.previous,
    required this.next,
    required this.showZapHints,
    required this.failed,
    required this.sourceIndex,
    required this.sourceCount,
    required this.playing,
    required this.sleepTimer,
  });

  final SleepTimer sleepTimer;
  final Channel channel;
  final Channel previous;
  final Channel next;
  final bool showZapHints;
  final bool failed;
  final int sourceIndex;
  final int sourceCount;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            height: 130,
            padding: const EdgeInsets.fromLTRB(52, 30, 52, 0),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
              ),
            ),
            // The Home button sits top-left, drawn by the player above this.
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),
                ListenableBuilder(
                  listenable: sleepTimer,
                  builder: (context, _) => sleepTimer.active
                      ? Padding(
                          padding: const EdgeInsets.only(right: 22, top: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.bedtime_rounded, size: 18, color: AppColors.saffron),
                              const SizedBox(width: 8),
                              Text(
                                'Sleep in ${sleepTimer.minutesLeft} min',
                                style: AppText.caption.copyWith(fontSize: 16, color: AppColors.ivory),
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
                const Clock(showDate: false, timeSize: 24),
              ],
            ),
          ),
        ),
        if (!failed)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(52, 90, 52, 36),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.92),
                    Colors.black.withValues(alpha: 0.6),
                    Colors.transparent,
                  ],
                  stops: const [0, 0.55, 1],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      SizedBox(
                        width: 150,
                        height: 84,
                        child: LogoPlate(
                          channel: channel,
                          radius: 10,
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          monogramSize: 30,
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Text('CH ${channel.numberLabel}', style: AppText.eyebrow),
                                const SizedBox(width: 12),
                                const LiveBadge(),
                                if (channel.qualityLabel != null) ...[
                                  const SizedBox(width: 10),
                                  OutlineTag(channel.qualityLabel!, color: AppColors.ivory),
                                ],
                                if (playing && sourceCount > 1) ...[
                                  const SizedBox(width: 10),
                                  OutlineTag('SOURCE ${sourceIndex + 1}/$sourceCount'),
                                ],
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              channel.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: AppFonts.display,
                                fontWeight: FontWeight.w700,
                                fontSize: 44,
                                height: 1,
                                color: AppColors.ivory,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              [channel.category, ?channel.language].join('  ·  '),
                              style: AppText.caption.copyWith(fontSize: 16, color: const Color(0xFFB9B4AB)),
                            ),
                          ],
                        ),
                      ),
                      if (showZapHints)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ZapHint(icon: Icons.keyboard_arrow_up_rounded, label: 'Next', channel: next),
                            const SizedBox(height: 10),
                            _ZapHint(icon: Icons.keyboard_arrow_down_rounded, label: 'Previous', channel: previous),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Row(
                    children: [
                      KeyHint(keyLabel: 'OK', action: 'Channel list'),
                      SizedBox(width: 22),
                      KeyHint.menu(action: 'Info'),
                      SizedBox(width: 22),
                      KeyHint(keyLabel: 'BACK', action: 'Home'),
                      SizedBox(width: 22),
                      KeyHint(keyLabel: '0–9', action: 'Channel number'),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _ZapHint extends StatelessWidget {
  const _ZapHint({required this.icon, required this.label, required this.channel});

  final IconData icon;
  final String label;
  final Channel channel;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('$label  ', style: AppText.caption.copyWith(fontSize: 13, color: AppColors.faint)),
        Text(
          '${channel.numberLabel}  ${channel.name}',
          style: AppText.caption.copyWith(fontSize: 14, color: const Color(0xFFC9C4BB)),
        ),
        const SizedBox(width: 10),
        Container(
          width: 26,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          ),
          child: Icon(icon, size: 16, color: AppColors.ivory),
        ),
      ],
    );
  }
}

/// The digits being typed, top-right, with the channel they name so far.
class _NumberEntryBox extends StatelessWidget {
  const _NumberEntryBox({required this.typed, required this.channel});

  final String typed;
  final Channel? channel;

  @override
  Widget build(BuildContext context) {
    final blanks = '–' * (NumberEntry.maxDigits - typed.length).clamp(0, NumberEntry.maxDigits);
    return Container(
      constraints: const BoxConstraints(minWidth: 180),
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: typed),
              TextSpan(text: blanks, style: const TextStyle(color: AppColors.faint)),
            ]),
            style: const TextStyle(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w700,
              fontSize: 56,
              height: 1,
              letterSpacing: 4,
              color: AppColors.saffron,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            channel?.name ?? 'No channel yet',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption.copyWith(
              fontSize: 16,
              color: channel == null ? AppColors.faint : AppColors.ivory,
            ),
          ),
        ],
      ),
    );
  }
}
