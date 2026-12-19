<div align="center">

# Lanka Live

**Live Sri Lankan television for Android projectors and TV boxes, built for the remote control.**

![Platform](https://img.shields.io/badge/platform-Android%20TV%20%7C%20projectors-3ddc84)
![Flutter](https://img.shields.io/badge/Flutter-3.44-02569B?logo=flutter)
![Version](https://img.shields.io/badge/version-1.4.1-E9A13B)

<img src="docs/screenshots/guide.png" alt="The channel guide: a large preview of the focused channel above a grid of channel tiles" width="100%">

</div>

Lanka Live brings Sri Lanka's national and private channels to the big screen, with international news, sports and movie channels alongside them. It's designed for cheap Android projectors such as the HY300: everything works from a D-pad remote, the interface scales cleanly from 720p to 4K, and the app works around broken streams so viewers don't have to.

## Contents

- [Features](#features)
- [Screenshots](#screenshots)
- [Remote control](#remote-control)
- [Install on a projector](#install-on-a-projector)
- [Settings](#settings)
- [Build from source](#build-from-source)
- [Publishing an update](#publishing-an-update)
- [How it works](#how-it-works)
- [Project structure](#project-structure)
- [Disclaimer](#disclaimer)

## Features

### Watching
- **60 channels** in a cable-style line-up: Sri Lankan channels from **01**, international news from **101**, sports from **201** and movies from **301**.
- **Type a channel number** on the remote (`1` `0` `1`) to jump straight to it, like a real TV.
- **Opens on the last channel you watched**, so it behaves like a TV from the moment it starts. Back takes you to the guide.
- **Channel up/down zapping** that changes the picture instantly and opens the stream once you stop pressing.
- **Channel list over the video** (press OK) with sections for Sri Lanka, World, Sports and Movies.
- **Favourites**: press ≡ Menu on any channel.

### Reliability
- **Automatic source fallback.** Many channels have several streams. If one fails or drops mid-programme, the next is tried without the viewer doing anything.
- **Live channel health.** Every channel is checked at start-up and every 3 minutes. Dead channels are marked *Off air* and skipped while zapping, then return by themselves when they come back.
- **Always-current channel list.** A catalogue is bundled with the app, and the live [iptv-org](https://github.com/iptv-org/iptv) lists are merged in at start-up, so moved streams keep working without an app update.
- **Wrong-clock detection.** A projector with a wrong date can't open secure streams. Lanka Live spots this and says so, instead of showing "no signal".

### Projector-friendly
- **Sleep timer** (30, 60, 90 or 120 min) with a one-minute warning that any button cancels.
- **Open when the projector turns on**, so it can be the first thing on screen.
- **In-app updates** from GitHub Releases: download and install new versions straight from Settings.
- **Keeps the screen awake** while video plays, and lets the projector sleep when you leave.

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/number-entry.png" alt="Player with the info bar and a typed channel number"></td>
    <td width="50%"><img src="docs/screenshots/settings.png" alt="Settings page"></td>
  </tr>
  <tr>
    <td><b>Watching.</b> The info bar shows the channel, quality and active source, with the next and previous channels. Typing <code>1</code> <code>0</code> shows the box at top right and previews the channel it will tune to.</td>
    <td><b>Settings.</b> International channels, open on last channel, sleep timer, start with the projector, app updates and a date &amp; time check.</td>
  </tr>
</table>

<table>
  <tr>
    <td width="32%" valign="top"><img src="docs/screenshots/channel-list.png" alt="Channel list panel"></td>
    <td valign="top">
      <b>Channel list.</b> Press OK while watching. <kbd>◀</kbd> <kbd>▶</kbd> switch between Home, All, Sri Lanka, World, Sports and Movies. <kbd>▲</kbd> <kbd>▼</kbd> skip channels that are off air.
      <br><br>
      <b>Sleep timer</b>, shown next to the clock while it runs:
      <br><br>
      <img src="docs/screenshots/sleep-countdown.png" alt="Sleep in 30 min, next to the clock" width="420">
      <br><br>
      <b>Start-up</b>
      <br><br>
      <img src="docs/screenshots/splash.png" alt="Splash screen" width="100%">
    </td>
  </tr>
</table>

## Remote control

| Button | In the guide | While watching |
| --- | --- | --- |
| <kbd>OK</kbd> | Watch the focused channel | Open the channel list |
| <kbd>▲</kbd> <kbd>▼</kbd> / <kbd>CH+</kbd> <kbd>CH−</kbd> | Move | Next / previous channel (skips off-air ones) |
| <kbd>◀</kbd> <kbd>▶</kbd> | Move, open the side menu | Show the info bar · switch sections in the channel list |
| <kbd>0</kbd>–<kbd>9</kbd> | | Tune by channel number |
| <kbd>≡</kbd> Menu | Add to / remove from favourites | Show or hide the info bar |
| <kbd>BACK</kbd> | Open the side menu · exit | Close the list · cancel a number · back to the guide |

Typed numbers tune as soon as no longer number could still match. Otherwise they tune after a short pause, or straight away when you press OK.

## Install on a projector

1. Download the latest `LankaLive-vX.Y.Z.apk` from **[Releases](../../releases/latest)**.
2. Copy it to the projector (USB stick, or a file-sharing app such as *Send Files to TV*), or install it from a computer:
   ```sh
   adb connect <projector-ip>
   adb install -r LankaLive-v1.4.1.apk
   ```
3. If Android asks, allow your file manager to **install unknown apps**.
4. Open **Lanka Live** from the home screen. It appears in both the regular and the Android TV launcher.

After the first install, later versions can be installed from **Settings › App updates**.

## Settings

| Setting | What it does |
| --- | --- |
| **Check channels now** | Re-checks every channel straight away (this also happens every 3 minutes). |
| **International channels** | Shows or hides the World, Sports and Movies channels. |
| **Open on last channel** | Starts playing the last channel you watched when the app opens. On by default. |
| **Sleep timer** | Press OK to step through Off → 30 → 60 → 90 → 120 min. In the last minute a warning appears, and any button cancels it. At zero the app closes so the projector can sleep. |
| **Open when projector turns on** | Starts Lanka Live when the projector boots. Off by default. |
| **App updates** | Checks GitHub Releases. When a newer version exists, press OK to download and install it. |
| **Date & time** | Warns when the device clock is wrong, which breaks secure streams. |

<details>
<summary><b>"Open when projector turns on" doesn't work</b></summary>

From Android 10, an app can only open itself at boot if it's allowed to **display over other apps**. Turning the setting on opens that permission screen. Some projector firmware hides the screen. If yours does, grant the permission once from a computer:

```sh
adb shell appops set com.lankavision.lanka_tv SYSTEM_ALERT_WINDOW allow
```
</details>

<details>
<summary><b>A channel says "Off air"</b></summary>

The broadcaster's stream isn't answering right now. Lanka Live checks again every 3 minutes, and selecting an off-air channel checks it once more on the spot. Some channels only stream online for part of the day. The player says so when a channel like that fails.
</details>

## Build from source

**Requirements:** Flutter 3.44+ (Dart 3.12), Android SDK, and JDK 17.

```sh
git clone https://github.com/udavinw/HY300-Projector-Live-TV-SriLanka.git
cd HY300-Projector-Live-TV-SriLanka
flutter pub get
flutter run                      # on a connected device or emulator
flutter test                     # unit tests
flutter build apk --release      # build/app/outputs/flutter-apk/app-release.apk
```

**Release signing.** Put your keystore details in `android/key.properties` (git ignores this file):

```properties
storeFile=../lanka-live.jks
storePassword=…
keyAlias=…
keyPassword=…
```

Without it, release builds fall back to the debug key, which is fine for testing. Every release must be signed with the **same key**, or Android refuses to install it over the previous version.

## Publishing an update

The in-app updater reads this repository's **latest GitHub Release**.

1. Bump `version:` in [pubspec.yaml](pubspec.yaml), for example `1.5.0+7`.
2. Build the release APK, signed with your usual key.
3. Create a GitHub Release tagged **`v1.5.0`** (the version without the `+build` part) and attach the `.apk`.

At start-up, projectors running an older version say a new version is available, and **Settings › App updates** installs it. The repository must be **public** for this to work, because the app doesn't sign in to GitHub.

## How it works

```
assets/data/catalog.json ─┐
                          ├─► ChannelRepository ─► ChannelStore ─┬─► Guide (dashboard_screen)
iptv-org live M3U lists ──┘     merge + number                   └─► Player (player_screen)
                                                                       │
ChannelHealth ◄── checks every 3 min ── marks Off air, orders sources ◄┘
```

- **Catalogue.** A bundled list of every Sri Lankan stream that iptv-org lists, plus official international news, sports and movie streams. At start-up the live iptv-org lists are fetched and merged in as extra sources. If the device is offline, the bundled list still works.
- **Numbering.** Local channels are numbered in guide order (national broadcasters first). International channels are numbered in blocks: 101 news, 201 sports, 301 movies.
- **Playback.** `video_player` (ExoPlayer on Android) plays HLS. Each source gets 15 seconds to start before the next one is tried. The source that worked last time is tried first.
- **Native features.** Starting on boot and installing APKs have no Flutter plugin here. They are implemented in a small platform channel ([MainActivity.kt](android/app/src/main/kotlin/com/lankavision/lanka_tv/MainActivity.kt), [BootReceiver.kt](android/app/src/main/kotlin/com/lankavision/lanka_tv/BootReceiver.kt)).

## Project structure

```
lib/
├── main.dart                 App shell, 1280-wide design canvas, sleep warning overlay
├── app/theme.dart            Colours, fonts, text styles
├── models/channel.dart       Channel and StreamSource
├── data/
│   ├── channel_repository.dart   Catalogue + live M3U parsing, merging, numbering
│   ├── channel_store.dart        Shared state for all screens
│   ├── channel_health.dart       Background on-air checks
│   ├── number_entry.dart         Typed channel number logic
│   ├── sleep_timer.dart          Sleep timer
│   ├── app_updater.dart          GitHub Releases update check + download
│   ├── system_channel.dart       Dart side of the Android platform channel
│   ├── view_settings.dart        Saved preferences
│   ├── favourites.dart           Saved favourites
│   └── clock_check.dart          Wrong-device-clock detection
├── screens/                  Splash, guide (dashboard) and player
└── widgets/                  Remote-friendly focusable tiles, logos, badges, notices
```

## Disclaimer

Lanka Live doesn't host, store or re-broadcast any video. It plays publicly available streams published by the broadcasters themselves and listed by the community-maintained [iptv-org](https://github.com/iptv-org/iptv) project. All channel names, logos and programmes belong to their respective owners. Stream availability is up to each broadcaster and can change at any time.
