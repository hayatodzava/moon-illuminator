import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../controller.dart';
import '../models.dart';
import '../moon_catalog.dart';
import 'command_editor_screen.dart';

/// Расписание: вертикальная шкала 00:00–23:59 и немодальное мини-меню снизу.
/// Панель снизу — обычный элемент Stack, без modal barrier: шкала остаётся
/// доступной для прокрутки и нажатий, пока меню открыто.
class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key, required this.controller});

  final MoonController controller;

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  static const double pxPerMinute = 7.0;
  static const double topPad = 28.0;
  static const double _maxPanelFraction = 0.36;

  final ScrollController _scrollController = ScrollController();
  int? _selectedMinute;
  bool _initialScrollDone = false;

  MoonController get _controller => widget.controller;

  double get _timelineHeight => topPad * 2 + 1440 * pxPerMinute;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToInitialTime();
    });
  }

  void _scrollToInitialTime() {
    if (_initialScrollDone || !_scrollController.hasClients) return;
    _initialScrollDone = true;
    final statusMinute = _controller.status?.currentMinuteOfDay;
    final phone = DateTime.now();
    final minute = statusMinute ?? (phone.hour * 60 + phone.minute);
    final viewport = _scrollController.position.viewportDimension;
    final target = (topPad + minute * pxPerMinute - viewport * 0.31)
        .clamp(0.0, _scrollController.position.maxScrollExtent)
        .toDouble();
    _scrollController.jumpTo(target);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _selectMinute(int minute) {
    final clamped = minute.clamp(0, 1439);
    setState(() => _selectedMinute = clamped);
  }

  void _closePanel() {
    setState(() => _selectedMinute = null);
  }

  Future<void> _openEditor({int? minute, ScheduleCommand? command}) async {
    if (!_controller.isOnline || _controller.scheduleBusy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CommandEditorScreen(
          controller: _controller,
          initialMinute: command?.minuteOfDay ?? minute ?? 9 * 60,
          command: command,
        ),
      ),
    );
  }

  List<ScheduleCommand> _commandsAt(int minute) {
    return _controller.commands
        .where((command) => command.minuteOfDay == minute)
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final status = _controller.status;
        final online = _controller.isOnline;
        final selected = _selectedMinute;
        final screenHeight = MediaQuery.sizeOf(context).height;
        final panelMaxHeight = screenHeight * _maxPanelFraction;
        return Scaffold(
          backgroundColor: AppColors.background,
          body: NightBackground(
            child: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 6, 16, 0),
                    child: Row(
                      children: [
                        IconButton(
                          key: const Key('schedule-back'),
                          tooltip: 'Назад',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Расписание',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                status != null && status.timeSynced
                                    ? 'Сейчас ${status.clockLabel} · ${status.dateLabel} · ${status.timezone}'
                                    : 'Время светильника ещё не синхронизировано',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(fontSize: 11.5),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        _CountBadge(count: _controller.commands.length),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.touch_app_rounded,
                            size: 16,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'Нажмите на время на шкале — снизу откроется меню этого часа. Оно не блокирует шкалу: можно листать и сразу выбирать другое время.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.textMuted,
                                  fontSize: 11.6,
                                  height: 1.36,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (status != null && !online)
                    _OfflineStrip(controller: _controller),
                  if (_controller.actionError != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                      child: _InlineError(message: _controller.actionError!),
                    ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final bottomInset = selected == null
                            ? 28.0
                            : panelMaxHeight + 34.0;
                        return Stack(
                          children: [
                            Positioned.fill(
                              child: SingleChildScrollView(
                                key: const Key('timeline-scroll'),
                                controller: _scrollController,
                                physics: const ClampingScrollPhysics(),
                                padding: EdgeInsets.only(bottom: bottomInset),
                                child: GestureDetector(
                                  key: const Key('schedule-timeline'),
                                  behavior: HitTestBehavior.opaque,
                                  onTapDown: (details) {
                                    final minute =
                                        ((details.localPosition.dy - topPad) /
                                                pxPerMinute)
                                            .floor()
                                            .clamp(0, 1439)
                                            .toInt();
                                    _selectMinute(minute);
                                  },
                                  child: SizedBox(
                                    width: constraints.maxWidth,
                                    height: _timelineHeight,
                                    child: CustomPaint(
                                      painter: _TimelinePainter(
                                        commands: _controller.commands,
                                        selectedMinute: selected,
                                        nowMinute: status?.currentMinuteOfDay,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (selected != null)
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 10,
                                child: _MinutePanel(
                                  key: const Key('minute-panel'),
                                  minute: selected,
                                  commands: _commandsAt(selected),
                                  canEdit: online && !_controller.scheduleBusy,
                                  online: online,
                                  busy: _controller.scheduleBusy,
                                  maxHeight: panelMaxHeight,
                                  defaultPaletteId: status?.palette,
                                  onClose: _closePanel,
                                  onAdd: () => _openEditor(minute: selected),
                                  onEdit: (command) => _openEditor(
                                    minute: selected,
                                    command: command,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.bolt_rounded, size: 15, color: AppColors.moon),
          const SizedBox(width: 4),
          Text(
            '$count / $kMaxCommands',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _OfflineStrip extends StatelessWidget {
  const _OfflineStrip({required this.controller});

  final MoonController controller;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, size: 17, color: AppColors.red),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Нет связи с лампой. Расписание можно просматривать, но не менять.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: AppColors.red, fontSize: 11.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.red.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.red.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 1),
            child: Icon(
              Icons.error_outline_rounded,
              size: 17,
              color: AppColors.red,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppColors.red,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MinutePanel extends StatelessWidget {
  const _MinutePanel({
    super.key,
    required this.minute,
    required this.commands,
    required this.canEdit,
    required this.online,
    required this.busy,
    required this.maxHeight,
    required this.defaultPaletteId,
    required this.onClose,
    required this.onAdd,
    required this.onEdit,
  });

  final int minute;
  final List<ScheduleCommand> commands;
  final bool canEdit;
  final bool online;
  final bool busy;
  final double maxHeight;
  final String? defaultPaletteId;
  final VoidCallback onClose;
  final VoidCallback onAdd;
  final ValueChanged<ScheduleCommand> onEdit;

  String get _countLabel {
    if (commands.isEmpty) return 'На это время команд пока нет';
    final n = commands.length;
    final word = n == 1 ? 'команда' : (n >= 2 && n <= 4 ? 'команды' : 'команд');
    return '$n $word на это время';
  }

  @override
  Widget build(BuildContext context) {
    // Focus(canRequestFocus:false, descendantsAreFocusable:false) не даёт
    // мини-меню перехватить фокус у шкалы/полей ввода при открытии.
    return Focus(
      canRequestFocus: false,
      descendantsAreFocusable: false,
      child: Material(
        color: AppColors.surfaceHigh,
        elevation: 18,
        shadowColor: Colors.black.withValues(alpha: 0.55),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(26),
          side: BorderSide(
            color: AppColors.outlineBright.withValues(alpha: 0.85),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 13),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            AppColors.moon.withValues(alpha: 0.23),
                            AppColors.moon.withValues(alpha: 0.08),
                          ],
                        ),
                        border: Border.all(
                          color: AppColors.moon.withValues(alpha: 0.25),
                        ),
                      ),
                      child: const Icon(
                        Icons.schedule_rounded,
                        color: AppColors.moon,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatMinutes(minute),
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  fontSize: 24,
                                  letterSpacing: -0.3,
                                  height: 1.1,
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _countLabel,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(fontSize: 11.7),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      key: const Key('close-minute-panel'),
                      tooltip: 'Скрыть меню времени',
                      onPressed: onClose,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close_rounded, size: 21),
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
                if (commands.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(2, 13, 4, 12),
                    child: Text(
                      'Добавьте команду — например, включить тёплое дыхание луны или сменить палитру. Всё, что не выбрано в команде, останется без изменений.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 12,
                        height: 1.42,
                      ),
                    ),
                  )
                else ...[
                  const SizedBox(height: 11),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(right: 3),
                      child: Column(
                        children: [
                          for (var i = 0; i < commands.length; i++) ...[
                            _CommandCard(
                              command: commands[i],
                              defaultPaletteId: defaultPaletteId,
                              enabled: canEdit,
                              onTap: () => onEdit(commands[i]),
                            ),
                            if (i != commands.length - 1)
                              const SizedBox(height: 8),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 11),
                if (!online)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7, left: 2),
                    child: Text(
                      'Нет связи — команды сейчас можно только просматривать.',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.red, fontSize: 11.4),
                    ),
                  ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    key: const Key('add-command'),
                    onPressed: canEdit ? onAdd : null,
                    icon: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.add_rounded, size: 21),
                    label: Text(busy ? 'Сохраняем…' : 'Добавить команду'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommandCard extends StatelessWidget {
  const _CommandCard({
    required this.command,
    required this.defaultPaletteId,
    required this.enabled,
    required this.onTap,
  });

  final ScheduleCommand command;
  final String? defaultPaletteId;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = paletteFor(command.palette ?? defaultPaletteId);
    final effect = effectFor(command.mode);
    return Opacity(
      opacity: command.enabled ? 1 : 0.58,
      child: Material(
        color: AppColors.surface.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          key: Key('edit-command-${command.id}'),
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(17),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(17),
              border: Border.all(color: AppColors.outline),
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    gradient: paletteGradient(palette),
                  ),
                  child: Icon(
                    command.mode != null
                        ? effect.icon
                        : Icons.auto_awesome_rounded,
                    size: 19,
                    color: Colors.white,
                    shadows: const [
                      Shadow(color: Color(0x99000000), blurRadius: 5),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        command.summaryLabel,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 12.9,
                          fontWeight: FontWeight.w600,
                          height: 1.33,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        command.enabled
                            ? command.daysLabel
                            : '${command.daysLabel} · выключена',
                        style: TextStyle(
                          color: command.enabled
                              ? AppColors.textMuted
                              : AppColors.warning,
                          fontSize: 11.1,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 5),
                Icon(
                  enabled ? Icons.edit_rounded : Icons.lock_outline_rounded,
                  size: 17,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TimelinePainter extends CustomPainter {
  const _TimelinePainter({
    required this.commands,
    required this.selectedMinute,
    required this.nowMinute,
  });

  final List<ScheduleCommand> commands;
  final int? selectedMinute;
  final int? nowMinute;

  static const double _px = _ScheduleScreenState.pxPerMinute;
  static const double _top = _ScheduleScreenState.topPad;
  static const double _railX = 67.0;
  static const double _labelRight = 57.0;

  double _y(int minute) => _top + minute * _px;

  @override
  void paint(Canvas canvas, Size size) {
    final labelStyle = TextStyle(
      fontFamily: 'MoonSans',
      color: AppColors.textMuted.withValues(alpha: 0.93),
      fontSize: 12,
      fontWeight: FontWeight.w500,
      fontFeatures: const [FontFeature.tabularFigures()],
      letterSpacing: 0.1,
    );
    final railRect = Rect.fromLTRB(
      _railX - 0.75,
      _y(0),
      _railX + 0.75,
      _y(1439),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(railRect, const Radius.circular(2)),
      Paint()..color = AppColors.outline.withValues(alpha: 0.9),
    );

    // Деления по минутам и более заметные линии часов.
    final minuteTick = Paint()
      ..color = AppColors.outline.withValues(alpha: 0.40)
      ..strokeWidth = 1;
    final fiveMinuteTick = Paint()
      ..color = AppColors.outlineBright.withValues(alpha: 0.66)
      ..strokeWidth = 1;
    final hourTick = Paint()
      ..color = AppColors.outlineBright.withValues(alpha: 0.75)
      ..strokeWidth = 1.15;
    final hourGrid = Paint()
      ..color = AppColors.outline.withValues(alpha: 0.34)
      ..strokeWidth = 1;
    for (var minute = 0; minute < 1440; minute++) {
      final y = _y(minute);
      if (minute % 60 == 0) {
        canvas.drawLine(
          Offset(_railX - 5, y),
          Offset(size.width - 10, y),
          hourGrid,
        );
        canvas.drawLine(Offset(_railX - 7, y), Offset(_railX + 7, y), hourTick);
      } else if (minute % 15 == 0) {
        canvas.drawLine(
          Offset(_railX - 4.5, y),
          Offset(_railX + 4.5, y),
          fiveMinuteTick,
        );
      } else if (minute % 5 == 0) {
        canvas.drawLine(
          Offset(_railX - 3, y),
          Offset(_railX + 3, y),
          fiveMinuteTick,
        );
      } else {
        canvas.drawLine(
          Offset(_railX - 1.4, y),
          Offset(_railX + 0.4, y),
          minuteTick,
        );
      }
    }

    for (var hour = 0; hour < 24; hour++) {
      _paintText(
        canvas,
        '${hour.toString().padLeft(2, '0')}:00',
        Offset(_labelRight, _y(hour * 60)),
        labelStyle,
        alignRight: true,
        centerVertically: true,
      );
    }
    _paintText(
      canvas,
      '23:59',
      Offset(_labelRight, _y(1439)),
      labelStyle.copyWith(fontSize: 10.8, color: AppColors.textMuted),
      alignRight: true,
      centerVertically: true,
    );

    if (selectedMinute != null) {
      final y = _y(selectedMinute!);
      final band = RRect.fromRectAndRadius(
        Rect.fromLTRB(_railX + 17, y - 14, size.width - 9, y + 14),
        const Radius.circular(12),
      );
      canvas.drawRRect(
        band,
        Paint()..color = AppColors.moon.withValues(alpha: 0.095),
      );
      canvas.drawRRect(
        band,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.moon.withValues(alpha: 0.34),
      );
      canvas.drawCircle(
        Offset(_railX, y),
        9.5,
        Paint()
          ..color = AppColors.moon.withValues(alpha: 0.20)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawCircle(
        Offset(_railX, y),
        5.4,
        Paint()..color = AppColors.moon,
      );
    }

    // Маркеры существующих команд: один узел на минуту с числом команд.
    var index = 0;
    while (index < commands.length) {
      final minute = commands[index].minuteOfDay;
      var end = index + 1;
      while (end < commands.length && commands[end].minuteOfDay == minute) {
        end++;
      }
      final group = commands.sublist(index, end);
      final firstEnabled = group.where((command) => command.enabled).toList();
      final color = firstEnabled.isEmpty
          ? AppColors.textMuted
          : paletteFor(firstEnabled.first.palette).lightColor;
      final point = Offset(_railX, _y(minute));
      canvas.drawCircle(point, 8.3, Paint()..color = AppColors.surface);
      canvas.drawCircle(
        point,
        8.3,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = color.withValues(alpha: firstEnabled.isEmpty ? 0.62 : 0.95),
      );
      canvas.drawCircle(point, 4.4, Paint()..color = color);
      if (group.length > 1) {
        final badgeCenter = point.translate(11, -9);
        canvas.drawCircle(
          badgeCenter,
          7.3,
          Paint()..color = AppColors.surfaceHigher,
        );
        canvas.drawCircle(
          badgeCenter,
          7.3,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = AppColors.outlineBright,
        );
        _paintText(
          canvas,
          '${group.length}',
          badgeCenter,
          const TextStyle(
            fontFamily: 'MoonSans',
            color: AppColors.textPrimary,
            fontSize: 9.3,
            fontWeight: FontWeight.w700,
            height: 1.0,
          ),
          centerHorizontally: true,
          centerVertically: true,
        );
      }
      index = end;
    }

    if (nowMinute != null) {
      final y = _y(nowMinute!);
      final paint = Paint()
        ..color = AppColors.accent.withValues(alpha: 0.72)
        ..strokeWidth = 1.2;
      var x = _railX + 12;
      while (x < size.width - 12) {
        canvas.drawLine(
          Offset(x, y),
          Offset((x + 5).clamp(x, size.width - 10).toDouble(), y),
          paint,
        );
        x += 10;
      }
      canvas.drawCircle(
        Offset(_railX, y),
        3.0,
        Paint()..color = AppColors.accent.withValues(alpha: 0.95),
      );
      _paintText(
        canvas,
        'сейчас',
        Offset(size.width - 13, y - 13),
        const TextStyle(
          fontFamily: 'MoonSans',
          color: AppColors.accent,
          fontSize: 10.2,
          fontWeight: FontWeight.w600,
          height: 1.0,
        ),
        alignRight: true,
        centerVertically: true,
      );
    }
  }

  void _paintText(
    Canvas canvas,
    String text,
    Offset anchor,
    TextStyle style, {
    bool alignRight = false,
    bool centerHorizontally = false,
    bool centerVertically = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      maxLines: 1,
    )..layout();
    var offset = anchor;
    if (alignRight) {
      offset = offset.translate(-painter.width, 0);
    } else if (centerHorizontally) {
      offset = offset.translate(-painter.width / 2, 0);
    }
    if (centerVertically) {
      offset = offset.translate(0, -painter.height / 2);
    }
    painter.paint(canvas, offset);
  }

  @override
  bool shouldRepaint(covariant _TimelinePainter oldDelegate) {
    return !identical(oldDelegate.commands, commands) ||
        oldDelegate.selectedMinute != selectedMinute ||
        oldDelegate.nowMinute != nowMinute;
  }
}
