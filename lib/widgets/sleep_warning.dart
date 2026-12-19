import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../data/sleep_timer.dart';

/// Drawn over every screen: in the sleep timer's last minute, a countdown
/// card. Any key (or a tap) keeps watching.
class SleepWarning extends StatelessWidget {
  const SleepWarning({super.key, required this.timer, required this.child});

  final SleepTimer timer;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        ListenableBuilder(
          listenable: timer,
          builder: (context, _) {
            if (!timer.warning) return const SizedBox.shrink();
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: timer.cancel,
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.55),
                child: Center(child: _Card(seconds: timer.remaining.inSeconds)),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: 520,
        padding: const EdgeInsets.fromLTRB(36, 30, 36, 30),
        decoration: BoxDecoration(
          color: AppColors.surfaceRaised,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.hairline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.bedtime_rounded, size: 36, color: AppColors.saffron),
            const SizedBox(height: 14),
            const Text('SLEEP TIMER', style: AppText.eyebrow),
            const SizedBox(height: 10),
            Text(
              'Closing in $seconds s',
              style: const TextStyle(
                fontFamily: AppFonts.display,
                fontWeight: FontWeight.w700,
                fontSize: 40,
                height: 1.1,
                color: AppColors.ivory,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Press any button to keep watching.',
              style: AppText.caption.copyWith(fontSize: 17),
            ),
          ],
        ),
      ),
    );
  }
}
