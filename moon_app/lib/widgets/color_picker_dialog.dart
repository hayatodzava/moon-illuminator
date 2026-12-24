import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_theme.dart';
import '../moon_catalog.dart';

Future<int?> showMoonColorPicker(
  BuildContext context, {
  required int initialColor,
}) {
  return showDialog<int>(
    context: context,
    builder: (_) => MoonColorPickerDialog(initialColor: initialColor),
  );
}

int _rgbOf(Color color) =>
    ((color.r * 255).round() << 16) |
    ((color.g * 255).round() << 8) |
    (color.b * 255).round();

String _hexDigits(int rgb) =>
    (rgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

const List<int> _presetColors = [
  0xFFB86B, // янтарь
  0x9FB6FF, // лунный свет
  0x39D5E6, // океан
  0xFF6B8A, // закат
  0x4CE0B3, // мята
  0xB07CFF, // лаванда
  0xFF8A3D, // апельсин
  0xFF4D9A, // сакура
  0x7CFF6B, // лайм
  0xFFF3D1, // тёплый белый
];

class MoonColorPickerDialog extends StatefulWidget {
  const MoonColorPickerDialog({super.key, required this.initialColor});

  final int initialColor;

  @override
  State<MoonColorPickerDialog> createState() => _MoonColorPickerDialogState();
}

class _MoonColorPickerDialogState extends State<MoonColorPickerDialog> {
  late HSVColor _hsv;
  late final TextEditingController _hexController;

  @override
  void initState() {
    super.initState();
    final color = Color(0xFF000000 | (widget.initialColor & 0xFFFFFF));
    _hsv = HSVColor.fromColor(color);
    _hexController = TextEditingController(text: _hexDigits(_rgbOf(color)));
  }

  @override
  void dispose() {
    _hexController.dispose();
    super.dispose();
  }

  void _setHsv(HSVColor hsv, {bool updateHex = true}) {
    setState(() {
      _hsv = hsv;
      if (updateHex) {
        final text = _hexDigits(_rgbOf(hsv.toColor()));
        _hexController.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
    });
  }

  void _updateSv(Offset local, Size size) {
    final s = (local.dx / size.width).clamp(0.0, 1.0).toDouble();
    final v = (1.0 - local.dy / size.height).clamp(0.0, 1.0).toDouble();
    _setHsv(_hsv.withSaturation(s).withValue(v));
  }

  void _updateHue(Offset local, double width) {
    final hue = ((local.dx / width).clamp(0.0, 1.0) * 360.0).clamp(0.0, 359.9);
    _setHsv(_hsv.withHue(hue));
  }

  void _applyHex(String raw) {
    final cleaned = raw.replaceAll('#', '').trim();
    if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(cleaned)) return;
    final rgb = int.parse(cleaned, radix: 16);
    _setHsv(HSVColor.fromColor(Color(0xFF000000 | rgb)), updateHex: false);
  }

  @override
  Widget build(BuildContext context) {
    final preview = _hsv.toColor();
    final rgb = _rgbOf(preview);
    return Dialog(
      backgroundColor: AppColors.surfaceHigh,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: BorderSide(color: AppColors.outlineBright.withValues(alpha: 0.7)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 350),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.palette_rounded,
                    color: AppColors.moon,
                    size: 22,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Свой цвет',
                      style: Theme.of(context).textTheme.titleLarge,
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
                  Container(
                    width: 54,
                    height: 54,
                    decoration: BoxDecoration(
                      color: preview,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: preview.withValues(alpha: 0.38),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          colorToHex(rgb),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.8,
                          ),
                        ),
                        const SizedBox(height: 3),
                        const Text(
                          'Цвет применится ко всем анимациям как своя палитра',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 10.8,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final size = Size(constraints.maxWidth, 180);
                  return GestureDetector(
                    key: const Key('color-sv-area'),
                    behavior: HitTestBehavior.opaque,
                    onPanDown: (details) =>
                        _updateSv(details.localPosition, size),
                    onPanUpdate: (details) =>
                        _updateSv(details.localPosition, size),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: CustomPaint(
                        size: size,
                        painter: _SaturationValuePainter(_hsv),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  return SizedBox(
                    height: 30,
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Positioned.fill(
                          top: 3,
                          bottom: 3,
                          child: GestureDetector(
                            key: const Key('color-hue-slider'),
                            behavior: HitTestBehavior.opaque,
                            onPanDown: (details) =>
                                _updateHue(details.localPosition, width),
                            onPanUpdate: (details) =>
                                _updateHue(details.localPosition, width),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(99),
                                gradient: LinearGradient(
                                  colors: List<Color>.generate(
                                    13,
                                    (i) => HSVColor.fromAHSV(
                                      1,
                                      (i * 30.0).clamp(0, 359.9),
                                      1,
                                      1,
                                    ).toColor(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: (_hsv.hue / 360.0 * width - 2.5)
                              .clamp(0.0, width - 5)
                              .toDouble(),
                          top: 0,
                          child: Container(
                            width: 5,
                            height: 30,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: Colors.black54,
                                width: 0.8,
                              ),
                              boxShadow: const [
                                BoxShadow(color: Colors.black45, blurRadius: 4),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('color-hex-field'),
                controller: _hexController,
                maxLength: 6,
                enabled: true,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]')),
                ],
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 14,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w600,
                ),
                decoration: const InputDecoration(
                  labelText: 'HEX-код цвета',
                  prefixText: '# ',
                  counterText: '',
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 12,
                  ),
                ),
                onChanged: _applyHex,
                onSubmitted: _applyHex,
              ),
              const SizedBox(height: 11),
              Wrap(
                spacing: 9,
                runSpacing: 8,
                children: [
                  for (final preset in _presetColors)
                    InkWell(
                      key: Key('color-preset-${_hexDigits(preset)}'),
                      onTap: () => _setHsv(
                        HSVColor.fromColor(Color(0xFF000000 | preset)),
                      ),
                      borderRadius: BorderRadius.circular(99),
                      child: Container(
                        width: 25,
                        height: 25,
                        decoration: BoxDecoration(
                          color: Color(0xFF000000 | preset),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(
                              alpha: preset == rgb ? 0.95 : 0.22,
                            ),
                            width: preset == rgb ? 2.2 : 1,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Отмена'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      key: const Key('color-picker-apply'),
                      onPressed: () => Navigator.of(context).pop(rgb),
                      icon: const Icon(Icons.check_rounded, size: 19),
                      label: const Text('Выбрать цвет'),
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

class _SaturationValuePainter extends CustomPainter {
  const _SaturationValuePainter(this.hsv);

  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..color = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.white, Colors.transparent],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(rect),
    );
    final indicator = Offset(
      hsv.saturation * size.width,
      (1 - hsv.value) * size.height,
    );
    canvas.drawCircle(
      indicator,
      9,
      Paint()..color = Colors.black.withValues(alpha: 0.3),
    );
    canvas.drawCircle(
      indicator,
      8,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = Colors.white,
    );
    canvas.drawCircle(indicator, 4.5, Paint()..color = hsv.toColor());
  }

  @override
  bool shouldRepaint(covariant _SaturationValuePainter oldDelegate) =>
      oldDelegate.hsv != hsv;
}
