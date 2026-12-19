import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'system_channel.dart';

enum UpdateState { idle, checking, upToDate, available, downloading, failed }

/// A newer release on GitHub.
class AppRelease {
  const AppRelease({required this.version, required this.apkUrl, required this.apkSize});

  final String version;
  final String apkUrl;
  final int apkSize;
}

/// The app is sideloaded, so updates come from the repository's GitHub
/// Releases: the latest release's tag ("v1.5.0") is compared with the
/// installed version and its .apk asset is downloaded and installed.
class AppUpdater extends ChangeNotifier {
  AppUpdater({http.Client? client}) : _client = client ?? http.Client();

  static const latestReleaseUrl =
      'https://api.github.com/repos/udavinw/HY300-Projector-Live-TV-SriLanka/releases/latest';

  final http.Client _client;

  UpdateState _state = UpdateState.idle;
  String? _installedVersion;
  AppRelease? _release;
  double _progress = 0;
  String? _error;

  UpdateState get state => _state;
  String? get installedVersion => _installedVersion;
  AppRelease? get release => _release;

  /// Download progress, 0 to 1.
  double get progress => _progress;
  String? get error => _error;

  void _set(UpdateState state, {String? error}) {
    _state = state;
    _error = error;
    notifyListeners();
  }

  /// Looks for a newer release. Quiet on failure: offline is normal.
  Future<void> check() async {
    if (_state == UpdateState.checking || _state == UpdateState.downloading) return;
    _set(UpdateState.checking);
    _installedVersion ??= await SystemChannel.appVersion();
    try {
      final response = await _client
          .get(Uri.parse(latestReleaseUrl), headers: {'Accept': 'application/vnd.github+json'})
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        // 404: the repository has no release yet (or isn't public).
        _set(UpdateState.failed, error: response.statusCode == 404 ? 'No updates published yet' : 'Update server unavailable');
        return;
      }
      final release = parseRelease(response.body);
      final installed = _installedVersion;
      if (release != null && installed != null && isNewer(release.version, installed)) {
        _release = release;
        _set(UpdateState.available);
      } else {
        _set(UpdateState.upToDate);
      }
    } catch (_) {
      _set(UpdateState.failed, error: 'Could not reach GitHub');
    }
  }

  /// Downloads the APK and opens Android's installer. Returns a message to
  /// show if the viewer has something to do first, else null.
  Future<String?> downloadAndInstall() async {
    final release = _release;
    if (release == null || _state == UpdateState.downloading) return null;

    if (!await SystemChannel.canInstallUpdates()) {
      final opened = await SystemChannel.openInstallSettings();
      return opened
          ? 'Allow Lanka Live to install apps, then press OK on App updates again.'
          : 'Allow "Install unknown apps" for Lanka Live in Android Settings.';
    }

    final dir = await SystemChannel.cacheDir();
    if (dir == null) {
      _set(UpdateState.failed, error: 'No storage for the download');
      return null;
    }
    _progress = 0;
    _set(UpdateState.downloading);
    final file = File('$dir/lanka-live-${release.version}.apk');
    try {
      final response = await _client.send(http.Request('GET', Uri.parse(release.apkUrl)));
      if (response.statusCode != 200) throw HttpException('HTTP ${response.statusCode}');
      final total = response.contentLength ?? release.apkSize;
      final sink = file.openWrite();
      var received = 0;
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (total > 0) {
          _progress = received / total;
          notifyListeners();
        }
      }
      await sink.close();
    } catch (_) {
      _set(UpdateState.failed, error: 'Download failed');
      return null;
    }
    _set(UpdateState.available);
    if (!await SystemChannel.installApk(file.path)) {
      return 'Could not open the installer.';
    }
    return null;
  }
}

/// The release's version and APK, or null if it has no APK attached.
@visibleForTesting
AppRelease? parseRelease(String body) {
  final data = jsonDecode(body) as Map<String, dynamic>;
  final tag = (data['tag_name'] as String? ?? '').trim();
  final version = tag.startsWith(RegExp('[vV]')) ? tag.substring(1) : tag;
  for (final asset in (data['assets'] as List? ?? const []).cast<Map<String, dynamic>>()) {
    final name = asset['name'] as String? ?? '';
    if (name.toLowerCase().endsWith('.apk')) {
      return AppRelease(
        version: version,
        apkUrl: asset['browser_download_url'] as String,
        apkSize: asset['size'] as int? ?? 0,
      );
    }
  }
  return null;
}

/// Whether [candidate] ("1.5.0") is a later version than [installed]
/// ("1.4.1"). Build suffixes ("+6", "-beta") are ignored.
@visibleForTesting
bool isNewer(String candidate, String installed) {
  List<int> parts(String v) =>
      v.split(RegExp(r'[+\-]')).first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final a = parts(candidate), b = parts(installed);
  for (var i = 0; i < 3; i++) {
    final x = i < a.length ? a[i] : 0, y = i < b.length ? b[i] : 0;
    if (x != y) return x > y;
  }
  return false;
}
