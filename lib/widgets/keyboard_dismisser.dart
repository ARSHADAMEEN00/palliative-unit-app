import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:oruma_app/core/theme/app_colors.dart';

/// Gives every screen a way to close the on-screen keyboard.
///
/// iPhone number pads have no return key, so once one opens it can cover a
/// save button for good. This adds a "Done" bar above the iOS keyboard, and
/// closes the keyboard on any platform when an empty area is tapped.
///
/// Install once, in `MaterialApp.builder`, so dialogs and sheets get it too.
class KeyboardDismisser extends StatelessWidget {
  const KeyboardDismisser({super.key, required this.child});

  static const double barHeight = 44;

  final Widget child;

  static void _closeKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final keyboardHeight = mediaQuery.viewInsets.bottom;
    final keyboardOpen = keyboardHeight > 0;
    final showBar =
        keyboardOpen && !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

    // Grow with the keyboard so the bar rises with it instead of popping in.
    final visibleBarHeight = showBar
        ? math.min(keyboardHeight, barHeight)
        : 0.0;
    final coveredHeight = keyboardHeight + visibleBarHeight;

    return Stack(
      fit: StackFit.expand,
      children: [
        // Screens lay out above the bar as if it were part of the keyboard.
        MediaQuery(
          data: mediaQuery.copyWith(
            viewInsets: mediaQuery.viewInsets.copyWith(bottom: coveredHeight),
          ),
          // With no callback the detector stays out of gesture handling, so
          // taps and drags are untouched while the keyboard is closed. Buttons
          // and fields win over it while the keyboard is open.
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            excludeFromSemantics: true,
            onTap: keyboardOpen ? _closeKeyboard : null,
            child: child,
          ),
        ),
        if (showBar)
          Positioned(
            left: 0,
            right: 0,
            bottom: coveredHeight - barHeight,
            height: barHeight,
            child: const _DoneBar(onDone: _closeKeyboard),
          ),
      ],
    );
  }
}

class _DoneBar extends StatelessWidget {
  const _DoneBar({required this.onDone});

  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface2,
      shape: const Border(top: BorderSide(color: AppColors.borderStrong)),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: onDone,
            style: TextButton.styleFrom(
              minimumSize: const Size(72, KeyboardDismisser.barHeight),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: AppColors.primary,
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            child: const Text('Done'),
          ),
        ),
      ),
    );
  }
}
