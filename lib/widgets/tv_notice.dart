import 'package:flutter/material.dart';

import '../app/theme.dart';

/// A short message at the bottom of the screen that never takes focus, so
/// the remote keeps working while it shows.
void showTvNotice(BuildContext context, String message, {IconData icon = Icons.info_outline_rounded}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        width: 560,
        duration: const Duration(seconds: 3),
        backgroundColor: AppColors.surfaceRaised,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppColors.hairline),
        ),
        content: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.saffron),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(
                  fontFamily: AppFonts.body,
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppColors.ivory,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}
