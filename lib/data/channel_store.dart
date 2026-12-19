import 'package:flutter/material.dart';

import '../models/channel.dart';
import 'channel_health.dart';
import 'app_updater.dart';
import 'favourites.dart';
import 'sleep_timer.dart';
import 'view_settings.dart';

/// The menu sections, shared by the home menu and the in-player channel list.
enum GuideSection {
  all('All channels', Icons.live_tv_rounded),
  local('Sri Lanka', Icons.cell_tower_rounded),
  international('World', Icons.public_rounded),
  sports('Sports', Icons.sports_soccer_rounded),
  movies('Movies', Icons.movie_rounded),
  favourites('Favourites', Icons.star_rounded);

  const GuideSection(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// Everything the screens share: the channel list, live health, favourites
/// and viewer settings.
class ChannelStore {
  ChannelStore({required List<Channel> channels, required this.updatedOnline, required this.sleepTimer})
      : allChannels = channels,
        health = ChannelHealth(channels),
        favourites = Favourites(),
        settings = ViewSettings(),
        updater = AppUpdater();

  /// Every channel, including any hidden by settings.
  final List<Channel> allChannels;
  final bool updatedOnline;
  final ChannelHealth health;
  final Favourites favourites;
  final ViewSettings settings;

  /// App-wide, so it keeps running between the guide and the player.
  final SleepTimer sleepTimer;

  /// New versions from GitHub Releases (the app is sideloaded).
  final AppUpdater updater;

  Future<void> loadPreferences() => Future.wait([favourites.load(), settings.load()]);

  /// Rebuild when health, favourites or settings change.
  Listenable get changes => Listenable.merge([health, favourites, settings]);

  /// The channels the viewer has chosen to see.
  List<Channel> get channels => settings.showInternational
      ? allChannels
      : allChannels.where((c) => c.region == ChannelRegion.local).toList();

  /// Menu sections that apply with the current settings.
  List<GuideSection> get sections => [
        for (final s in GuideSection.values)
          if (s != GuideSection.international || settings.showInternational) s,
      ];

  List<Channel> channelsIn(GuideSection section) {
    final visible = channels;
    return switch (section) {
      GuideSection.all => visible,
      GuideSection.local => visible.where((c) => c.region == ChannelRegion.local).toList(),
      GuideSection.international => visible.where((c) => c.region == ChannelRegion.international).toList(),
      GuideSection.sports => visible.where((c) => c.category == 'Sports').toList(),
      GuideSection.movies => visible.where((c) => c.category == 'Movies').toList(),
      GuideSection.favourites => visible.where((c) => favourites.contains(c.id)).toList(),
    };
  }

  int get onlineCount => channels.where((c) => health.statusOf(c) == ChannelStatus.online).length;
}
