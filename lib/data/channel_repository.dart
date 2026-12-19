import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

import '../models/channel.dart';

class ChannelLoadResult {
  const ChannelLoadResult(this.channels, {required this.updatedOnline});

  final List<Channel> channels;

  /// True when the live source lists were reached and merged in.
  final bool updatedOnline;
}

/// Channels come from a catalogue bundled with the app (every Sri Lankan
/// stream iptv-org lists, plus official international news streams). At start
/// the live iptv-org lists are fetched as well, so streams added or moved
/// since this build become extra sources without an app update.
class ChannelRepository {
  static const _catalogAsset = 'assets/data/catalog.json';

  /// Live lists of Sri Lankan streams. The raw repository file carries every
  /// stream; the published playlist adds group titles and logos.
  static const liveLists = [
    'https://raw.githubusercontent.com/iptv-org/iptv/master/streams/lk.m3u',
    'https://iptv-org.github.io/iptv/countries/lk.m3u',
  ];

  Future<ChannelLoadResult> load() async {
    final catalog = parseCatalog(await rootBundle.loadString(_catalogAsset));

    final live = await Future.wait(liveLists.map(_fetch));
    final entries = [for (final text in live) if (text != null) ...parsePlaylist(text)];

    return ChannelLoadResult(
      arrangeChannels(mergeLiveEntries(catalog, entries)),
      updatedOnline: entries.isNotEmpty,
    );
  }

  Future<String?> _fetch(String url) async {
    try {
      final response = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
      if (response.statusCode == 200) return utf8.decode(response.bodyBytes);
    } catch (_) {
      // Offline or blocked: the bundled catalogue still works.
    }
    return null;
  }
}

/// Details the source lists don't carry reliably, keyed by [Channel.key].
/// Language is only set where it is certain.
const _metadata = <String, ({String? category, String? language})>{
  'Rupavahini': (category: 'National', language: 'Sinhala'),
  'ITN': (category: 'National', language: 'Sinhala'),
  'TVDerana': (category: 'Entertainment', language: 'Sinhala'),
  'SirasaTV': (category: 'Entertainment', language: 'Sinhala'),
  'HiruTV': (category: 'Entertainment', language: 'Sinhala'),
  'Swarnavahini': (category: 'Entertainment', language: 'Sinhala'),
  'SiyathaTV': (category: 'Entertainment', language: 'Sinhala'),
  'MonaraTV': (category: 'Entertainment', language: 'Sinhala'),
  'TNLTV': (category: 'General', language: null),
  'AsiaTV': (category: 'Entertainment', language: null),
  'NDTVLANKA': (category: 'Entertainment', language: null),
  'ShakthiTV': (category: 'Entertainment', language: 'Tamil'),
  'StarTamilTelevision': (category: 'Entertainment', language: 'Tamil'),
  'ImaiTV': (category: 'Culture', language: 'Tamil'),
  'ShraddhaTV': (category: 'Religious', language: 'Sinhala'),
  'TheBuddhist': (category: 'Religious', language: 'Sinhala'),
  'AhasaTV': (category: 'Religious', language: 'Sinhala'),
  'JayaTV': (category: 'Religious', language: null),
  'VerbumTV': (category: 'Religious', language: null),
  'CharanaTV': (category: 'Education', language: 'Sinhala'),
  'TalentTV': (category: 'Sports', language: null),
};

/// Channel-guide order for local channels: national broadcasters and the
/// big networks first, the rest alphabetically after them.
const _guideOrder = [
  'Rupavahini', 'ITN', 'TVDerana', 'SirasaTV', 'HiruTV', 'Swarnavahini',
  'SiyathaTV', 'TNLTV', 'ShakthiTV', 'NDTVLANKA', 'MonaraTV', 'AsiaTV', 'TalentTV',
];

/// International channels are numbered from here, like an operator's guide.
const internationalFirstNumber = 101;

/// International channels are numbered in blocks, like a cable guide.
const sportsFirstNumber = 201;
const moviesFirstNumber = 301;

List<Channel> parseCatalog(String json) {
  final data = jsonDecode(json) as Map<String, dynamic>;
  return [
    for (final raw in (data['channels'] as List).cast<Map<String, dynamic>>())
      Channel(
        id: raw['id'] as String,
        number: 0,
        name: raw['name'] as String,
        category: raw['category'] as String? ?? 'General',
        region: raw['region'] == 'intl' ? ChannelRegion.international : ChannelRegion.local,
        logoUrl: raw['logo'] as String? ?? '',
        language: raw['region'] == 'intl' ? 'English' : null,
        sources: [
          for (final s in (raw['sources'] as List).cast<Map<String, dynamic>>()) StreamSource.fromJson(s),
        ],
      ),
  ];
}

/// One stream entry from an M3U playlist.
class PlaylistEntry {
  const PlaylistEntry({
    required this.tvgId,
    required this.name,
    required this.source,
    this.logo = '',
    this.group = '',
  });

  final String tvgId;
  final String name;
  final StreamSource source;
  final String logo;
  final String group;

  /// "HiruTV.lk@SD" -> "HiruTV.lk"
  String get channelId => tvgId.split('@').first;
}

final _attributePattern = RegExp(r'([\w-]+)="([^"]*)"');
final _resolutionPattern = RegExp(r'\((\d{3,4}[pi])\)');
final _bracketPattern = RegExp(r'\s*(\([^)]*\)|\[[^\]]*\])');

/// Parses an M3U playlist. Keeps every stream, including several for the
/// same channel: those become fallback sources.
List<PlaylistEntry> parsePlaylist(String text) {
  final entries = <PlaylistEntry>[];
  Map<String, String>? attributes;
  String? title;
  var headers = <String, String>{};

  for (final raw in const LineSplitter().convert(text)) {
    final line = raw.trim();
    if (line.isEmpty) continue;

    if (line.startsWith('#EXTINF')) {
      attributes = {for (final m in _attributePattern.allMatches(line)) m.group(1)!: m.group(2)!};
      final comma = line.lastIndexOf(',');
      title = comma >= 0 ? line.substring(comma + 1).trim() : '';
      headers = {};
    } else if (line.startsWith('#EXTVLCOPT:')) {
      final option = line.substring('#EXTVLCOPT:'.length);
      if (option.startsWith('http-user-agent=')) {
        headers['User-Agent'] = option.substring('http-user-agent='.length);
      } else if (option.startsWith('http-referrer=')) {
        headers['Referer'] = option.substring('http-referrer='.length);
      }
    } else if (!line.startsWith('#') && attributes != null && title != null) {
      final tvgId = attributes['tvg-id'] ?? '';
      if (tvgId.isNotEmpty) {
        entries.add(PlaylistEntry(
          tvgId: tvgId,
          name: title.replaceAll(_bracketPattern, '').trim(),
          logo: attributes['tvg-logo'] ?? '',
          group: (attributes['group-title'] ?? '').split(';').first.trim(),
          source: StreamSource(
            url: line,
            quality: _resolutionPattern.firstMatch(title)?.group(1),
            partTime: title.contains('Not 24/7'),
            headers: Map.unmodifiable(headers),
          ),
        ));
      }
      attributes = null;
      title = null;
    }
  }
  return entries;
}

/// Adds live playlist streams to the catalogue: unknown URLs become extra
/// sources of known channels, and new Sri Lankan channels are added.
List<Channel> mergeLiveEntries(List<Channel> catalog, List<PlaylistEntry> entries) {
  final byId = {for (final c in catalog) c.id: c};
  final order = [for (final c in catalog) c.id];

  for (final e in entries) {
    if (!e.channelId.endsWith('.lk')) continue; // only Sri Lankan broadcasters
    final existing = byId[e.channelId];
    if (existing == null) {
      byId[e.channelId] = Channel(
        id: e.channelId,
        number: 0,
        name: e.name,
        category: e.group.isEmpty || e.group == 'Undefined' ? 'General' : e.group,
        logoUrl: e.logo,
        sources: [e.source],
      );
      order.add(e.channelId);
    } else if (!existing.sources.any((s) => s.url == e.source.url)) {
      byId[e.channelId] = existing.copyWith(sources: [...existing.sources, e.source]);
    }
  }
  return [for (final id in order) byId[id]!];
}

/// Applies local metadata, guide order and channel numbers.
List<Channel> arrangeChannels(List<Channel> channels) {
  final local = <Channel>[];
  final international = <Channel>[];

  for (final c in channels) {
    if (c.region == ChannelRegion.international) {
      international.add(c);
      continue;
    }
    final meta = _metadata[c.key];
    local.add(Channel(
      id: c.id,
      number: 0,
      name: c.name,
      sources: c.sources,
      category: meta?.category ?? c.category,
      language: meta?.language ?? c.language,
      logoUrl: c.logoUrl,
    ));
  }

  int rank(Channel c) {
    final i = _guideOrder.indexOf(c.key);
    return i < 0 ? _guideOrder.length : i;
  }

  local.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });

  return [
    for (var i = 0; i < local.length; i++) local[i].copyWith(number: i + 1),
    ..._numberBlock(international.where((c) => c.category != 'Sports' && c.category != 'Movies'),
        internationalFirstNumber),
    ..._numberBlock(international.where((c) => c.category == 'Sports'), sportsFirstNumber),
    ..._numberBlock(international.where((c) => c.category == 'Movies'), moviesFirstNumber),
  ];
}

Iterable<Channel> _numberBlock(Iterable<Channel> channels, int first) sync* {
  var n = first;
  for (final c in channels) {
    yield c.copyWith(number: n++);
  }
}
