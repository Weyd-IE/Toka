import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/chore_task.dart';
import '../theme/toka_theme.dart';

/// Paints a ruled notebook paper canvas with light blue horizontal lines and a
/// soft red vertical margin line, matching `sketch.html`.
class SketchPaperBackground extends StatelessWidget {
  final Widget child;

  const SketchPaperBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _NotebookPaperPainter(),
        child: child,
      ),
    );
  }
}

class _NotebookPaperPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = TokaColors.paper;
    canvas.drawRect(Offset.zero & size, bgPaint);

    final linePaint = Paint()
      ..color = TokaColors.paperLines.withValues(alpha: 0.42)
      ..strokeWidth = 1.0;

    const lineSpacing = 28.0;
    for (double y = 28.0; y < size.height; y += lineSpacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }

    final marginPaint = Paint()
      ..color = TokaColors.paperMargin.withValues(alpha: 0.65)
      ..strokeWidth = 1.6;
    canvas.drawLine(
      const Offset(18, 0),
      Offset(18, size.height),
      marginPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Hand-drawn wavy horizontal divider matching `.section::after` / `.footer::before`
/// in `sketch.html`.
class SketchWavyDivider extends StatelessWidget {
  final Color color;
  final double strokeWidth;
  final double height;

  const SketchWavyDivider({
    super.key,
    this.color = TokaColors.paperLines,
    this.strokeWidth = 1.8,
    this.height = 6,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _WavyLinePainter(color: color, strokeWidth: strokeWidth),
      ),
    );
  }
}

class _WavyLinePainter extends CustomPainter {
  final Color color;
  final double strokeWidth;

  const _WavyLinePainter({required this.color, required this.strokeWidth});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path();
    final midY = size.height / 2;
    const waveLen = 32.0;
    path.moveTo(0, midY);
    for (double x = 0; x < size.width; x += waveLen) {
      final nextX = math.min(x + waveLen, size.width);
      final halfX = (x + nextX) / 2;
      path.quadraticBezierTo(
        x + (halfX - x) * 0.5,
        midY - 1.6,
        halfX,
        midY,
      );
      path.quadraticBezierTo(
        halfX + (nextX - halfX) * 0.5,
        midY + 1.6,
        nextX,
        midY,
      );
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _WavyLinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.strokeWidth != strokeWidth;
}

/// Hand-drawn star bullet matching `ul.doodle-list li::before` in `sketch.html`.
class SketchStarBullet extends StatelessWidget {
  final double size;

  const SketchStarBullet({super.key, this.size = 13});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _StarBulletPainter()),
    );
  }
}

class _StarBulletPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final outerR = size.width * 0.46;
    final innerR = size.width * 0.21;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outerR : innerR;
      final angle = -math.pi / 2 + (i * math.pi / 5);
      final x = cx + r * math.cos(angle);
      final y = cy + r * math.sin(angle);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = TokaColors.markerOrange
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = TokaColors.crayonOrange
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Sticky-note card matching `.card` in `sketch.html`:
/// warm pastel paper fill (`#FFF9C4`, `#FCE4EC`, `#E3F2FD`, `#E8F5E9`),
/// soft translucent offset shadow (`5px 5px 0 rgba(0,0,0,0.14)`), subtle
/// masking tape strip at top center, understated organic tilt, and NO harsh
/// brutalist black border.
class StickyNoteCard extends StatelessWidget {
  final Widget child;
  final Color color;
  final double rotationRadians;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final bool showTape;

  const StickyNoteCard({
    super.key,
    required this.child,
    this.color = TokaColors.stickyYellow,
    this.rotationRadians = 0.0,
    this.padding = const EdgeInsets.fromLTRB(16, 18, 16, 14),
    this.margin = const EdgeInsets.only(bottom: 14),
    this.showTape = true,
  });

  /// Deterministic sticky-note color from [TokaColors.stickyPalette] based on
  /// an integer seed (e.g. task ID hashCode) so each chore keeps a stable note.
  static Color colorForSeed(int seed) =>
      TokaColors.stickyPalette[seed.abs() % TokaColors.stickyPalette.length];

  /// Subtle natural tilt in radians (~ -0.8° to +0.8°).
  static double rotationForSeed(int seed) {
    const tilts = [-0.011, 0.010, -0.008, 0.006];
    return tilts[seed.abs() % tilts.length];
  }

  @override
  Widget build(BuildContext context) {
    final note = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(3),
          topRight: Radius.circular(5),
          bottomLeft: Radius.circular(6),
          bottomRight: Radius.circular(4),
        ),
        boxShadow: TokaColors.stickyShadow(),
      ),
      child: child,
    );

    final taped = showTape
        ? Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: note,
              ),
              Positioned(
                top: 0,
                child: Transform.rotate(
                  angle: -rotationRadians * 1.4,
                  child: Container(
                    width: 58,
                    height: 15,
                    decoration: BoxDecoration(
                      color: const Color(0x88C8C4BC),
                      borderRadius: BorderRadius.circular(1.5),
                    ),
                  ),
                ),
              ),
            ],
          )
        : note;

    return Padding(
      padding: margin,
      child: rotationRadians == 0
          ? taped
          : Transform.rotate(
              angle: rotationRadians,
              child: taped,
            ),
    );
  }
}

/// Renders text with an **independent** hand-drawn wavy strikethrough line
/// matching `.strikethrough` in `sketch.html`.
///
/// When [struck] is `true`:
/// - The text words have their saturation lowered (`inkDesaturated`) to signal
///   completion without making the whole card look disabled.
/// - The wavy strikethrough stroke (`crayonRed` by default) is painted on top
///   at full opacity and full saturation, independently of the text color, across
///   every wrapped line of text.
class SketchStrikethroughText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final bool struck;
  final Color desaturatedTextColor;
  final Color strikeColor;
  final double strikeWidth;
  final int? maxLines;
  final TextOverflow? overflow;

  const SketchStrikethroughText(
    this.text, {
    super.key,
    this.style,
    required this.struck,
    this.desaturatedTextColor = TokaColors.inkDesaturated,
    this.strikeColor = TokaColors.crayonRed,
    this.strikeWidth = 2.2,
    this.maxLines,
    this.overflow,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveBaseStyle =
        DefaultTextStyle.of(context).style.merge(style);

    if (!struck) {
      return Text(
        text,
        style: effectiveBaseStyle,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final desaturatedStyle = effectiveBaseStyle.copyWith(
      color: desaturatedTextColor,
      decoration: TextDecoration.none,
    );

    return CustomPaint(
      foregroundPainter: _WavyStrikePainter(
        text: text,
        style: desaturatedStyle,
        strikeColor: strikeColor,
        strikeWidth: strikeWidth,
        maxLines: maxLines,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      ),
      child: Text(
        text,
        style: desaturatedStyle,
        maxLines: maxLines,
        overflow: overflow,
      ),
    );
  }
}

class _WavyStrikePainter extends CustomPainter {
  final String text;
  final TextStyle style;
  final Color strikeColor;
  final double strikeWidth;
  final int? maxLines;
  final TextDirection textDirection;
  final TextScaler textScaler;

  const _WavyStrikePainter({
    required this.text,
    required this.style,
    required this.strikeColor,
    required this.strikeWidth,
    required this.maxLines,
    required this.textDirection,
    required this.textScaler,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: maxLines,
    )..layout(maxWidth: size.width);

    final metrics = painter.computeLineMetrics();
    final strokePaint = Paint()
      ..color = strikeColor
      ..strokeWidth = strikeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (final line in metrics) {
      final startX = math.max(0.0, line.left - 3);
      final endX = math.min(size.width, line.left + line.width + 3);
      final midY = line.baseline - (line.ascent * 0.34);

      final path = Path();
      // Subtle -1.5deg organic slant across the line, matching `.strikethrough::after`.
      final slope = -0.012;
      final totalW = (endX - startX).clamp(1.0, double.infinity);
      const step = 18.0;
      path.moveTo(startX, midY - totalW * 0.5 * slope);
      var waveSign = -1.0;
      for (double x = startX; x < endX; x += step) {
        final nextX = math.min(x + step, endX);
        final ctrlX = (x + nextX) / 2;
        final ctrlRel = ctrlX - (startX + totalW * 0.5);
        final nextRel = nextX - (startX + totalW * 0.5);
        path.quadraticBezierTo(
          ctrlX,
          midY + ctrlRel * slope + waveSign * 1.4,
          nextX,
          midY + nextRel * slope,
        );
        waveSign = -waveSign;
      }
      canvas.drawPath(path, strokePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _WavyStrikePainter oldDelegate) =>
      oldDelegate.text != text ||
      oldDelegate.style != style ||
      oldDelegate.strikeColor != strikeColor ||
      oldDelegate.strikeWidth != strikeWidth ||
      oldDelegate.maxLines != maxLines;
}

/// Framed notebook panel matching `.example-panel` in `sketch.html` — warm,
/// crisp, and lighter than brutalist boxes.
class SketchBox extends StatelessWidget {
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  final double shadowOffset;
  final bool showTape;

  const SketchBox({
    super.key,
    required this.child,
    this.color = TokaColors.cardSurface,
    this.padding = const EdgeInsets.all(16),
    this.shadowOffset = 3.0,
    this.showTape = false,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: TokaColors.sketchRadius,
        border: Border.all(
          color: TokaColors.ink.withValues(alpha: 0.55),
          width: 1.5,
        ),
        boxShadow: TokaColors.sketchShadow(offset: shadowOffset),
      ),
      child: child,
    );

    if (!showTape) return box;

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: box,
        ),
        Positioned(
          top: 0,
          child: Container(
            width: 54,
            height: 14,
            decoration: BoxDecoration(
              color: const Color(0x88C8C4BC),
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ),
      ],
    );
  }
}

/// Displays the Toka app logo without distorting its 1:1 proportions, framed
/// with a warm hand-sketched outline and soft shadow.
class TokaLogo extends StatelessWidget {
  final double size;
  final bool elevated;

  const TokaLogo({
    super.key,
    this.size = 44,
    this.elevated = true,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.24);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: radius,
        border: Border.all(
          color: TokaColors.ink.withValues(alpha: 0.65),
          width: size >= 56 ? 1.8 : 1.3,
        ),
        boxShadow: elevated
            ? TokaColors.stickyShadow(offset: size >= 56 ? 3.5 : 2)
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular((size * 0.24) - 1.2),
        child: Image.asset(
          'assets/icon/toka_icon.png',
          width: size,
          height: size,
          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => Container(
            width: size,
            height: size,
            color: TokaColors.tangerine,
            child: Icon(
              Icons.check_circle_outline_rounded,
              color: Colors.white,
              size: size * 0.6,
            ),
          ),
        ),
      ),
    );
  }
}

/// Sketch-styled section header matching `.section-title` + `.section-label`
/// in `sketch.html`: Caveat display title with a warm marker-yellow highlighter
/// swipe behind it and a gentle hand-circled count badge.
class TokaSectionHeader extends StatelessWidget {
  final String title;
  final int? count;
  final IconData? icon;
  final Widget? trailing;

  const TokaSectionHeader({
    super.key,
    required this.title,
    this.count,
    this.icon,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: TokaColors.crayonOrange),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: -4,
                        right: -4,
                        bottom: 3,
                        height: 11,
                        child: Transform.rotate(
                          angle: -0.008,
                          child: Container(
                            decoration: BoxDecoration(
                              color: TokaColors.markerYellow
                                  .withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: TokaFonts.display,
                          fontSize: 26,
                          fontWeight: FontWeight.w700,
                          color: TokaColors.ink,
                          height: 1.15,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 10),
                  Transform.rotate(
                    angle: -0.05,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: TokaColors.paper,
                        borderRadius: const BorderRadius.all(
                          Radius.elliptical(14, 11),
                        ),
                        border: Border.all(
                          color: TokaColors.crayonRed.withValues(alpha: 0.85),
                          width: 1.6,
                        ),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(
                          fontFamily: TokaFonts.handwritten,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: TokaColors.crayonRed,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// Friendly Sketch empty-state note matching `.scribble-box` in `sketch.html`
/// (warm dashed border on `paperDark`, no harsh brutalist frame).
class TokaEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Color? accentColor;

  const TokaEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final color = accentColor ?? TokaColors.crayonOrange;
    final stampedInk = Color.lerp(color, TokaColors.ink, 0.20) ?? color;
    final stampSeed = title.hashCode ^ icon.codePoint;
    return CustomPaint(
      painter: _DashedBoxPainter(
        color: TokaColors.inkMedium.withValues(alpha: 0.65),
        fillColor: TokaColors.paperDark.withValues(alpha: 0.72),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform(
              alignment: Alignment.center,
              transform: Matrix4.identity()
                ..setEntry(3, 2, 0.002)
                ..rotateX(0.08)
                ..rotateY(-0.10)
                ..rotateZ(-0.11),
              child: SizedBox(
                width: 66,
                height: 66,
                child: CustomPaint(
                  painter: _RoundStampPainter(
                    inkColor: stampedInk,
                    seed: stampSeed,
                  ),
                  child: Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Faint ink-press bleed offset behind the icon.
                        Transform.translate(
                          offset: const Offset(0.9, 0.7),
                          child: Icon(
                            icon,
                            size: 27,
                            color: stampedInk.withValues(alpha: 0.16),
                          ),
                        ),
                        Icon(
                          icon,
                          size: 27,
                          color: stampedInk.withValues(alpha: 0.78),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: TokaFonts.display,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: TokaColors.ink,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: TokaFonts.handwritten,
                fontSize: 16,
                color: TokaColors.inkMedium,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: onAction,
                icon: const Icon(Icons.add_rounded),
                label: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RoundStampPainter extends CustomPainter {
  final Color inkColor;
  final int seed;

  const _RoundStampPainter({required this.inkColor, required this.seed});

  void _drawWobblyRing(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required double strokeWidth,
    required double baseAlpha,
    required math.Random rng,
    int segments = 52,
    double gapChance = 0.14,
  }) {
    final step = (math.pi * 2) / segments;
    for (var i = 0; i < segments; i++) {
      // Natural dry-ink skips where the rubber stamp barely touched paper.
      if (rng.nextDouble() < gapChance) continue;

      final a0 = i * step;
      final a1 = (i + 0.92) * step;
      final r0 = radius + (rng.nextDouble() - 0.5) * 1.15;
      final r1 = radius + (rng.nextDouble() - 0.5) * 1.15;

      final p0 = Offset(center.dx + r0 * math.cos(a0), center.dy + r0 * math.sin(a0));
      final p1 = Offset(center.dx + r1 * math.cos(a1), center.dy + r1 * math.sin(a1));

      final segAlpha =
          (baseAlpha * (0.55 + rng.nextDouble() * 0.45)).clamp(0.12, 0.92);
      final paint = Paint()
        ..color = inkColor.withValues(alpha: segAlpha)
        ..strokeWidth = strokeWidth * (0.72 + rng.nextDouble() * 0.45)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(p0, p1, paint);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rng = math.Random(seed);
    final center = Offset(size.width / 2, size.height / 2);
    final outerR = size.width * 0.45;
    final innerR = size.width * 0.36;

    // Subtle uneven ink bleed blotches on paper.
    canvas.drawCircle(
      center + const Offset(0.5, 0.4),
      outerR,
      Paint()..color = inkColor.withValues(alpha: 0.055),
    );

    // Faint smudged double-press ghost ring.
    _drawWobblyRing(
      canvas,
      center: center + const Offset(0.9, 0.8),
      radius: outerR,
      strokeWidth: 1.5,
      baseAlpha: 0.16,
      rng: rng,
      segments: 36,
      gapChance: 0.35,
    );

    // Main outer rubber stamp ring with hand-cut irregularity & dry-ink gaps.
    _drawWobblyRing(
      canvas,
      center: center,
      radius: outerR,
      strokeWidth: 2.3,
      baseAlpha: 0.78,
      rng: rng,
      segments: 56,
      gapChance: 0.13,
    );

    // Inner hairline ring.
    _drawWobblyRing(
      canvas,
      center: center,
      radius: innerR,
      strokeWidth: 1.05,
      baseAlpha: 0.48,
      rng: rng,
      segments: 44,
      gapChance: 0.22,
    );

    // Fine ink-pad grain / stipple speckles around the rings & interior.
    for (var i = 0; i < 34; i++) {
      final angle = rng.nextDouble() * math.pi * 2;
      final band = i < 24
          ? outerR + (rng.nextDouble() - 0.5) * 4.5
          : innerR * (0.35 + rng.nextDouble() * 0.65);
      final dotR = 0.35 + rng.nextDouble() * 0.75;
      final dotAlpha = 0.14 + rng.nextDouble() * 0.34;
      canvas.drawCircle(
        Offset(
          center.dx + band * math.cos(angle),
          center.dy + band * math.sin(angle),
        ),
        dotR,
        Paint()..color = inkColor.withValues(alpha: dotAlpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RoundStampPainter oldDelegate) =>
      oldDelegate.inkColor != inkColor || oldDelegate.seed != seed;
}

class _DashedBoxPainter extends CustomPainter {
  final Color color;
  final Color fillColor;

  const _DashedBoxPainter({required this.color, required this.fillColor});

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndCorners(
      Offset.zero & size,
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(22),
      bottomLeft: const Radius.circular(20),
      bottomRight: const Radius.circular(24),
    );
    canvas.drawRRect(rrect, Paint()..color = fillColor);

    final borderPaint = Paint()
      ..color = color
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      const dashLen = 8.0;
      const gapLen = 6.0;
      while (distance < metric.length) {
        final end = math.min(distance + dashLen, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), borderPaint);
        distance += dashLen + gapLen;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBoxPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.fillColor != fillColor;
}

/// Physical rubber ink stamp for chore priority levels (`High`, `Normal`,
/// `Low`). Renders directly onto paper with no solid badge background,
/// slightly imperfect double-frame ink edges, restrained speckle, and a
/// subtle hand-stamped tilt.
class ChorePriorityStamp extends StatelessWidget {
  final TaskPriority priority;
  final bool compact;
  final int? seed;

  const ChorePriorityStamp({
    super.key,
    required this.priority,
    this.compact = false,
    this.seed,
  });

  static Color inkColorFor(TaskPriority priority) {
    return switch (priority) {
      TaskPriority.high => const Color(0xFFB83227), // Stamped crimson ink
      TaskPriority.normal => const Color(0xFF9C5A1A), // Stamped warm ochre ink
      TaskPriority.low => const Color(0xFF476A7C), // Stamped slate-blue ink
    };
  }

  static double angleFor(TaskPriority priority) {
    return switch (priority) {
      TaskPriority.high => -0.055,
      TaskPriority.normal => -0.025,
      TaskPriority.low => 0.035,
    };
  }

  /// Deterministic per-chore 3D rubber-stamp transform (subtle roll, pitch, yaw)
  /// so every chore card looks freshly hand-stamped without jittering on rebuild.
  static Matrix4 stampTransform(TaskPriority priority, int? seed) {
    if (seed == null) {
      return Matrix4.rotationZ(angleFor(priority));
    }
    final rng = math.Random(seed ^ (priority.index * 7919));
    final roll = (rng.nextDouble() * 2 - 1) * 0.12; // ~ -7° to +7°
    final pitch = (rng.nextDouble() * 2 - 1) * 0.16; // subtle vertical press angle
    final yaw = (rng.nextDouble() * 2 - 1) * 0.20; // subtle horizontal press angle
    return Matrix4.identity()
      ..setEntry(3, 2, 0.0025)
      ..rotateX(pitch)
      ..rotateY(yaw)
      ..rotateZ(roll);
  }

  @override
  Widget build(BuildContext context) {
    final ink = inkColorFor(priority);
    final label = priority.label.toUpperCase();
    final effectiveSeed = seed ?? (priority.index + 1);

    final stamp = CustomPaint(
      painter: _InkStampPainter(
        inkColor: ink,
        seed: effectiveSeed,
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 7 : 8,
          vertical: compact ? 2.5 : 3.5,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: TokaFonts.handwritten,
            fontSize: compact ? 11.5 : 12.5,
            letterSpacing: 1.4,
            height: 1.0,
            color: ink.withValues(alpha: 0.9),
          ),
        ),
      ),
    );

    if (compact) return stamp;
    return Transform(
      alignment: Alignment.center,
      transform: stampTransform(priority, seed),
      child: stamp,
    );
  }
}

class _InkStampPainter extends CustomPainter {
  final Color inkColor;
  final int seed;

  const _InkStampPainter({required this.inkColor, required this.seed});

  @override
  void paint(Canvas canvas, Size size) {
    final outerRect = Offset.zero & size;

    // Whisper-light paper ink absorption (never a solid pill/badge fill).
    canvas.drawRRect(
      RRect.fromRectAndRadius(outerRect, const Radius.circular(2.5)),
      Paint()..color = inkColor.withValues(alpha: 0.045),
    );

    // Outer hand-stamped frame with slight ink-edge breaks.
    final outerPaint = Paint()
      ..color = inkColor.withValues(alpha: 0.82)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final r = 2.2;
    final w = size.width;
    final h = size.height;
    final path = Path()
      // Top edge with a tiny dry-ink break
      ..moveTo(r, 0.4)
      ..lineTo(w * 0.62, 0.1)
      ..moveTo(w * 0.66, 0.3)
      ..lineTo(w - r, 0.5)
      // Right edge
      ..lineTo(w - 0.3, r)
      ..lineTo(w - 0.5, h - r)
      // Bottom edge with a subtle break
      ..lineTo(w - r, h - 0.3)
      ..lineTo(w * 0.34, h - 0.1)
      ..moveTo(w * 0.30, h - 0.4)
      ..lineTo(r, h - 0.5)
      // Left edge
      ..lineTo(0.4, h - r)
      ..lineTo(0.2, r)
      ..lineTo(r, 0.4);
    canvas.drawPath(path, outerPaint);

    // Inner hairline stamp frame.
    final innerPaint = Paint()
      ..color = inkColor.withValues(alpha: 0.38)
      ..strokeWidth = 0.75
      ..style = PaintingStyle.stroke;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        outerRect.deflate(2.4),
        const Radius.circular(1.2),
      ),
      innerPaint,
    );

    // Restrained deterministic ink speckles near corners.
    final dotPaint = Paint()..color = inkColor.withValues(alpha: 0.28);
    final offset = (seed % 3) * 1.1;
    canvas.drawCircle(Offset(3.2 + offset, 2.2), 0.7, dotPaint);
    canvas.drawCircle(Offset(w - 4.0 - offset, h - 2.3), 0.65, dotPaint);
    canvas.drawCircle(Offset(w - 2.5, 4.0 + offset * 0.5), 0.55, dotPaint);
  }

  @override
  bool shouldRepaint(covariant _InkStampPainter oldDelegate) =>
      oldDelegate.inkColor != inkColor || oldDelegate.seed != seed;
}

/// Reusable collapsible **Advanced** customization container in Sketch style.
class TokaAdvancedSection extends StatefulWidget {
  final String title;
  final String subtitle;
  final List<String> activeHighlights;
  final List<Widget> children;
  final bool initiallyExpanded;

  const TokaAdvancedSection({
    super.key,
    this.title = 'Advanced',
    this.subtitle = 'Optional rules, reminders, and extra controls',
    this.activeHighlights = const [],
    required this.children,
    this.initiallyExpanded = false,
  });

  @override
  State<TokaAdvancedSection> createState() => _TokaAdvancedSectionState();
}

class _TokaAdvancedSectionState extends State<TokaAdvancedSection> {
  late bool _expanded;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    final hasCustom = widget.activeHighlights.isNotEmpty;
    return Material(
      color: hasCustom ? TokaColors.stickyYellow : TokaColors.paperDark,
      shape: RoundedRectangleBorder(
        borderRadius: TokaColors.sketchRadius,
        side: BorderSide(
          color: TokaColors.ink.withValues(alpha: 0.45),
          width: 1.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: _expanded,
          onExpansionChanged: (v) => setState(() => _expanded = v),
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          childrenPadding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          leading: Icon(
            Icons.tune_rounded,
            color: hasCustom ? TokaColors.primary : TokaColors.ink,
          ),
          title: Row(
            children: [
              Text(
                widget.title,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (hasCustom) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: TokaColors.markerOrange,
                    borderRadius: TokaColors.sketchPillRadius,
                    border: Border.all(
                      color: TokaColors.ink.withValues(alpha: 0.6),
                      width: 1.2,
                    ),
                  ),
                  child: Text(
                    '${widget.activeHighlights.length} active',
                    style: const TextStyle(
                      fontFamily: TokaFonts.handwritten,
                      fontSize: 12,
                      color: TokaColors.ink,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(
            hasCustom && !_expanded
                ? widget.activeHighlights.join(' · ')
                : widget.subtitle,
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          children: widget.children,
        ),
      ),
    );
  }
}
