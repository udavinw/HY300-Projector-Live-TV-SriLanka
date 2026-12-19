import 'dart:async';
import 'dart:io' show HttpDate;

import 'package:http/http.dart' as http;

/// Projectors and TV boxes often have no clock battery and come up with
/// the wrong date. Secure (HTTPS) streams then fail certificate checks, so
/// every channel looks offline. These checks spot that so the app can say so.

/// The day this version was released. A device date before this is
/// certainly wrong, and this check needs no network. Update on each release.
final kReleaseDate = DateTime.utc(2026, 12, 19);

/// Plain-HTTP endpoints whose responses carry a Date header. Plain HTTP is
/// used because HTTPS itself fails when the clock is wrong.
const _timeEndpoints = [
  'http://connectivitycheck.gstatic.com/generate_204',
  'http://clients3.google.com/generate_204',
  'http://www.msftconnecttest.com/connecttest.txt',
  'http://captive.apple.com/hotspot-detect.html',
];

/// How far the device clock is from real time, using whichever endpoint
/// answers first; null if none answer (no internet, for instance).
Future<Duration?> deviceClockOffset({Duration timeout = const Duration(seconds: 15)}) {
  final result = Completer<Duration?>();
  var pending = _timeEndpoints.length;

  for (final url in _timeEndpoints) {
    () async {
      try {
        final response = await http.head(Uri.parse(url)).timeout(timeout);
        final header = response.headers['date'];
        if (header != null && !result.isCompleted) {
          result.complete(DateTime.now().toUtc().difference(HttpDate.parse(header)));
        }
      } catch (_) {
        // Another endpoint may still answer.
      } finally {
        pending--;
        if (pending == 0 && !result.isCompleted) result.complete(null);
      }
    }();
  }
  return result.future;
}

/// True when the device's date is wrong enough to break secure streams.
Future<bool> isDeviceClockWrong() async {
  final now = DateTime.now().toUtc();
  if (now.isBefore(kReleaseDate.subtract(const Duration(days: 1)))) return true;
  final offset = await deviceClockOffset();
  return offset != null && offset.abs() > const Duration(hours: 12);
}
