import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../moon_catalog.dart';
import 'color_picker_dialog.dart';

class GradientEditResult {
  const GradientEditResult({required this.colors, required this.positions});

  final List<int> colors;

  /// Три позиции 0..255; для двойного градиента используются первые две.
  final List<int> positions;
}

Future<GradientEditResult?> showMoonGradientEditor(
  BuildContext context, {
  required String paletteId,
  required List<int> colors,
  required List<int> positions,
}) {
  return showDialog<GradientEditResult>(
    context: context,
    builder: (_) => GradientEditorDialog(
      paletteId: paletteId,
      initialColors: colors,
      initialPositions: positions,
    ),
  );
}

class GradientEditorDialog extends StatefulWidget {
  const GradientEditorDialog({
    super.key,
    required this.paletteId,
    required this.initialColors,
    required this.initialPositions,
  });

  final String paletteId;
  final List<int> initialColors;
  final List<int> initialPositions;

  @override
  State<GradientEditorDialog> createState() => _GradientEditorDialogState();
}

class _GradientEditorDialogState extends State<GradientEditorDialog> {
  late final List<int> _colors;
  late final List<int> _positions;
  String? _error;

  bool get _triple => widget.paletteId == kCustom3PaletteId;
  int get _count => _triple ? 3 : 2;
  String get _title =>
      _triple ? 'Свой тройной градиент' : 'Свой двойной градиент';

  @override
  void initState() {
    super.initState();
    _colors = List<int>.of(widget.initialColors.take(_count), growable: false);
    while (_colors.length < _count) {
      _colors.add(
        _colors.length == 1 ? kDefaultGradientColor2 : kDefaultGradientColor3,
      );
    }
    _positions = List<int>.generate(
      3,
      (i) => i < widget.initialPositions.length
          ? widget.initialPositions[i].clamp(0, 255).toInt()
          : kDefaultGradientPositions[i],
      growable: false,
    );
    _ensureDistinct();
  }

  void _ensureDistinct() {
    if (_positions.take(_count).toSet().length == _count) return;
    _evenPositions(notify: false);
  }

  void _evenPositions({bool notify = true}) {
    void apply() {
      if (_triple) {
        _positions[0] = 0;
        _positions[1] = 85;
        _positions[2] = 171;
      } else {
        _positions[0] = 0;
        _positions[1] = 128;
      }
      _error = null;
    }

    if (notify) {
      setState(apply);
    } else {
      apply();
    }
  }

  PaletteDef get _preview => customGradientPalette(
    id: widget.paletteId,
    color1: _colors[0],
    color2: _colors[1],
    color3: _triple ? _colors[2] : kDefaultGradientColor3,
    positions: _positions,
  );

  Future<void> _pickColor(int index) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showMoonColorPicker(
      context,
      initialColor: _colors[index],
    );
    if (!mounted || chosen == null) return;
    setState(() => _colors[index] = chosen & 0xFFFFFF);
  }

  void _apply() {
    final used = _positions.take(_count).toList();
    if (used.toSet().length != _count) {
      setState(() {
        _error =
            'Расположение цветов не должно совпадать — подвиньте ползунок.';
      });
      return;
    }
    Navigator.of(context).pop(
      GradientEditResult(
        colors: List<int>.unmodifiable(_colors),
        positions: List<int>.unmodifiable(_positions),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = _preview;
    return Dialog(
      key: const Key('gradient-editor'),
      backgroundColor: AppColors.surfaceHigh,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: AppColors.outlineBright.withValues(alpha: 0.7)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.gradient_rounded,
                    color: AppColors.moon,
                    size: 23,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      _title,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontSize: 20),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Закрыть',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 21),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  SizedBox(
                    key: const Key('gradient-ring-preview'),
                    width: 104,
                    height: 104,
                    child: CustomPaint(painter: _GradientRingPainter(palette)),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Превью кольца',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 7),
                        _GradientBarPreview(palette: palette),
                        const SizedBox(height: 7),
                        const Text(
                          'Низ — LED 0 (0°). Дальше по ленте до последнего сектора (255 ≈ 359°), затем плавный поворот к началу.',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 10.4,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < _count; i++) ...[
                _StopEditor(
                  index: i,
                  color: _colors[i],
                  position: _positions[i],
                  onPick: () => _pickColor(i),
                  onPosition: (value) {
                    setState(() {
                      _positions[i] = value.round().clamp(0, 255);
                      _error = null;
                    });
                  },
                ),
                const SizedBox(height: 9),
              ],
              Row(
                children: [
                  TextButton.icon(
                    key: const Key('gradient-even'),
                    onPressed: () => _evenPositions(),
                    icon: const Icon(Icons.balance_rounded, size: 17),
                    label: const Text('Равномерно'),
                  ),
                  const Spacer(),
                  Text(
                    _triple ? '3 опорных цвета' : '2 опорных цвета',
                    style: const TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.8,
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 7, right: 4),
                  child: Text(
                    _error!,
                    key: const Key('gradient-editor-error'),
                    style: const TextStyle(
                      color: AppColors.red,
                      fontSize: 11.6,
                      height: 1.3,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Отмена'),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      key: const Key('gradient-editor-apply'),
                      onPressed: _apply,
                      icon: const Icon(Icons.check_rounded, size: 19),
                      label: const Text('Применить градиент'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StopEditor extends StatelessWidget {
  const _StopEditor({
    required this.index,
    required this.color,
    required this.position,
    required this.onPick,
    required this.onPosition,
  });

  final int index;
  final int color;
  final int position;
  final VoidCallback onPick;
  final ValueChanged<double> onPosition;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(right: 4),
      padding: const EdgeInsets.fromLTRB(11, 8, 6, 3),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.9)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  key: Key('gradient-color-$index'),
                  onTap: onPick,
                  borderRadius: BorderRadius.circular(14),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: Color(0xFF000000 | (color & 0xFFFFFF)),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.4),
                            ),
                            boxShadow: const [
                              BoxShadow(color: Colors.black38, blurRadius: 6),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Цвет ${index + 1}',
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            colorToHex(color),
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 12,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.colorize_rounded,
                          size: 16,
                          color: AppColors.moon,
                        ),
                        const SizedBox(width: 2),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 55,
                child: Text(
                  gradientPositionDegrees(position),
                  key: Key('gradient-degrees-$index'),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: AppColors.moon,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              const SizedBox(width: 2),
              const Text(
                'Место',
                style: TextStyle(color: AppColors.textMuted, fontSize: 10.8),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3.2,
                    thumbShape: const RoundSliderThumbShape(
                      enabledThumbRadius: 7,
                    ),
                    overlayShape: const RoundSliderOverlayShape(
                      overlayRadius: 14,
                    ),
                  ),
                  child: Slider(
                    key: Key('gradient-position-$index'),
                    value: position.toDouble(),
                    min: 0,
                    max: 255,
                    divisions: 255,
                    label: gradientPositionDegrees(position),
                    onChanged: onPosition,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GradientBarPreview extends StatelessWidget {
  const _GradientBarPreview({required this.palette});

  final PaletteDef palette;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return SizedBox(
          height: 48,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 5,
                height: 30,
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: paletteGradient(palette),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.16),
                    ),
                  ),
                ),
              ),
              if (palette.positions != null)
                for (final pos in palette.positions!)
                  Positioned(
                    left: (width * pos / 256.0 - 3).clamp(0.0, width - 6),
                    top: 0,
                    child: Container(
                      width: 6,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(3),
                        border: Border.all(color: Colors.black45, width: 0.7),
                        boxShadow: const [
                          BoxShadow(color: Colors.black54, blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
              const Positioned(
                left: 1,
                bottom: 0,
                child: Text(
                  '0°',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 9.5),
                ),
              ),
              const Positioned(
                right: 0,
                bottom: 0,
                child: Text(
                  '359°',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 9.5),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GradientRingPainter extends CustomPainter {
  const _GradientRingPainter(this.palette);

  final PaletteDef palette;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.39;
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.045)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13,
    );
    const dots = 48;
    for (var i = 0; i < dots; i++) {
      final angle = math.pi / 2 + i * 2 * math.pi / dots;
      final color = samplePaletteDef(palette, i / dots);
      final point = Offset(
        center.dx + math.cos(angle) * radius,
        center.dy + math.sin(angle) * radius,
      );
      canvas.drawCircle(
        point,
        4.6,
        Paint()
          ..color = color.withValues(alpha: 0.22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(point, 3.1, Paint()..color = color);
    }
    canvas.drawCircle(
      center,
      radius * 0.54,
      Paint()..color = palette.lightColor.withValues(alpha: 0.08),
    );
    final marker = Offset(center.dx, center.dy + radius);
    canvas.drawCircle(marker, 5.4, Paint()..color = AppColors.surface);
    canvas.drawCircle(
      marker,
      5.4,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );
  }

  @override
  bool shouldRepaint(covariant _GradientRingPainter oldDelegate) => true;
}
