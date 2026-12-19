import 'dart:async';
import 'dart:io' show HttpDate;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Projectors and TV boxes often have no clock battery and come up with
/// the wrong date. Secure (HTTPS) streams then fail certificate checks, so
/// every channel looks offline. These checks spot that so the app can say so.

/// The day this version was released. A device date before this is
/// certainly wrong, and this check needs no network. Update on each release.
final kReleaseDate = DateTime.utc(2026, 12, 19);

/// Further off than this and secure streams fail.
const _wrongBy = Duration(hours: 12);

/// Two servers within this of each other agree on the time.
const _agreement = Duration(minutes: 5);

/// Plain-HTTP endpoints whose responses carry a Date header. Plain HTTP is
/// used because HTTPS itself fails when the clock is wrong.
const _timeEndpoints = [
  'http://connectivitycheck.gstatic.com/generate_204',
  'http://clients3.google.com/generate_204',
  'http://www.msftconnecttest.com/connecttest.txt',
  'http://captive.apple.com/hotspot-detect.html',
];

/// The server's current time from a response's headers. A reply served from
/// a cache keeps the Date it was first made with, days ago sometimes, and
/// says how long it has been cached in Age: the real time is Date + Age.
@visibleForTesting
DateTime? serverTimeFromHeaders(Map<String, String> headers) {
  final date = headers['date'];
  if (date == null) return null;
  final DateTime parsed;
  try {
    parsed = HttpDate.parse(date);
  } catch (_) {
    return null;
  }
  final age = int.tryParse(headers['age']?.trim() ?? '') ?? 0;
  return parsed.add(Duration(seconds: age < 0 ? 0 : age));
}

/// One time from several servers' answers, so that one wrong server can't
/// make a correct clock look wrong: the middle answer. With two middle ones,
/// the smaller, so a split vote doesn't raise a false alarm.
@visibleForTesting
Duration? consensusOffset(List<Duration> offsets) {
  if (offsets.isEmpty) return null;
  final sorted = [...offsets]..sort();
  final mid = sorted.length ~/ 2;
  if (sorted.length.isOdd) return sorted[mid];
  final a = sorted[mid - 1], b = sorted[mid];
  return a.abs() <= b.abs() ? a : b;
}

/// How far the device clock is from real time; null if no server answers
/// (no internet, for instance). Returns as soon as two servers agree,
/// otherwise once every server has answered or given up.
Future<Duration?> deviceClockOffset({Duration timeout = const Duration(seconds: 15)}) {
  final result = Completer<Duration?>();
  final offsets = <Duration>[];
  var pending = _timeEndpoints.length;

  for (final url in _timeEndpoints) {
    () async {
      try {
        // Ask caches on the way for a fresh answer; Age covers any that don't.
        final response = await http.head(
          Uri.parse(url),
          headers: const {'Cache-Control': 'no-cache', 'Pragma': 'no-cache'},
        ).timeout(timeout);
        final serverTime = serverTimeFromHeaders(response.headers);
        if (serverTime != null && !result.isCompleted) {
          final offset = DateTime.now().toUtc().difference(serverTime);
          if (offsets.any((o) => (o - offset).abs() <= _agreement)) {
            result.complete(offset);
          }
          offsets.add(offset);
        }
      } catch (_) {
        // Another endpoint may still answer.
      } finally {
        pending--;
        if (pending == 0 && !result.isCompleted) result.complete(consensusOffset(offsets));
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
  return offset != null && offset.abs() > _wrongBy;
}
