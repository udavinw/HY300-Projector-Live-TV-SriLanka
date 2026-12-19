import 'package:flutter/services.dart';

/// Android features with no Flutter plugin here (MainActivity.kt). Every
/// call fails safe, so the app still runs if the native side is missing.
abstract final class SystemChannel {
  static const _channel = MethodChannel('lanka_tv/system');

  static Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } catch (_) {
      return null;
    }
  }

  /// The installed version name, e.g. "1.4.1".
  static Future<String?> appVersion() => _call<String>('appVersion');

  static Future<String?> cacheDir() => _call<String>('cacheDir');

  /// Whether Android will let the app open itself at boot.
  static Future<bool> canStartOnBoot() async => await _call<bool>('canStartOnBoot') ?? false;

  /// Opens "Display over other apps" for this app. False if the device has no such screen.
  static Future<bool> openStartOnBootSettings() async => await _call<bool>('openStartOnBootSettings') ?? false;

  /// Whether the app may install APKs ("Install unknown apps").
  static Future<bool> canInstallUpdates() async => await _call<bool>('canInstallUpdates') ?? false;

  static Future<bool> openInstallSettings() async => await _call<bool>('openInstallSettings') ?? false;

  /// Hands a downloaded APK to Android's installer.
  static Future<bool> installApk(String path) async => await _call<bool>('installApk', {'path': path}) ?? false;
}
