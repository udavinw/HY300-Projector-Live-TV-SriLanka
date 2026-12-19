import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lanka_tv/data/channel_repository.dart';
import 'package:lanka_tv/models/channel.dart';

const _playlist = '''
#EXTM3U
#EXTINF:-1 tvg-id="HiruTV.lk@SD" tvg-logo="" group-title="Entertainment",Hiru TV (360p) [Not 24/7]
#EXTVLCOPT:http-user-agent=TestAgent
https://example.com/hiru/a.m3u8
#EXTINF:-1 tvg-id="HiruTV.lk@SD",Hiru TV (576p) [Geo-blocked]
https://example.com/hiru/b.m3u8
#EXTINF:-1 tvg-id="BTLTV.nl@SD" group-title="Religious",BTL TV (Netherlands) (1080p)
https://example.com/btl.m3u8
#EXTINF:-1 tvg-id="NewChannel.lk@SD" group-title="Kids",New Channel (720p)
https://example.com/new.m3u8
''';

void main() {
  test('playlist keeps every stream of a channel as separate entries', () {
    final entries = parsePlaylist(_playlist);
    final hiru = entries.where((e) => e.channelId == 'HiruTV.lk').toList();

    expect(hiru, hasLength(2));
    expect(hiru[0].name, 'Hiru TV');
    expect(hiru[0].source.quality, '360p');
    expect(hiru[0].source.partTime, isTrue);
    expect(hiru[0].source.headers['User-Agent'], 'TestAgent');
    expect(hiru[1].source.url, 'https://example.com/hiru/b.m3u8');
  });

  test('live entries add new sources and new Sri Lankan channels only', () {
    final catalog = [
      const Channel(
        id: 'HiruTV.lk',
        number: 0,
        name: 'Hiru TV',
        category: 'General',
        sources: [StreamSource(url: 'https://example.com/hiru/a.m3u8')],
      ),
    ];
    final merged = mergeLiveEntries(catalog, parsePlaylist(_playlist));

    expect(merged.map((c) => c.id), ['HiruTV.lk', 'NewChannel.lk']);
    expect(merged[0].sources.map((s) => s.url),
        ['https://example.com/hiru/a.m3u8', 'https://example.com/hiru/b.m3u8']);
    expect(merged[1].category, 'Kids');
  });

  test('bundled catalogue loads with local and international numbering', () {
    final channels = arrangeChannels(parseCatalog(File('assets/data/catalog.json').readAsStringSync()));
    final local = channels.where((c) => c.region == ChannelRegion.local).toList();
    final world = channels.where((c) => c.region == ChannelRegion.international).toList();

    expect(local.first.name, 'Rupavahini');
    expect(local.first.number, 1);
    expect(local.first.category, 'National');
    expect(world.first.number, internationalFirstNumber);
    expect(channels.every((c) => c.sources.isNotEmpty), isTrue);
    expect(channels.firstWhere((c) => c.key == 'HiruTV').sources.length, greaterThan(1));

    // Sports and movies get their own number blocks.
    final sports = world.where((c) => c.category == 'Sports').toList();
    final movies = world.where((c) => c.category == 'Movies').toList();
    expect(sports.first.number, sportsFirstNumber);
    expect(movies.first.number, moviesFirstNumber);
    expect(movies.length, greaterThanOrEqualTo(10));
    expect(channels.map((c) => c.number).toSet().length, channels.length);
  });
}
