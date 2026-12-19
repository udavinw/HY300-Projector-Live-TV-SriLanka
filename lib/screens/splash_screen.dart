import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../data/channel_repository.dart';
import '../data/channel_store.dart';
import '../data/sleep_timer.dart';
import '../widgets/brand_mark.dart';
import 'dashboard_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.sleepTimer});

  final SleepTimer sleepTimer;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  Animation<double> _phase(double begin, double end, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _intro, curve: Interval(begin, end, curve: curve));

  late final _dot = _phase(0.0, 0.28, Curves.easeOutBack);
  late final _inner = _phase(0.18, 0.5);
  late final _outer = _phase(0.34, 0.68);
  late final _word = _phase(0.5, 0.92);
  late final _footer = _phase(0.7, 1.0);

  @override
  void initState() {
    super.initState();
    _intro.forward();
    _boot();
  }

  Future<void> _boot() async {
    // The channel list loads while the intro plays; the splash stays up
    // long enough for the mark to finish, and no longer than the load needs.
    final results = await Future.wait([
      ChannelRepository().load(),
      Future<void>.delayed(const Duration(milliseconds: 2600)),
    ]);
    if (!mounted) return;
    final result = results.first as ChannelLoadResult;
    final store = ChannelStore(
      channels: result.channels,
      updatedOnline: result.updatedOnline,
      sleepTimer: widget.sleepTimer,
    );
    await store.loadPreferences();
    // Health checks run in the background while the guide is on screen.
    store.health.startAutoCheck();
    store.updater.check(); // in the background; the guide says if one is found
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 700),
        pageBuilder: (_, _, _) => DashboardScreen(store: store, resumeLastChannel: true),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            radius: 0.9,
            colors: [Color(0xFF1A1714), AppColors.background],
          ),
        ),
        child: AnimatedBuilder(
          animation: _intro,
          builder: (context, _) {
            return Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandMark(
                        size: 96,
                        dot: _dot.value,
                        innerArc: _inner.value,
                        outerArc: _outer.value,
                      ),
                      const SizedBox(height: 30),
                      Opacity(
                        opacity: _word.value,
                        child: Transform.translate(
                          offset: Offset(0, 12 * (1 - _word.value)),
                          child: Wordmark(
                            fontSize: 44,
                            letterSpacing: 4 + 6 * (1 - _word.value),
                          ),
                        ),
                      ),
                      const SizedBox(height: 40),
                      Opacity(
                        opacity: _footer.value,
                        child: const SizedBox(
                          width: 150,
                          child: ClipRRect(
                            borderRadius: BorderRadius.all(Radius.circular(2)),
                            child: LinearProgressIndicator(minHeight: 2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 44,
                  child: Opacity(
                    opacity: _footer.value,
                    child: Text(
                      'SRI LANKAN TELEVISION  ·  LIVE',
                      textAlign: TextAlign.center,
                      style: AppText.eyebrow.copyWith(
                        color: AppColors.faint,
                        fontSize: 12,
                        letterSpacing: 3.2,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
