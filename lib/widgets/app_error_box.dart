import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

// shown in place of a part of a screen that broke because of a bug
// without this, a release build shows a plain grey box and nobody knows what happened
// it only replaces the broken part, the rest of the screen still works
// saved data is safe: every change is already in the db the moment it is made
const String appErrorText =
    'Something went wrong on this screen. Close the app and open it again. '
    'Your saved counts are safe.';

class AppErrorBox extends StatelessWidget {
  const AppErrorBox({super.key});

  @override
  Widget build(BuildContext context) {
    // the broken part can be anything, even a tiny cell, so this needs no theme or material around it
    // and FittedBox scaleDown shrinks the text so it never overflows a small space
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: AppColors.errorBg,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                // keeps the text in a readable width when there is room, it wraps inside this
                constraints: const BoxConstraints(maxWidth: 360),
                child: const Text(
                  appErrorText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.errorText,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
