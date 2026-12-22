import 'package:flutter/material.dart';
import 'package:oruma_app/core/theme/app_motion.dart';

/// Reveal the live field at full layout width, keeping autofocus and input
/// independent of the animation. Closing disposes the field immediately.
class SearchReveal extends StatelessWidget {
  const SearchReveal({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.normal,
      curve: AppMotion.easeOutCubic,
      child: child,
      builder: (context, value, child) => Align(
        alignment: AlignmentDirectional.centerEnd,
        child: ClipRect(
          child: Align(
            alignment: AlignmentDirectional.centerEnd,
            widthFactor: value,
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Only for non-interactive content. Keep controls and callbacks outside.
class FeedbackSwap extends StatelessWidget {
  const FeedbackSwap({super.key, required this.child, this.roll = false});
  final Widget child;
  final bool roll;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return AnimatedSwitcher(
      duration: AppMotion.fast,
      switchInCurve: AppMotion.easeOutCubic,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.center,
        children: [
          for (final old in previous) ExcludeSemantics(child: old),
          if (current != null) current,
        ],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: roll
            ? SlideTransition(
                position: Tween(
                  begin: const Offset(0, .32),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              )
            : ScaleTransition(
                scale: animation.drive(Tween(begin: .82, end: 1.0)),
                child: child,
              ),
      ),
      child: child,
    );
  }
}

AnimationStyle menuMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(curve: Curves.easeOutQuad);

AnimationStyle pickerMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(duration: AppMotion.normal);

/// Scale the visual only. The original gesture target remains full size.
class ToggleFeedback extends StatelessWidget {
  const ToggleFeedback({super.key, required this.value, required this.child});
  final bool value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final target = value ? 1.0 : 0.0;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: target, end: target),
      curve: Curves.easeInOut,
      duration: AppMotion.normal,
      child: child,
      builder: (_, t, child) => Transform.scale(
        scaleY: 1 - .32 * t * (1 - t),
        transformHitTests: false,
        child: child,
      ),
    );
  }
}

/// Resize around the current content without keeping removed actions alive.
class SelectionSize extends StatelessWidget {
  const SelectionSize({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedSize(
    alignment: AlignmentDirectional.topStart,
    duration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.normal,
    curve: AppMotion.easeOutCubic,
    child: child,
  );
}

class SuccessCheck extends StatelessWidget {
  const SuccessCheck({super.key, required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(
      begin: MediaQuery.disableAnimationsOf(context) ? 1.0 : 0.0,
      end: 1,
    ),
    duration: AppMotion.slow,
    curve: AppMotion.easeOut,
    builder: (_, progress, _) => Center(
      widthFactor: 1,
      heightFactor: 1,
      child: CustomPaint(
        size: Size.square(size),
        painter: _CheckPainter(color, progress),
      ),
    ),
  );
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.color, this.progress);
  final Color color;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..color = color
      ..strokeWidth = side * .085
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(size.center(Offset.zero), side * .42, paint);
    final path = Path()
      ..moveTo(.28 * side, .51 * side)
      ..lineTo(.44 * side, .66 * side)
      ..lineTo(.73 * side, .35 * side);
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.progress != progress || old.color != color;
}

/// Use inside the existing SnackBar so queueing and dismissal stay native.
class SuccessNotice extends StatelessWidget {
  const SuccessNotice(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const SuccessCheck(color: Colors.white, size: 22),
      const SizedBox(width: 8),
      Expanded(
        child: TweenAnimationBuilder<double>(
          duration: AppMotion.normal,
          curve: AppMotion.easeOutCubic,
          tween: Tween(
            begin: MediaQuery.disableAnimationsOf(context) ? 0.0 : 4.0,
            end: 0,
          ),
          builder: (_, offset, child) =>
              Transform.translate(offset: Offset(0, offset), child: child),
          child: Text(message),
        ),
      ),
    ],
  );
}
