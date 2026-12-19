import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../data/app_updater.dart';
import '../data/channel_health.dart';
import '../data/channel_store.dart';
import '../data/clock_check.dart';
import '../data/system_channel.dart';
import '../models/channel.dart';
import '../widgets/brand_mark.dart';
import '../widgets/channel_logo.dart';
import '../widgets/clock.dart';
import '../widgets/live_badge.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/tv_notice.dart';
import 'player_screen.dart';

const _allCategory = 'All';
const _menuCollapsed = 92.0;
const _menuExpanded = 264.0;

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.store, this.resumeLastChannel = false});

  final ChannelStore store;

  /// App start: open straight on the last channel watched, if the viewer
  /// wants that. Back from the player still lands on this guide.
  final bool resumeLastChannel;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  /// null = Settings page.
  GuideSection? _section = GuideSection.all;
  String _category = _allCategory;
  Channel? _spotlight;
  bool _menuOpen = false;
  bool _clockWrong = false;

  final Map<Object, FocusNode> _menuNodes = {
    for (final s in GuideSection.values) s: FocusNode(),
    'settings': FocusNode(),
  };

  ChannelStore get store => widget.store;

  /// Wraps the page beside the menu, to tell its focus apart from the menu's.
  final FocusNode _contentScope = FocusNode(debugLabel: 'content', canRequestFocus: false, skipTraversal: true);

  /// Where focus was on the page before the menu opened, to go back to it.
  FocusNode? _lastContentFocus;

  void _trackContentFocus() {
    final focus = FocusManager.instance.primaryFocus;
    if (focus != null && focus.ancestors.contains(_contentScope)) _lastContentFocus = focus;
  }

  /// Closes the menu by moving focus back onto the page: to where it was,
  /// or to the page's first item if that is gone (the page changed).
  void _closeMenu() {
    if (!mounted || !_menuOpen) return;
    final last = _lastContentFocus;
    if (last != null && last.canRequestFocus && last.ancestors.contains(_contentScope)) {
      last.requestFocus();
      return;
    }
    for (final node in _contentScope.traversalDescendants) {
      if (node.canRequestFocus) {
        node.requestFocus();
        return;
      }
    }
  }

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_trackContentFocus);
    isDeviceClockWrong().then((wrong) {
      if (mounted && wrong) setState(() => _clockWrong = true);
    });
    if (widget.resumeLastChannel) _resumeLastChannel();
    store.updater.addListener(_onUpdaterChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onUpdaterChanged());
  }

  bool _updateAnnounced = false;

  /// Says once, wherever the viewer is, that a new version is ready.
  void _onUpdaterChanged() {
    final updater = store.updater;
    if (_updateAnnounced || updater.state != UpdateState.available || !mounted) return;
    _updateAnnounced = true;
    showTvNotice(context, 'Lanka Live ${updater.release!.version} is available. Install it from Settings › App updates.',
        icon: Icons.system_update_rounded);
  }

  void _resumeLastChannel() {
    final settings = store.settings;
    final id = settings.lastChannelId;
    if (!settings.startOnLastChannel || id == null) return;
    final channel = store.channels.where((c) => c.id == id).firstOrNull;
    if (channel == null) return; // gone from the list, or hidden by settings
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _watch(channel);
    });
  }

  @override
  void dispose() {
    store.updater.removeListener(_onUpdaterChanged);
    FocusManager.instance.removeListener(_trackContentFocus);
    _contentScope.dispose();
    for (final n in _menuNodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  List<Channel> get _sectionChannels => store.channelsIn(_section ?? GuideSection.all);

  List<String> get _categories {
    final counts = <String, int>{};
    for (final c in _sectionChannels) {
      counts[c.category] = (counts[c.category] ?? 0) + 1;
    }
    // Single-channel categories stay under "All" rather than each getting
    // a near-empty tab of their own.
    final tabs = counts.keys.where((k) => counts[k]! >= 2).toList()
      ..sort((a, b) {
        final byCount = counts[b]!.compareTo(counts[a]!);
        return byCount != 0 ? byCount : a.compareTo(b);
      });
    return [_allCategory, ...tabs];
  }

  List<Channel> get _visible {
    final list = _sectionChannels;
    return _category == _allCategory ? list : list.where((c) => c.category == _category).toList();
  }

  void _selectSection(GuideSection? section) {
    setState(() {
      _section = section;
      _category = _allCategory;
      _spotlight = null;
    });
  }

  /// Opens the player, unless the channel is off air: then it is checked
  /// once more and only opened if it has come back.
  Future<void> _watch(Channel channel) async {
    final list = _visible;
    if (store.health.isOffline(channel)) {
      showTvNotice(context, '${channel.name} is off air. Checking again…', icon: Icons.portable_wifi_off_rounded);
      final live = await store.health.checkOne(channel);
      if (!mounted) return;
      if (!live) {
        showTvNotice(context, '${channel.name} is still off air. It will come back on the list when it is live.',
            icon: Icons.portable_wifi_off_rounded);
        return;
      }
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
    }
    Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        reverseTransitionDuration: const Duration(milliseconds: 250),
        pageBuilder: (_, _, _) => PlayerScreen(
          store: store,
          section: _section ?? GuideSection.all,
          initialChannel: channel,
          playlist: list,
        ),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  /// TV convention: Back from the guide goes to the menu; Back in the menu exits.
  void _onBack() {
    _menuNodes[_section ?? 'settings']!.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _menuOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0.75, -0.9),
              radius: 1.1,
              colors: [Color(0xFF1C1915), AppColors.background],
            ),
          ),
          child: ListenableBuilder(
            listenable: store.changes,
            builder: (context, _) => Stack(
              children: [
                Positioned.fill(
                  left: _menuCollapsed,
                  child: Focus(
                    focusNode: _contentScope,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(44, 28, 52, 0),
                      child: _section == null ? _buildSettings() : _buildGuide(),
                    ),
                  ),
                ),
                // While the menu is open, a click or touch anywhere beside it
                // closes it (the remote does this with ▶ or by picking an item).
                if (_menuOpen)
                  Positioned.fill(
                    left: _menuExpanded,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _closeMenu,
                    ),
                  ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: _SideMenu(
                    open: _menuOpen,
                    selected: _section,
                    sections: store.sections,
                    nodes: _menuNodes,
                    favouritesCount: store.channelsIn(GuideSection.favourites).length,
                    onOpenChanged: (open) => setState(() => _menuOpen = open),
                    onSelect: _selectSection,
                    // A click on a menu item opens that page and closes the
                    // menu once the page is built.
                    onTapSelect: (section) {
                      final changed = section != _section;
                      _selectSection(section);
                      if (changed) _lastContentFocus = null; // the old page's focus is gone
                      WidgetsBinding.instance.addPostFrameCallback((_) => _closeMenu());
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGuide() {
    if (!store.sections.contains(_section)) _section = GuideSection.all;
    final visible = _visible;
    final spotlight = _spotlight != null && visible.contains(_spotlight)
        ? _spotlight
        : (visible.isNotEmpty ? visible.first : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TopBar(store: store, title: _section!.label),
        if (_clockWrong) ...[const SizedBox(height: 14), const _ClockBanner()],
        const SizedBox(height: 22),
        SizedBox(
          height: 186,
          child: spotlight == null
              ? const SizedBox.shrink()
              : _Spotlight(
                  channel: spotlight,
                  status: store.health.statusOf(spotlight),
                  favourite: store.favourites.contains(spotlight.id),
                ),
        ),
        const SizedBox(height: 22),
        _CategoryTabs(
          categories: _categories,
          selected: _category,
          countFor: (c) =>
              c == _allCategory ? _sectionChannels.length : _sectionChannels.where((x) => x.category == c).length,
          onSelect: (c) => setState(() {
            _category = c;
            _spotlight = null;
          }),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: visible.isEmpty
              ? _EmptyState(section: _section!)
              : GridView.builder(
                  key: PageStorageKey('$_section/$_category'),
                  padding: const EdgeInsets.fromLTRB(8, 14, 8, 48),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 20,
                    crossAxisSpacing: 20,
                    childAspectRatio: 1.36,
                  ),
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final channel = visible[i];
                    return _ChannelTile(
                      channel: channel,
                      status: store.health.statusOf(channel),
                      favourite: store.favourites.contains(channel.id),
                      autofocus: i == 0 && _section == GuideSection.all && _category == _allCategory,
                      onFocused: () => setState(() => _spotlight = channel),
                      onSelect: () => _watch(channel),
                      onMenu: () => store.favourites.toggle(channel.id),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildSettings() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TopBar(store: store, title: 'Settings'),
        const SizedBox(height: 36),
        // Scrolls once there are more rows than fit; moving focus with the
        // remote scrolls the focused row into view.
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 28),
            child: _SettingsPanel(store: store, clockWrong: _clockWrong),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Side menu

class _SideMenu extends StatelessWidget {
  const _SideMenu({
    required this.open,
    required this.selected,
    required this.sections,
    required this.nodes,
    required this.favouritesCount,
    required this.onOpenChanged,
    required this.onSelect,
    required this.onTapSelect,
  });

  final bool open;
  final GuideSection? selected;
  final List<GuideSection> sections;
  final Map<Object, FocusNode> nodes;
  final int favouritesCount;
  final ValueChanged<bool> onOpenChanged;
  final ValueChanged<GuideSection?> onSelect;

  /// The same, chosen with a click or touch instead of OK.
  final ValueChanged<GuideSection?> onTapSelect;

  /// Up/Down walk the menu items in order, Settings last. Left to Flutter's
  /// directional search, Down from the last section would land on a channel
  /// tile under the open menu instead of reaching Settings.
  KeyEventResult _onMenuKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.arrowDown && key != LogicalKeyboardKey.arrowUp) return KeyEventResult.ignored;
    final order = [for (final s in sections) nodes[s]!, nodes['settings']!];
    final i = order.indexWhere((n) => n.hasPrimaryFocus);
    if (i < 0) return KeyEventResult.ignored;
    final next = i + (key == LogicalKeyboardKey.arrowDown ? 1 : -1);
    if (next >= 0 && next < order.length) order[next].requestFocus();
    return KeyEventResult.handled; // at either end, stay in the menu
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: onOpenChanged,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: open ? _menuExpanded : _menuCollapsed,
        decoration: BoxDecoration(
          // Opaque even when open, so the page beneath never shows through.
          color: const Color(0xFF111114),
          border: const Border(right: BorderSide(color: AppColors.hairline)),
          boxShadow: open
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.6), blurRadius: 60, offset: const Offset(20, 0))]
              : const [],
        ),
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: _menuExpanded,
            maxWidth: _menuExpanded,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 30, 18, 30),
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onMenuKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 11),
                      child: Row(
                        children: [
                          const BrandMark(size: 34),
                          const SizedBox(width: 14),
                          AnimatedOpacity(
                            opacity: open ? 1 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: const Wordmark(fontSize: 22),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 44),
                    for (final s in sections)
                      _MenuItem(
                        icon: s.icon,
                        label: s.label,
                        badge: s == GuideSection.favourites && favouritesCount > 0 ? '$favouritesCount' : null,
                        node: nodes[s]!,
                        open: open,
                        selected: selected == s,
                        onSelect: () => onSelect(s),
                        onTap: () => onTapSelect(s),
                      ),
                    const Spacer(),
                    _MenuItem(
                      icon: Icons.tune_rounded,
                      label: 'Settings',
                      node: nodes['settings']!,
                      open: open,
                      selected: selected == null,
                      onSelect: () => onSelect(null),
                      onTap: () => onTapSelect(null),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.label,
    required this.node,
    required this.open,
    required this.selected,
    required this.onSelect,
    required this.onTap,
    this.badge,
  });

  final IconData icon;
  final String label;
  final FocusNode node;
  final bool open;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onTap;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: TvFocusable(
        focusNode: node,
        onTap: onTap,
        onSelect: onSelect,
        builder: (context, focused) {
          final color = focused
              ? AppColors.background
              : selected
                  ? AppColors.saffron
                  : AppColors.muted;
          return AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 52,
            width: open ? double.infinity : 56,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: focused
                  ? AppColors.ivory
                  : selected
                      ? AppColors.saffron.withValues(alpha: 0.10)
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(icon, size: 24, color: color),
                const SizedBox(width: 18),
                Expanded(
                  child: AnimatedOpacity(
                    opacity: open ? 1 : 0,
                    duration: const Duration(milliseconds: 160),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.clip,
                      softWrap: false,
                      style: TextStyle(
                        fontFamily: AppFonts.display,
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        letterSpacing: 0.3,
                        color: focused ? AppColors.background : (selected ? AppColors.ivory : AppColors.muted),
                      ),
                    ),
                  ),
                ),
                if (badge != null && open)
                  Text(
                    badge!,
                    style: TextStyle(
                      fontFamily: AppFonts.display,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: focused ? AppColors.background.withValues(alpha: 0.6) : AppColors.faint,
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Guide

class _TopBar extends StatelessWidget {
  const _TopBar({required this.store, required this.title});

  final ChannelStore store;
  final String title;

  @override
  Widget build(BuildContext context) {
    final checking = store.channels.any((c) => store.health.statusOf(c) == ChannelStatus.checking);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontFamily: AppFonts.display,
            fontWeight: FontWeight.w700,
            fontSize: 28,
            letterSpacing: 0.4,
            color: AppColors.ivory,
          ),
        ),
        const SizedBox(width: 20),
        Container(width: 1, height: 20, color: AppColors.hairline),
        const SizedBox(width: 20),
        _StatusDot(color: checking ? AppColors.muted : const Color(0xFF3FB27F)),
        const SizedBox(width: 8),
        Text(
          checking
              ? 'Checking channels…'
              : '${store.onlineCount} of ${store.channels.length} channels on air',
          style: AppText.caption.copyWith(fontSize: 15),
        ),
        const Spacer(),
        const Clock(),
      ],
    );
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

class _ClockBanner extends StatelessWidget {
  const _ClockBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.live.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.live.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.schedule_rounded, size: 20, color: AppColors.live),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'This projector’s date is set to ${formatDate(DateTime.now())}. Channels can’t connect '
              'until it’s correct: open Settings → Date & time and turn on automatic time.',
              style: AppText.caption.copyWith(fontSize: 14, color: AppColors.ivory),
            ),
          ),
        ],
      ),
    );
  }
}

/// The large preview of whichever channel has focus.
class _Spotlight extends StatelessWidget {
  const _Spotlight({required this.channel, required this.status, required this.favourite});

  final Channel channel;
  final ChannelStatus status;
  final bool favourite;

  @override
  Widget build(BuildContext context) {
    final offline = status == ChannelStatus.offline;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.015, 0), end: Offset.zero).animate(animation),
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      child: Row(
        key: ValueKey('${channel.id}/$status/$favourite'),
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Text('CH ${channel.numberLabel}', style: AppText.eyebrow),
                    const SizedBox(width: 14),
                    if (offline) const OutlineTag('OFF AIR', color: AppColors.muted) else const LiveBadge(),
                    if (favourite) ...[
                      const SizedBox(width: 12),
                      const Icon(Icons.star_rounded, size: 20, color: AppColors.saffron),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  channel.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w700,
                    fontSize: 56,
                    height: 1,
                    letterSpacing: -0.5,
                    color: AppColors.ivory,
                  ),
                ),
                const SizedBox(height: 12),
                _MetaLine(channel: channel, offline: offline),
                const SizedBox(height: 20),
                Row(
                  children: [
                    KeyHint(keyLabel: 'OK', action: offline ? 'Check again' : 'Watch'),
                    const SizedBox(width: 22),
                    KeyHint.menu(action: favourite ? 'Remove from favourites' : 'Add to favourites'),
                    const SizedBox(width: 22),
                    const KeyHint(keyLabel: 'BACK', action: 'Menu'),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 36),
          Opacity(
            opacity: offline ? 0.5 : 1,
            child: Container(
              width: 300,
              height: 170,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(color: AppColors.saffron.withValues(alpha: 0.10), blurRadius: 60),
                  BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 30, offset: const Offset(0, 16)),
                ],
              ),
              child: LogoPlate(
                channel: channel,
                radius: 14,
                padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 26),
                monogramSize: 52,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.channel, required this.offline});

  final Channel channel;
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final sources = channel.sources.length;
    final parts = [
      channel.category,
      ?channel.language,
      if (offline) 'Not streaming right now' else if (sources > 1) '$sources sources',
    ];
    final style = AppText.caption.copyWith(fontSize: 17, color: const Color(0xFFB9B4AB));
    return Row(
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Container(
                width: 4,
                height: 4,
                decoration: const BoxDecoration(color: AppColors.faint, shape: BoxShape.circle),
              ),
            ),
          Text(parts[i], style: style),
        ],
        if (channel.qualityLabel != null) ...[
          const SizedBox(width: 14),
          OutlineTag(channel.qualityLabel!),
        ],
      ],
    );
  }
}

class _CategoryTabs extends StatelessWidget {
  const _CategoryTabs({
    required this.categories,
    required this.selected,
    required this.countFor,
    required this.onSelect,
  });

  final List<String> categories;
  final String selected;
  final int Function(String) countFor;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: categories.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, i) {
          final category = categories[i];
          final isSelected = category == selected;
          return TvFocusable(
            scrollIntoView: true,
            onSelect: () => onSelect(category),
            builder: (context, focused) => AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: focused ? AppColors.ivory : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category,
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontWeight: FontWeight.w600,
                          fontSize: 18,
                          letterSpacing: 0.3,
                          color: focused
                              ? AppColors.background
                              : isSelected
                                  ? AppColors.ivory
                                  : AppColors.muted,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${countFor(category)}',
                        style: TextStyle(
                          fontFamily: AppFonts.display,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                          color: focused ? AppColors.background.withValues(alpha: 0.6) : AppColors.faint,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 2,
                    width: isSelected ? 22 : 0,
                    color: focused ? AppColors.background : AppColors.saffron,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ChannelTile extends StatelessWidget {
  const _ChannelTile({
    required this.channel,
    required this.status,
    required this.favourite,
    required this.onSelect,
    required this.onFocused,
    required this.onMenu,
    this.autofocus = false,
  });

  final Channel channel;
  final ChannelStatus status;
  final bool favourite;
  final VoidCallback onSelect;
  final VoidCallback onFocused;
  final VoidCallback onMenu;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final offline = status == ChannelStatus.offline;
    return TvFocusable(
      autofocus: autofocus,
      scrollIntoView: true,
      onSelect: onSelect,
      onMenu: onMenu,
      onFocusChange: (f) {
        if (f) onFocused();
      },
      builder: (context, focused) => AnimatedScale(
        scale: focused ? 1.06 : 1,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: offline && !focused ? 0.45 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: focused ? AppColors.saffron : AppColors.hairline, width: 2),
              boxShadow: focused
                  ? [
                      BoxShadow(color: Colors.black.withValues(alpha: 0.55), blurRadius: 28, offset: const Offset(0, 14)),
                      BoxShadow(color: AppColors.saffron.withValues(alpha: 0.22), blurRadius: 22),
                    ]
                  : const [],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        LogoPlate(channel: channel, focused: focused),
                        if (favourite)
                          const Positioned(
                            top: 6,
                            right: 6,
                            child: Icon(Icons.star_rounded, size: 18, color: AppColors.saffron),
                          ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: 42,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Row(
                        children: [
                          Text(
                            channel.numberLabel,
                            style: TextStyle(
                              fontFamily: AppFonts.display,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                              color: focused ? AppColors.saffron : AppColors.faint,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              channel.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: AppFonts.body,
                                fontWeight: FontWeight.w500,
                                fontSize: 15,
                                color: focused ? AppColors.ivory : const Color(0xFFC9C4BB),
                              ),
                            ),
                          ),
                          if (offline)
                            const Text(
                              'OFF AIR',
                              style: TextStyle(
                                fontFamily: AppFonts.display,
                                fontWeight: FontWeight.w600,
                                fontSize: 11,
                                letterSpacing: 1,
                                color: AppColors.faint,
                              ),
                            )
                          else if (channel.qualityLabel != null && channel.qualityLabel != 'SD')
                            OutlineTag(channel.qualityLabel!, color: focused ? AppColors.ivory : AppColors.faint),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.section});

  final GuideSection section;

  @override
  Widget build(BuildContext context) {
    final favourites = section == GuideSection.favourites;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(favourites ? Icons.star_outline_rounded : Icons.tv_off_rounded, size: 44, color: AppColors.faint),
          const SizedBox(height: 14),
          Text(
            favourites ? 'No favourites yet' : 'No channels here',
            style: const TextStyle(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w600,
              fontSize: 24,
              color: AppColors.ivory,
            ),
          ),
          if (favourites) ...[
            const SizedBox(height: 8),
            Text(
              'Highlight a channel and press ≡ on the remote to add it here.',
              style: AppText.caption.copyWith(fontSize: 16),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Settings

class _SettingsPanel extends StatelessWidget {
  const _SettingsPanel({required this.store, required this.clockWrong});

  final ChannelStore store;
  final bool clockWrong;

  @override
  Widget build(BuildContext context) {
    final checking = store.health.running;
    final local = store.allChannels.where((c) => c.region == ChannelRegion.local).toList();
    final world = store.allChannels.where((c) => c.region == ChannelRegion.international).toList();
    final showWorld = store.settings.showInternational;
    int onAir(List<Channel> l) => l.where((c) => store.health.statusOf(c) == ChannelStatus.online).length;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 760),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SettingsRow(
            icon: Icons.refresh_rounded,
            title: 'Check channels now',
            value: checking ? 'Checking…' : 'Automatic every 3 min · ${store.onlineCount} of ${store.channels.length} on air',
            autofocus: true,
            onSelect: checking ? null : store.health.checkAll,
          ),
          _SettingsRow(
            icon: Icons.cell_tower_rounded,
            title: 'Sri Lankan channels',
            value: '${onAir(local)} of ${local.length} on air',
          ),
          _SettingsRow(
            icon: Icons.public_rounded,
            title: 'International channels',
            value: showWorld ? 'News, sports & movies · ${onAir(world)} of ${world.length} on air' : 'Hidden',
            toggle: showWorld,
            onSelect: () => store.settings.setShowInternational(!showWorld),
          ),
          _SettingsRow(
            icon: Icons.history_rounded,
            title: 'Open on last channel',
            value: store.settings.startOnLastChannel ? 'Starts playing what you watched last' : 'Starts on the guide',
            toggle: store.settings.startOnLastChannel,
            onSelect: () => store.settings.setStartOnLastChannel(!store.settings.startOnLastChannel),
          ),
          ListenableBuilder(
            listenable: store.sleepTimer,
            builder: (context, _) {
              final timer = store.sleepTimer;
              return _SettingsRow(
                icon: Icons.bedtime_rounded,
                title: 'Sleep timer',
                value: timer.active
                    ? '${timer.minutes} min · ${timer.minutesLeft} min left'
                    : 'Off · OK to choose 30, 60, 90 or 120 min',
                onSelect: timer.cycle,
              );
            },
          ),
          _SettingsRow(
            icon: Icons.power_settings_new_rounded,
            title: 'Open when projector turns on',
            value: store.settings.startOnBoot ? 'Lanka Live starts with the projector' : 'Off',
            toggle: store.settings.startOnBoot,
            onSelect: () => _toggleStartOnBoot(context),
          ),
          ListenableBuilder(
            listenable: store.updater,
            builder: (context, _) => _SettingsRow(
              icon: Icons.system_update_rounded,
              title: 'App updates',
              value: _updateLabel(store.updater),
              warning: store.updater.state == UpdateState.available,
              onSelect: store.updater.state == UpdateState.checking ||
                      store.updater.state == UpdateState.downloading
                  ? null
                  : () => _onUpdateSelected(context),
            ),
          ),
          _SettingsRow(
            icon: Icons.cloud_sync_rounded,
            title: 'Channel list',
            value: store.updatedOnline ? 'Updated online at start-up' : 'Built-in list (offline at start-up)',
          ),
          _SettingsRow(
            icon: Icons.schedule_rounded,
            title: 'Date & time',
            value: clockWrong ? 'Wrong — set it in Android Settings' : 'Correct',
            warning: clockWrong,
          ),
          _SettingsRow(
            icon: Icons.info_outline_rounded,
            title: 'Lanka Live',
            value: 'Version ${store.updater.installedVersion ?? '–'}',
          ),
        ],
      ),
    );
  }

  /// Turning it on also makes sure Android will allow it: from Android 10
  /// an app may only open itself at boot with "Display over other apps".
  Future<void> _toggleStartOnBoot(BuildContext context) async {
    final settings = store.settings;
    if (settings.startOnBoot) {
      settings.setStartOnBoot(false);
      return;
    }
    settings.setStartOnBoot(true);
    if (await SystemChannel.canStartOnBoot()) return;
    final opened = await SystemChannel.openStartOnBootSettings();
    if (!context.mounted) return;
    showTvNotice(
      context,
      opened
          ? 'Turn on "Display over other apps" for Lanka Live so it can open at start-up.'
          : 'This projector needs "Display over other apps" allowed for Lanka Live to open at start-up.',
      icon: Icons.power_settings_new_rounded,
    );
  }

  static String _updateLabel(AppUpdater updater) => switch (updater.state) {
        UpdateState.idle || UpdateState.checking => 'Checking…',
        UpdateState.upToDate => 'Up to date',
        UpdateState.available => 'Version ${updater.release!.version} available · OK to install',
        UpdateState.downloading => 'Downloading… ${(updater.progress * 100).round()}%',
        UpdateState.failed => '${updater.error ?? 'Check failed'} · OK to try again',
      };

  Future<void> _onUpdateSelected(BuildContext context) async {
    final updater = store.updater;
    if (updater.state != UpdateState.available) {
      updater.check();
      return;
    }
    final message = await updater.downloadAndInstall();
    if (message != null && context.mounted) {
      showTvNotice(context, message, icon: Icons.system_update_rounded);
    }
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.value,
    this.onSelect,
    this.autofocus = false,
    this.warning = false,
    this.toggle,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback? onSelect;
  final bool autofocus;
  final bool warning;

  /// When set, the row is an on/off switch showing this state.
  final bool? toggle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TvFocusable(
        autofocus: autofocus,
        onSelect: onSelect,
        builder: (context, focused) => AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(
            color: focused ? AppColors.surfaceRaised : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: focused ? AppColors.saffron : AppColors.hairline, width: 1.5),
          ),
          child: Row(
            children: [
              Icon(icon, size: 22, color: focused ? AppColors.saffron : AppColors.muted),
              const SizedBox(width: 18),
              Text(
                title,
                style: const TextStyle(
                  fontFamily: AppFonts.display,
                  fontWeight: FontWeight.w600,
                  fontSize: 19,
                  color: AppColors.ivory,
                ),
              ),
              const Spacer(),
              Text(
                value,
                style: AppText.caption.copyWith(
                  fontSize: 16,
                  color: warning ? AppColors.live : AppColors.muted,
                ),
              ),
              if (toggle != null) ...[
                const SizedBox(width: 16),
                _Switch(on: toggle!),
              ] else if (onSelect != null) ...[
                const SizedBox(width: 12),
                Icon(Icons.chevron_right_rounded, color: focused ? AppColors.ivory : AppColors.faint),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// TV-style on/off switch, flipped with OK.
class _Switch extends StatelessWidget {
  const _Switch({required this.on});

  final bool on;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: 50,
      height: 28,
      padding: const EdgeInsets.all(3),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? AppColors.saffron : AppColors.hairline,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: on ? AppColors.background : AppColors.muted,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
