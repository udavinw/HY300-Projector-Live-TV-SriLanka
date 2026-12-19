/// One way to receive a channel. A channel can have several; the player
/// tries them in order and moves on when one fails.
class StreamSource {
  const StreamSource({
    required this.url,
    this.quality,
    this.headers = const {},
    this.partTime = false,
  });

  final String url;

  /// e.g. "720p", as published by the source list.
  final String? quality;
  final Map<String, String> headers;

  /// This stream doesn't run around the clock.
  final bool partTime;

  factory StreamSource.fromJson(Map<String, dynamic> json) => StreamSource(
        url: json['url'] as String,
        quality: json['quality'] as String?,
        partTime: json['partTime'] == true,
        headers: {
          if (json['userAgent'] != null) 'User-Agent': json['userAgent'] as String,
          if (json['referrer'] != null) 'Referer': json['referrer'] as String,
        },
      );
}

enum ChannelRegion { local, international }

class Channel {
  const Channel({
    required this.id,
    required this.number,
    required this.name,
    required this.sources,
    required this.category,
    this.region = ChannelRegion.local,
    this.logoUrl = '',
    this.language,
  });

  final String id;
  final int number;
  final String name;
  final List<StreamSource> sources;
  final String category;
  final ChannelRegion region;
  final String logoUrl;
  final String? language;

  /// tvg-id before the first "." — also the bundled logo's file name.
  String get key => id.split('.').first;

  String get numberLabel => number.toString().padLeft(2, '0');

  bool get partTime => sources.isNotEmpty && sources.every((s) => s.partTime);

  String? get qualityLabel {
    int? best;
    for (final s in sources) {
      final lines = int.tryParse(s.quality?.replaceAll(RegExp(r'[^0-9]'), '') ?? '');
      if (lines != null && (best == null || lines > best)) best = lines;
    }
    if (best == null) return null;
    if (best >= 1080) return 'FHD';
    if (best >= 720) return 'HD';
    return 'SD';
  }

  String get initials {
    final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) return '?';
    if (words.length == 1) return words.first.substring(0, words.first.length.clamp(0, 2)).toUpperCase();
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  Channel copyWith({int? number, List<StreamSource>? sources}) => Channel(
        id: id,
        number: number ?? this.number,
        name: name,
        sources: sources ?? this.sources,
        category: category,
        region: region,
        logoUrl: logoUrl,
        language: language,
      );
}
