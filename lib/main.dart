import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app/theme.dart';
import 'data/sleep_timer.dart';
import 'screens/splash_screen.dart';
import 'widgets/sleep_warning.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(LankaLiveApp(sleepTimer: SleepTimer()));
}

class LankaLiveApp extends StatelessWidget {
  const LankaLiveApp({super.key, required this.sleepTimer});

  final SleepTimer sleepTimer;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Lanka Live',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      // Remote-control OK / centre buttons activate the focused item.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.enter): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.numpadEnter): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA): const ActivateIntent(),
      },
      builder: (context, child) => _DesignCanvas(
        child: SleepWarning(timer: sleepTimer, child: child!),
      ),
      home: SplashScreen(sleepTimer: sleepTimer),
    );
  }
}

/// Lays the app out on a fixed-width canvas and scales it to the screen,
/// so text and spacing look the same on any projector resolution.
class _DesignCanvas extends StatelessWidget {
  const _DesignCanvas({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <= 0 || constraints.maxHeight <= 0) {
          return const ColoredBox(color: AppColors.background);
        }
        final height = kDesignWidth * constraints.maxHeight / constraints.maxWidth;
        final media = MediaQuery.of(context);
        return ColoredBox(
          color: AppColors.background,
          child: FittedBox(
            fit: BoxFit.fill,
            child: SizedBox(
              width: kDesignWidth,
              height: height,
              child: MediaQuery(
                data: media.copyWith(
                  size: Size(kDesignWidth, height),
                  padding: EdgeInsets.zero,
                  viewPadding: EdgeInsets.zero,
                  viewInsets: EdgeInsets.zero,
                  textScaler: TextScaler.noScaling,
                ),
                child: child,
              ),
            ),
          ),
        );
      },
    );
  }
}
