import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../controller.dart';
import '../models.dart';
import '../moon_catalog.dart';
import '../widgets/color_picker_dialog.dart';

/// Создание и редактирование одной команды расписания.
/// По умолчанию каждый параметр выключен и подписан «Не изменять».
class CommandEditorScreen extends StatefulWidget {
  const CommandEditorScreen({
    super.key,
    required this.controller,
    required this.initialMinute,
    this.command,
  });

  final MoonController controller;
  final int initialMinute;
  final ScheduleCommand? command;

  @override
  State<CommandEditorScreen> createState() => _CommandEditorScreenState();
}

class _CommandEditorScreenState extends State<CommandEditorScreen> {
  late int _minute;
  bool? _power;
  String? _mode;
  int? _brightness;
  String? _palette;
  int? _speed;
  late String _modeDraft;
  late String _paletteDraft;
  late int _colorDraft;
  late int _gradientColorDraft2;
  late int _gradientColorDraft3;
  late List<int> _positionsDraft;
  late double _brightnessDraft;
  late double _speedDraft;
  bool _saving = false;
  String? _formError;

  MoonController get _controller => widget.controller;
  bool get _editing => widget.command != null;
  PaletteDef get _draftPalette => paletteForStatus(
    _paletteDraft,
    _colorDraft,
    color2: _gradientColorDraft2,
    color3: _gradientColorDraft3,
    positions: _positionsDraft,
  );

  @override
  void initState() {
    super.initState();
    final command = widget.command;
    final status = _controller.status;
    _minute =
        command?.minuteOfDay ?? widget.initialMinute.clamp(0, 1439).toInt();
    _power = command?.power;
    _mode = command?.mode;
    _brightness = command?.brightness;
    _palette = command?.palette;
    _speed = command?.speed;
    _modeDraft = _mode ?? status?.mode ?? 'breathe';
    _paletteDraft = _palette ?? status?.palette ?? 'amber';
    _colorDraft = command?.color ?? status?.customColor ?? kDefaultCustomColor;
    _gradientColorDraft2 = status?.gradientColor2 ?? kDefaultGradientColor2;
    _gradientColorDraft3 = status?.gradientColor3 ?? kDefaultGradientColor3;
    _positionsDraft = status?.gradientPositions ?? kDefaultGradientPositions;
    _brightnessDraft = (_brightness ?? status?.brightness ?? 55)
        .clamp(1, 100)
        .toDouble();
    _speedDraft = (_speed ?? status?.speed ?? 50).clamp(1, 100).toDouble();
  }

  ScheduleCommand _buildCommand() {
    return ScheduleCommand(
      id: widget.command?.id ?? _controller.nextCommandId(),
      minuteOfDay: _minute,
      power: _power,
      mode: _mode,
      brightness: _brightness,
      palette: _palette,
      color: _palette == kCustomPaletteId ? _colorDraft : null,
      speed: _speed,
    );
  }

  Future<void> _pickColor() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showMoonColorPicker(
      context,
      initialColor: _colorDraft,
    );
    if (!mounted || chosen == null) return;
    setState(() {
      _colorDraft = chosen;
      _paletteDraft = kCustomPaletteId;
      _palette = kCustomPaletteId;
      _formError = null;
    });
  }

  void _setError(String? message) {
    setState(() {
      _formError = message;
    });
  }

  Future<void> _pickTime() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60),
      helpText: 'Время команды',
      cancelText: 'Отмена',
      confirmText: 'Готово',
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        );
      },
    );
    if (!mounted || picked == null) return;
    setState(() {
      _minute = picked.hour * 60 + picked.minute;
      _formError = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final command = _buildCommand();
    final validation = command.validationError;
    if (validation != null) {
      _setError(validation);
      return;
    }
    setState(() {
      _saving = true;
      _formError = null;
    });
    final ok = await _controller.upsertCommand(command);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _formError = _controller.actionError ?? 'Не удалось сохранить команду.';
    });
  }

  Future<void> _delete() async {
    final command = widget.command;
    if (command == null || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Удалить команду?'),
          content: Text(
            '${command.timeLabel} · ежедневно\n${command.summaryLabel}.\n\nЭто действие сразу изменит расписание светильника.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Отмена'),
            ),
            FilledButton(
              key: const Key('confirm-delete'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.red,
                foregroundColor: const Color(0xFF3C0A0A),
                minimumSize: const Size(0, 44),
              ),
              child: const Text('Удалить'),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _saving = true;
      _formError = null;
    });
    final ok = await _controller.deleteCommand(command.id);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = false;
      _formError = _controller.actionError ?? 'Не удалось удалить команду.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final preview = _buildCommand().summaryLabel;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        leading: IconButton(
          key: const Key('editor-close'),
          tooltip: 'Закрыть',
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded),
        ),
        title: Text(_editing ? 'Команда' : 'Новая команда'),
        actions: [
          if (_editing)
            IconButton(
              key: const Key('editor-delete-appbar'),
              tooltip: 'Удалить команду',
              onPressed: _saving ? null : _delete,
              color: AppColors.red,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: NightBackground(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 34),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_formError != null) ...[
                _FormError(message: _formError!),
                const SizedBox(height: 12),
              ],
              _TimeCard(minute: _minute, enabled: !_saving, onTap: _pickTime),
              const SizedBox(height: 12),
              _PreviewCard(summary: preview),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.065),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: AppColors.accent.withValues(alpha: 0.18),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.tune_rounded,
                        size: 17,
                        color: AppColors.accent,
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        'Всё выключено — значит «Не изменять». Включите только то, что должна сделать команда: остальные параметры света останутся прежними.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontSize: 11.9,
                          height: 1.42,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _OptionalSection(
                title: 'Питание',
                icon: Icons.power_settings_new_rounded,
                summary: _power == null
                    ? 'Не изменять'
                    : (_power! ? 'Включить свет' : 'Выключить свет'),
                enabled: _power != null,
                switchKey: const Key('toggle-power'),
                onToggle: _saving
                    ? null
                    : (enabled) {
                        setState(() {
                          _power = enabled ? (_power ?? true) : null;
                          _formError = null;
                        });
                      },
                child: Row(
                  children: [
                    Expanded(
                      child: _OptionTile(
                        key: const Key('power-on-option'),
                        label: 'Включить',
                        icon: Icons.lightbulb_rounded,
                        selected: _power == true,
                        onTap: _saving
                            ? null
                            : () => setState(() {
                                _power = true;
                                _formError = null;
                              }),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: _OptionTile(
                        key: const Key('power-off-option'),
                        label: 'Выключить',
                        icon: Icons.lightbulb_outline_rounded,
                        selected: _power == false,
                        onTap: _saving
                            ? null
                            : () => setState(() {
                                _power = false;
                                _formError = null;
                              }),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _OptionalSection(
                title: 'Яркость',
                icon: Icons.brightness_6_rounded,
                summary: _brightness == null
                    ? 'Не изменять'
                    : 'Установить ${_brightnessDraft.round()}%',
                enabled: _brightness != null,
                switchKey: const Key('toggle-brightness'),
                onToggle: _saving
                    ? null
                    : (enabled) {
                        setState(() {
                          _brightness = enabled
                              ? (_brightness ?? _brightnessDraft.round())
                              : null;
                          _formError = null;
                        });
                      },
                child: _EditorSlider(
                  sliderKey: const Key('editor-brightness-slider'),
                  value: _brightnessDraft,
                  onChanged: _saving
                      ? null
                      : (value) {
                          setState(() {
                            _brightnessDraft = value;
                            _brightness = value.round();
                          });
                        },
                ),
              ),
              const SizedBox(height: 10),
              _OptionalSection(
                title: 'Режим',
                icon: Icons.auto_awesome_rounded,
                summary: _mode == null
                    ? 'Не изменять'
                    : effectFor(_modeDraft).title,
                enabled: _mode != null,
                switchKey: const Key('toggle-mode'),
                onToggle: _saving
                    ? null
                    : (enabled) {
                        setState(() {
                          _mode = enabled ? _modeDraft : null;
                          _formError = null;
                        });
                      },
                child: _DropdownShell(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      key: const Key('editor-mode-dropdown'),
                      value: _modeDraft,
                      isExpanded: true,
                      dropdownColor: AppColors.surfaceHigher,
                      borderRadius: BorderRadius.circular(16),
                      icon: const Icon(Icons.expand_more_rounded),
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                      items: [
                        for (final effect in kEffects)
                          DropdownMenuItem<String>(
                            value: effect.id,
                            child: Row(
                              children: [
                                Icon(
                                  effect.icon,
                                  size: 18,
                                  color: _draftPalette.lightColor,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    effect.title,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (value == null) return;
                              setState(() {
                                _modeDraft = value;
                                _mode = value;
                                _formError = null;
                              });
                            },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _OptionalSection(
                title: 'Цвет · палитра',
                icon: Icons.palette_rounded,
                summary: _palette == null
                    ? 'Не изменять'
                    : (_paletteDraft == kCustomPaletteId
                          ? 'Свой цвет ${colorToHex(_colorDraft)}'
                          : paletteFor(_paletteDraft).title),
                enabled: _palette != null,
                switchKey: const Key('toggle-palette'),
                onToggle: _saving
                    ? null
                    : (enabled) {
                        setState(() {
                          _palette = enabled ? _paletteDraft : null;
                          _formError = null;
                        });
                      },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DropdownShell(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          key: const Key('editor-palette-dropdown'),
                          value: _paletteDraft,
                          isExpanded: true,
                          dropdownColor: AppColors.surfaceHigher,
                          borderRadius: BorderRadius.circular(16),
                          icon: const Icon(Icons.expand_more_rounded),
                          style: const TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                          items: [
                            for (final palette in [
                              ...kPalettes,
                              customPaletteForRgb(_colorDraft),
                              customGradientPalette(
                                id: kCustom2PaletteId,
                                color1: _colorDraft,
                                color2: _gradientColorDraft2,
                                color3: _gradientColorDraft3,
                                positions: _positionsDraft,
                              ),
                              customGradientPalette(
                                id: kCustom3PaletteId,
                                color1: _colorDraft,
                                color2: _gradientColorDraft2,
                                color3: _gradientColorDraft3,
                                positions: _positionsDraft,
                              ),
                            ])
                              DropdownMenuItem<String>(
                                value: palette.id,
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 16,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(6),
                                        gradient: paletteGradient(palette),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        palette.title,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: _saving
                              ? null
                              : (value) {
                                  if (value == null) return;
                                  setState(() {
                                    _paletteDraft = value;
                                    _palette = value;
                                    _formError = null;
                                  });
                                },
                        ),
                      ),
                    ),
                    if (_paletteDraft == kCustomPaletteId) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: const Key('editor-pick-color'),
                        onPressed: _saving ? null : _pickColor,
                        icon: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: paletteGradient(
                              customPaletteForRgb(_colorDraft),
                            ),
                            border: Border.all(color: Colors.white38),
                          ),
                        ),
                        label: Text('Выбрать цвет ${colorToHex(_colorDraft)}'),
                      ),
                    ],
                    if (_paletteDraft == kCustom2PaletteId ||
                        _paletteDraft == kCustom3PaletteId) ...[
                      const SizedBox(height: 10),
                      Container(
                        key: const Key('editor-gradient-info'),
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 58,
                              height: 30,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                                gradient: paletteGradient(_draftPalette),
                                border: Border.all(color: Colors.white24),
                              ),
                            ),
                            const SizedBox(width: 9),
                            const Expanded(
                              child: Text(
                                'Команда включит сохранённый градиент. Цвета и расположение меняются в палитре на главном экране.',
                                style: TextStyle(
                                  color: AppColors.textSecondary,
                                  fontSize: 10.9,
                                  height: 1.33,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              _OptionalSection(
                title: 'Скорость анимации',
                icon: Icons.speed_rounded,
                summary: _speed == null
                    ? 'Не изменять'
                    : 'Установить ${_speedDraft.round()}%',
                enabled: _speed != null,
                switchKey: const Key('toggle-speed'),
                onToggle: _saving
                    ? null
                    : (enabled) {
                        setState(() {
                          _speed = enabled
                              ? (_speed ?? _speedDraft.round())
                              : null;
                          _formError = null;
                        });
                      },
                child: _EditorSlider(
                  sliderKey: const Key('editor-speed-slider'),
                  value: _speedDraft,
                  onChanged: _saving
                      ? null
                      : (value) {
                          setState(() {
                            _speedDraft = value;
                            _speed = value.round();
                          });
                        },
                ),
              ),
              const SizedBox(height: 12),
              if (_editing) ...[
                const SizedBox(height: 22),
                Center(
                  child: TextButton.icon(
                    key: const Key('editor-delete'),
                    onPressed: _saving ? null : _delete,
                    style: TextButton.styleFrom(foregroundColor: AppColors.red),
                    icon: const Icon(Icons.delete_outline_rounded, size: 19),
                    label: const Text('Удалить команду'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          decoration: BoxDecoration(
            color: AppColors.background.withValues(alpha: 0.96),
            border: Border(
              top: BorderSide(color: AppColors.outline.withValues(alpha: 0.55)),
            ),
          ),
          child: FilledButton.icon(
            key: const Key('editor-save'),
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded, size: 21),
            label: Text(
              _saving
                  ? 'Сохраняем…'
                  : (_editing ? 'Сохранить изменения' : 'Создать команду'),
            ),
          ),
        ),
      ),
    );
  }
}

class _FormError extends StatelessWidget {
  const _FormError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.30)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              size: 18,
              color: AppColors.red,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.red,
                fontSize: 12.5,
                height: 1.38,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeCard extends StatelessWidget {
  const _TimeCard({
    required this.minute,
    required this.enabled,
    required this.onTap,
  });

  final int minute;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        key: const Key('editor-time'),
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 15, 16, 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: AppColors.outlineBright.withValues(alpha: 0.75),
            ),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.surfaceHigher.withValues(alpha: 0.82),
                AppColors.surfaceHigh.withValues(alpha: 0.92),
              ],
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ВРЕМЯ КОМАНДЫ',
                      style: TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 10.2,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.6,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      formatMinutes(minute),
                      style: const TextStyle(
                        color: AppColors.moon,
                        fontSize: 40,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -1.2,
                        height: 1.08,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.moon.withValues(alpha: 0.11),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.schedule_rounded,
                      color: AppColors.moon,
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'Изменить',
                    style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 11.4,
                      fontWeight: FontWeight.w500,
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

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.summary});

  final String summary;

  @override
  Widget build(BuildContext context) {
    final empty = summary.isEmpty;
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.65)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              empty ? Icons.info_outline_rounded : Icons.bolt_rounded,
              size: 18,
              color: empty ? AppColors.textMuted : AppColors.moon,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              empty
                  ? 'Пока ничего не выбрано. Включите хотя бы один переключатель ниже.'
                  : 'Команда сделает: $summary',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: empty ? AppColors.textMuted : AppColors.textSecondary,
                fontSize: 12.2,
                height: 1.38,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OptionalSection extends StatelessWidget {
  const _OptionalSection({
    required this.title,
    required this.icon,
    required this.summary,
    required this.enabled,
    required this.switchKey,
    required this.onToggle,
    this.child,
  });

  final String title;
  final IconData icon;
  final String summary;
  final bool enabled;
  final Key switchKey;
  final ValueChanged<bool>? onToggle;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final disabled = !enabled;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: enabled
              ? AppColors.moon.withValues(alpha: 0.30)
              : AppColors.outline.withValues(alpha: 0.82),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: enabled
                        ? AppColors.moon.withValues(alpha: 0.12)
                        : AppColors.surfaceHigher.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    icon,
                    size: 19,
                    color: enabled ? AppColors.moon : AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontSize: 15),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        summary,
                        style: TextStyle(
                          color: disabled
                              ? AppColors.textMuted
                              : AppColors.moon,
                          fontSize: 11.7,
                          fontWeight: disabled
                              ? FontWeight.w400
                              : FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(key: switchKey, value: enabled, onChanged: onToggle),
              ],
            ),
          ),
          if (enabled && child != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: child!,
            ),
        ],
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected
          ? AppColors.moon.withValues(alpha: 0.14)
          : AppColors.surface.withValues(alpha: 0.8),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.moon : AppColors.outline,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? AppColors.moon : AppColors.textSecondary,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                    fontSize: 13.2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DropdownShell extends StatelessWidget {
  const _DropdownShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.outline),
      ),
      child: child,
    );
  }
}

class _EditorSlider extends StatelessWidget {
  const _EditorSlider({
    required this.sliderKey,
    required this.value,
    required this.onChanged,
  });

  final Key sliderKey;
  final double value;
  final ValueChanged<double>? onChanged;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(1.0, 100.0).toDouble();
    return Row(
      children: [
        Expanded(
          child: Slider(
            key: sliderKey,
            value: v,
            min: 1,
            max: 100,
            divisions: 99,
            onChanged: onChanged,
          ),
        ),
        const SizedBox(width: 4),
        Container(
          width: 52,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.82),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColors.outline),
          ),
          child: Text(
            '${v.round()}%',
            style: const TextStyle(
              color: AppColors.moon,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
