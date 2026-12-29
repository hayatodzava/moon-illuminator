import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../models.dart';
import '../moon_catalog.dart';

/// Нарисованная луна: её свечение и цвета кольца зависят от состояния
/// светильника. Это иллюстрация в приложении, а не изображение с камеры.
class MoonVisual extends StatelessWidget {
  const MoonVisual({super.key, required this.status});

  final DeviceStatus? status;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 268,
      width: double.infinity,
      child: Semantics(
        label: status == null
            ? 'Луна'
            : 'Луна: ${effectFor(status!.mode).title}, палитра ${paletteFor(status!.palette).title}, яркость ${status!.effectiveBrightness} процентов',
        image: true,
        child: CustomPaint(painter: _MoonPainter(status)),
      ),
    );
  }
}

class _MoonPainter extends CustomPainter {
  const _MoonPainter(this.status);

  final DeviceStatus? status;

  static const List<(double, double, double)> _craters = [
    (-0.43, -0.27, 0.16),
    (-0.15, -0.49, 0.085),
    (0.20, -0.36, 0.12),
    (0.46, 0.02, 0.095),
    (0.17, 0.29, 0.19),
    (-0.28, 0.33, 0.12),
    (-0.56, 0.20, 0.065),
    (-0.04, -0.08, 0.07),
    (-0.05, 0.61, 0.055),
    (0.55, -0.33, 0.050),
    (0.37, 0.56, 0.052),
    (-0.64, -0.02, 0.040),
  ];

  static double _hash(int index, int salt) {
    var x = (index + 1) * 0x9E3779B1 + salt * 0x85EBCA77;
    x &= 0x7fffffff;
    x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0x7fffffff;
    x = ((x ^ (x >> 12)) * 0x297A2D39) & 0x7fffffff;
    return ((x ^ (x >> 15)) & 0xffff) / 65535.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final isClock = status?.mode == 'clock';
    final palette = status == null
        ? paletteForStatus('amber', kDefaultCustomColor)
        : isClock
        ? status!.clockPalette
        : status!.activePalette;
    final lit = status?.outputOn ?? false;
    final powerRequested = status?.power ?? false;
    final fraction = lit
        ? (status!.effectiveBrightness / 100.0).clamp(0.10, 1.0).toDouble()
        : 0.0;
    final center = Offset(size.width / 2, size.height / 2 - 1);
    final radius = math.min(size.width, size.height) * 0.296;
    final glow = palette.mainColor;
    final light = palette.lightColor;

    // Далёкие звёзды на фоне. Они не анимируются, чтобы не отвлекать от света.
    for (var i = 0; i < 34; i++) {
      final dx = (_hash(i, 3) - 0.5) * size.width;
      final dy = (_hash(i, 7) - 0.5) * size.height * 0.95;
      final p = center + Offset(dx, dy);
      if ((p - center).distance < radius + 36) continue;
      final r = 0.45 + _hash(i, 11) * 1.05;
      final alpha = 0.10 + _hash(i, 13) * 0.28;
      canvas.drawCircle(
        p,
        r,
        Paint()..color = AppColors.textPrimary.withValues(alpha: alpha),
      );
    }

    if (fraction > 0) {
      final haloRect = Rect.fromCircle(center: center, radius: radius + 118);
      final haloPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            glow.withValues(alpha: 0.44 * fraction),
            Color.lerp(glow, light, 0.35)!.withValues(alpha: 0.19 * fraction),
            glow.withValues(alpha: 0.055 * fraction),
            glow.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.42, 0.72, 1.0],
        ).createShader(haloRect);
      canvas.drawCircle(center, radius + 118, haloPaint);

      // Тёплое ядро свечения непосредственно у кромки.
      canvas.drawCircle(
        center,
        radius + 7,
        Paint()
          ..color = light.withValues(alpha: 0.26 * fraction)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
    }

    // Кольцо адресной ленты вокруг луны.
    final ringRadius = radius + 23;
    if (isClock && status != null) {
      // Режим часов: рисуем все 82 диода кольца их настоящими цветами ролей.
      // Нумерация как у железа: LED0 сразу после нижнего стыка по часовой.
      final frame = clockLedFrame(
        status!.clockPalette,
        minuteOfDay: status!.currentMinuteOfDay,
        clockwise: status!.clockClockwise,
        count: status!.ledCount,
      );
      final handLeds = clockHandLedIndices(
        minuteOfDay: status!.currentMinuteOfDay,
        clockwise: status!.clockClockwise,
        count: status!.ledCount,
      );
      final count = frame.length;
      for (var i = 0; i < count; i++) {
        final angle = math.pi / 2 + (i + 0.5) / count * math.pi * 2;
        final dotCenter =
            center + Offset(math.cos(angle), math.sin(angle)) * ringRadius;
        final color = frame[i];
        if (fraction > 0) {
          if (handLeds.contains(i)) {
            canvas.drawCircle(
              dotCenter,
              5.2,
              Paint()
                ..color = color.withValues(alpha: 0.25 * fraction)
                ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
            );
            canvas.drawCircle(
              dotCenter,
              2.3,
              Paint()
                ..color = Color.lerp(
                  color,
                  Colors.white,
                  0.16,
                )!.withValues(alpha: 0.30 + 0.70 * fraction),
            );
          } else if (color.computeLuminance() > 0.0005) {
            // Фон уже приглушён в кадре; рисуем его мелкой тусклой точкой.
            canvas.drawCircle(
              dotCenter,
              1.35,
              Paint()..color = color.withValues(alpha: 0.85 * fraction),
            );
          }
        } else {
          canvas.drawCircle(
            dotCenter,
            1.3,
            Paint()
              ..color = AppColors.textSecondary.withValues(
                alpha: powerRequested ? 0.18 : 0.28,
              ),
          );
        }
      }
    } else {
      const dots = 36;
      for (var i = 0; i < dots; i++) {
        final angle = -math.pi / 2 + i / dots * math.pi * 2;
        final dotCenter =
            center + Offset(math.cos(angle), math.sin(angle)) * ringRadius;
        final color = samplePaletteDef(palette, i / dots);
        if (fraction > 0) {
          canvas.drawCircle(
            dotCenter,
            5.2,
            Paint()
              ..color = color.withValues(alpha: 0.25 * fraction)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
          );
          canvas.drawCircle(
            dotCenter,
            2.05,
            Paint()
              ..color = Color.lerp(
                color,
                Colors.white,
                0.16,
              )!.withValues(alpha: 0.30 + 0.70 * fraction),
          );
        } else {
          canvas.drawCircle(
            dotCenter,
            1.8,
            Paint()
              ..color = AppColors.textSecondary.withValues(
                alpha: powerRequested ? 0.18 : 0.28,
              ),
          );
        }
      }
    }

    // Диск луны.
    final discRect = Rect.fromCircle(center: center, radius: radius);
    final lightColor = Color.lerp(light, const Color(0xFFFFFBF0), 0.34)!;
    final midColor = Color.lerp(
      palette.mainColor,
      const Color(0xFFD3CEC0),
      0.47,
    )!;
    final edgeColor = Color.lerp(
      palette.colors.first,
      const Color(0xFF34435F),
      0.53,
    )!;
    final moonPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.36, -0.42),
        radius: 1.22,
        colors: lit
            ? [
                Color.lerp(lightColor, Colors.white, 0.36)!,
                lightColor,
                midColor,
                edgeColor,
              ]
            : const [
                Color(0xFF2C3852),
                Color(0xFF1D2941),
                Color(0xFF131B2E),
                Color(0xFF0B1120),
              ],
        stops: const [0.0, 0.34, 0.72, 1.0],
      ).createShader(discRect);
    canvas.drawCircle(center, radius, moonPaint);

    canvas.save();
    canvas.clipPath(Path()..addOval(discRect));
    final craterColor = lit
        ? Color.lerp(edgeColor, const Color(0xFF0B1020), 0.35)!
        : const Color(0xFF070C18);
    for (final crater in _craters) {
      final craterCenter =
          center + Offset(crater.$1 * radius, crater.$2 * radius);
      final craterRadius = crater.$3 * radius;
      canvas.drawCircle(
        craterCenter,
        craterRadius,
        Paint()..color = craterColor.withValues(alpha: lit ? 0.16 : 0.39),
      );
      canvas.drawCircle(
        craterCenter.translate(-craterRadius * 0.10, -craterRadius * 0.10),
        craterRadius * 0.82,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, radius * 0.015)
          ..color = Colors.white.withValues(alpha: lit ? 0.075 : 0.035),
      );
    }

    // Затенение нижнего правого края придаёт диску объём.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.48, -0.48),
          radius: 1.28,
          colors: [
            Colors.transparent,
            Colors.transparent,
            const Color(0xFF060A15).withValues(alpha: lit ? 0.16 : 0.32),
            const Color(0xFF03060D).withValues(alpha: lit ? 0.46 : 0.58),
          ],
          stops: const [0.0, 0.52, 0.82, 1.0],
        ).createShader(discRect),
    );
    canvas.restore();

    // Тонкая подсветка кромки.
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1
        ..color = Colors.white.withValues(alpha: lit ? 0.29 : 0.08),
    );
    if (fraction > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - 0.8),
        math.pi * 1.05,
        math.pi * 0.78,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round
          ..color = light.withValues(alpha: 0.68 * fraction),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MoonPainter oldDelegate) {
    final a = oldDelegate.status;
    final b = status;
    if (a == null || b == null) return a != b;
    return a.power != b.power ||
        a.outputOn != b.outputOn ||
        a.effectiveBrightness != b.effectiveBrightness ||
        a.palette != b.palette ||
        a.customColor != b.customColor ||
        a.gradientColor2 != b.gradientColor2 ||
        a.gradientColor3 != b.gradientColor3 ||
        !listEquals(a.gradientPositions, b.gradientPositions) ||
        a.clockClockwise != b.clockClockwise ||
        a.timeSynced != b.timeSynced ||
        a.localTime != b.localTime ||
        a.ledCount != b.ledCount ||
        a.mode != b.mode;
  }
}
