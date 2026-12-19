import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lanka_tv/data/app_updater.dart';
import 'package:lanka_tv/data/clock_check.dart';
import 'package:lanka_tv/data/number_entry.dart';
import 'package:lanka_tv/data/sleep_timer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // the sleep timer listens to the keyboard

  group('channel number entry', () {
    // Local 1–14, international 101–104, sports 201–202, movies 301.
    final numbers = [for (var i = 1; i <= 14; i++) i, 101, 102, 103, 104, 201, 202, 301];

    test('waits while a longer number could still be meant', () {
      expect(NumberEntry.canExtend('1', numbers), isTrue); // 1, 10–14, 101…
      expect(NumberEntry.canExtend('10', numbers), isTrue); // 10 or 101–104
      expect(NumberEntry.canExtend('2', numbers), isTrue); // 2 or 201
      expect(NumberEntry.canExtend('20', numbers), isTrue); // 201, 202
    });

    test('tunes at once when nothing longer matches', () {
      expect(NumberEntry.canExtend('5', numbers), isFalse);
      expect(NumberEntry.canExtend('14', numbers), isFalse);
      expect(NumberEntry.canExtend('101', numbers), isFalse); // three digits is the most
      expect(NumberEntry.canExtend('9', numbers), isFalse); // no channel 9, tuned (and refused) at once
    });

    test('leading zeros keep waiting', () {
      expect(NumberEntry.canExtend('0', numbers), isTrue);
      expect(NumberEntry.canExtend('01', numbers), isTrue); // 01 → could be 010–014
      expect(NumberEntry.canExtend('05', numbers), isFalse);
    });
  });

  group('update check', () {
    test('compares versions numerically', () {
      expect(isNewer('1.5.0', '1.4.1'), isTrue);
      expect(isNewer('1.10.0', '1.9.9'), isTrue);
      expect(isNewer('2.0', '1.9.9'), isTrue);
      expect(isNewer('1.4.1', '1.4.1'), isFalse);
      expect(isNewer('1.4.0', '1.4.1'), isFalse);
      expect(isNewer('1.4.2+7', '1.4.1'), isTrue);
    });

    test('reads the tag and the APK asset of a release', () {
      final release = parseRelease('''
        {"tag_name": "v1.5.0", "assets": [
          {"name": "notes.txt", "browser_download_url": "https://x/notes.txt", "size": 10},
          {"name": "LankaLive-v1.5.0.apk", "browser_download_url": "https://x/app.apk", "size": 4200}
        ]}''');
      expect(release, isNotNull);
      expect(release!.version, '1.5.0');
      expect(release.apkUrl, 'https://x/app.apk');
      expect(release.apkSize, 4200);
    });

    test('ignores a release with no APK', () {
      expect(parseRelease('{"tag_name": "v1.5.0", "assets": []}'), isNull);
    });
  });

  group('device clock check', () {
    test('a cached reply counts its time in the cache (Date + Age)', () {
      // Real reply from captive.apple.com: cached for ~67 hours.
      final time = serverTimeFromHeaders({'date': 'Wed, 16 Dec 2026 10:49:49 GMT', 'age': '243437'});
      expect(time, DateTime.utc(2026, 12, 19, 6, 27, 6));
    });

    test('a fresh reply is just its Date', () {
      expect(serverTimeFromHeaders({'date': 'Sat, 19 Dec 2026 06:26:58 GMT'}), DateTime.utc(2026, 12, 19, 6, 26, 58));
      expect(serverTimeFromHeaders({}), isNull);
      expect(serverTimeFromHeaders({'date': 'not a date'}), isNull);
    });

    test('one wrong server cannot make a correct clock look wrong', () {
      const right = Duration(seconds: 3), stale = Duration(hours: 67);
      expect(consensusOffset([stale, right, right]), right);
      expect(consensusOffset([right, stale]), right);
      expect(consensusOffset([-stale, right]), right);
      expect(consensusOffset([right]), right);
      expect(consensusOffset([]), isNull);
    });

    test('a clock that really is wrong is still caught', () {
      const off = Duration(days: 400);
      expect(consensusOffset([off, off, off + const Duration(seconds: 2)]), off);
    });
  });

  group('sleep timer', () {
    test('steps Off → 30 → 60 → 90 → 120 → Off', () {
      final timer = SleepTimer(onExpire: () {});
      final seen = <int>[];
      for (var i = 0; i < 5; i++) {
        timer.cycle();
        seen.add(timer.minutes);
      }
      expect(seen, [30, 60, 90, 120, 0]);
      expect(timer.active, isFalse);
      timer.dispose();
    });

    test('counts down, warns in the last minute, then expires', () {
      fakeAsync((async) {
        final start = DateTime(2026, 12, 19, 22);
        var expired = 0;
        final timer = SleepTimer(onExpire: () => expired++, now: () => start.add(async.elapsed))..set(30);

        expect(timer.minutesLeft, 30);
        expect(timer.warning, isFalse);

        async.elapse(const Duration(minutes: 28, seconds: 59));
        expect(timer.minutesLeft, 2);
        expect(timer.warning, isFalse);

        async.elapse(const Duration(seconds: 2)); // 59 s left
        expect(timer.warning, isTrue);
        expect(expired, 0);

        async.elapse(const Duration(seconds: 60));
        expect(expired, 1);
        expect(timer.active, isFalse);
        timer.dispose();
      });
    });

    test('cancel stops it before it expires', () {
      fakeAsync((async) {
        final start = DateTime(2026, 12, 19, 22);
        var expired = false;
        final timer = SleepTimer(onExpire: () => expired = true, now: () => start.add(async.elapsed))..set(30);
        async.elapse(const Duration(minutes: 29, seconds: 30));
        expect(timer.warning, isTrue);
        timer.cancel();
        async.elapse(const Duration(minutes: 5));
        expect(expired, isFalse);
        timer.dispose();
      });
    });
  });
}
