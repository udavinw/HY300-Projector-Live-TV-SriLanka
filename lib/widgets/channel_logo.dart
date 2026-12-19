import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../models/channel.dart';

/// Logos bundled in assets/logos/, keyed by the tvg-id before the first ".".
/// Bundled copies show instantly and work offline.
const _bundledLogos = {
  // Sri Lanka
  'HiruTV', 'ITN', 'ImaiTV', 'JayaTV', 'MonaraTV', 'NDTVLANKA',
  'Rupavahini', 'ShakthiTV', 'ShraddhaTV', 'SirasaTV', 'SiyathaTV',
  'StarTamilTelevision', 'Swarnavahini', 'TNLTV', 'TVDerana', 'TalentTV',
  'TheBuddhist', 'VerbumTV',
  // International
  'AlJazeera', 'DW', 'France24', 'CNA', 'NHKWorldJapan', 'EuronewsEnglish',
  'TRTWorld', 'CGTN', 'WION', 'DDIndia', 'BloombergTV',
  // Sports
  'CricketGold', 'RedBullTV', 'FIFAPlus', 'beINSPORTSXTRA', 'TennisChannel',
  'FuboSportsNetwork', 'TraceSportStars', 'FightNetwork', 'Unbeaten', 'SportsGrid',
  'PGATour', 'Stadium',
  // Movies
  'MovieSphere', 'MovieSphereGold', 'HallmarkMoviesMore', 'ScaresbyShudder',
  'MyTimeMovieNetwork', 'MyTimeMovieNetworkEast', 'OuterSphere', 'ARTFLIXMovieClassics',
  '24HourFreeMovies', 'GravitasMovies', 'FilmRiseWestern', 'Cinevault80s', 'DUST',
  'MaverickBlackCinema',
};

/// Logos drawn in white for dark backgrounds; these get a dark plate.
const _lightOnDarkLogos = {
  'EuronewsEnglish', 'BloombergTV', 'SportsGrid', 'MovieSphere', 'OuterSphere',
  'MyTimeMovieNetwork', 'MyTimeMovieNetworkEast', 'ARTFLIXMovieClassics', '24HourFreeMovies',
  'GravitasMovies', 'FilmRiseWestern',
};

bool _needsDarkPlate(Channel c) => _lightOnDarkLogos.contains(c.key);

/// A channel's logo, sized to fit its box: the bundled copy first, then the
/// playlist's online logo (for channels added later), then the channel's
/// initials. Meant to sit on a light plate.
class ChannelLogo extends StatelessWidget {
  const ChannelLogo({super.key, required this.channel, this.monogramSize = 34});

  final Channel channel;
  final double monogramSize;

  @override
  Widget build(BuildContext context) {
    final key = channel.key;
    if (_bundledLogos.contains(key)) {
      return Image.asset(
        'assets/logos/$key.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        errorBuilder: (_, _, _) => _network(),
      );
    }
    return _network();
  }

  Widget _network() {
    final fallback = _Monogram(text: channel.initials, size: monogramSize, dark: _needsDarkPlate(channel));
    if (channel.logoUrl.isEmpty) return fallback;
    return CachedNetworkImage(
      imageUrl: channel.logoUrl,
      fit: BoxFit.contain,
      fadeInDuration: const Duration(milliseconds: 250),
      placeholder: (_, _) => const SizedBox.shrink(),
      errorWidget: (_, _, _) => fallback,
    );
  }
}

class _Monogram extends StatelessWidget {
  const _Monogram({required this.text, required this.size, this.dark = false});

  final String text;
  final bool dark;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        style: TextStyle(
          fontFamily: AppFonts.display,
          fontWeight: FontWeight.w700,
          fontSize: size,
          letterSpacing: 1,
          color: dark ? Colors.white.withValues(alpha: 0.8) : AppColors.background.withValues(alpha: 0.75),
        ),
      ),
    );
  }
}

/// The plate logos sit on: white, or dark for logos drawn in white.
class LogoPlate extends StatelessWidget {
  const LogoPlate({
    super.key,
    required this.channel,
    this.focused = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
    this.radius = 0,
    this.monogramSize = 34,
  });

  final Channel channel;
  final bool focused;
  final EdgeInsets padding;
  final double radius;
  final double monogramSize;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: padding,
      // Pure white so logos that ship on a white background blend in;
      // unfocused plates are dimmed by a shade over plate and logo alike.
      decoration: BoxDecoration(
        color: _needsDarkPlate(channel) ? const Color(0xFF16161A) : Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
      foregroundDecoration: BoxDecoration(
        color: Colors.black.withValues(alpha: focused ? 0 : 0.2),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: ChannelLogo(channel: channel, monogramSize: monogramSize),
    );
  }
}
