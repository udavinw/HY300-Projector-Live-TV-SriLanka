import 'package:flutter/material.dart';

import '../app/theme.dart';

/// Small "LIVE" tag with a dot that pulses slowly.
class LiveBadge extends StatefulWidget {
  const LiveBadge({super.key});

  @override
  State<LiveBadge> createState() => _LiveBadgeState();
}

class _LiveBadgeState extends State<LiveBadge> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(
        color: AppColors.live.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FadeTransition(
            opacity: Tween(begin: 0.35, end: 1.0).animate(
              CurvedAnimation(parent: _pulse, curve: Curves.easeInOut),
            ),
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(color: AppColors.live, shape: BoxShape.circle),
            ),
          ),
          const SizedBox(width: 7),
          const Text(
            'LIVE',
            style: TextStyle(
              fontFamily: AppFonts.display,
              fontWeight: FontWeight.w700,
              fontSize: 13,
              letterSpacing: 1.6,
              height: 1.1,
              color: AppColors.live,
            ),
          ),
        ],
      ),
    );
  }
}

/// Outlined tag for quality labels such as HD / FHD.
class OutlineTag extends StatelessWidget {
  const OutlineTag(this.label, {super.key, this.color = AppColors.muted});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: color.withValues(alpha: 0.6), width: 1),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: AppFonts.display,
          fontWeight: FontWeight.w600,
          fontSize: 11,
          letterSpacing: 1,
          height: 1.1,
          color: color,
        ),
      ),
    );
  }
}

/// A remote-control key cap followed by what it does, e.g. [OK] Watch now.
class KeyHint extends StatelessWidget {
  const KeyHint({super.key, required String this.keyLabel, required this.action}) : icons = const [];

  /// Key cap showing the up and down arrows.
  const KeyHint.upDown({super.key, required this.action})
      : keyLabel = null,
        icons = const [Icons.keyboard_arrow_up_rounded, Icons.keyboard_arrow_down_rounded];

  /// Key cap showing the left and right arrows.
  const KeyHint.leftRight({super.key, required this.action})
      : keyLabel = null,
        icons = const [Icons.keyboard_arrow_left_rounded, Icons.keyboard_arrow_right_rounded];

  /// Key cap for the ≡ Menu button.
  const KeyHint.menu({super.key, required this.action})
      : keyLabel = null,
        icons = const [Icons.menu_rounded];

  final String? keyLabel;
  final List<IconData> icons;
  final String action;

  bool get upDown => icons.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 22,
          constraints: const BoxConstraints(minWidth: 28),
          padding: EdgeInsets.symmetric(horizontal: upDown ? 3 : 7),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.surfaceRaised,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: AppColors.hairline),
          ),
          child: upDown
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final icon in icons)
                      Icon(icon, size: icons.length == 1 ? 14 : 16, color: AppColors.ivory),
                  ],
                )
              : Text(
                  keyLabel!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    height: 1,
                    letterSpacing: 0.8,
                    color: AppColors.ivory,
                  ),
                ),
        ),
        const SizedBox(width: 8),
        Text(action, style: AppText.caption.copyWith(fontSize: 13)),
      ],
    );
  }
}
