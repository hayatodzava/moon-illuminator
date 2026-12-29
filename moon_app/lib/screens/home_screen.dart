import 'dart:async';

import 'package:flutter/material.dart';

import '../app_theme.dart';
import '../controller.dart';
import '../device_finder.dart';
import '../models.dart';
import '../moon_catalog.dart';
import '../updater.dart';
import '../widgets/color_picker_dialog.dart';
import '../widgets/gradient_editor_dialog.dart';
import '../widgets/moon_visual.dart';
import 'schedule_screen.dart';
import 'updates_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.updates,
  });

  final MoonController controller;
  final UpdateManager updates;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  double? _pendingBrightness;
  double? _pendingSpeed;
  double? _pendingCurrentLimit;
  int _brightnessRequest = 0;
  int _speedRequest = 0;
  int _currentLimitRequest = 0;

  MoonController get _controller => widget.controller;

  void _onBrightnessChanging(double value) {
    setState(() => _pendingBrightness = value);
  }

  Future<void> _commitBrightness(double value) async {
    final request = ++_brightnessRequest;
    final ok = await _controller.setBrightness(value.round());
    if (!mounted || request != _brightnessRequest) return;
    setState(() => _pendingBrightness = null);
    if (!ok) _showActionError();
  }

  void _onSpeedChanging(double value) {
    setState(() => _pendingSpeed = value);
  }

  Future<void> _commitSpeed(double value) async {
    final request = ++_speedRequest;
    final ok = await _controller.setSpeed(value.round());
    if (!mounted || request != _speedRequest) return;
    setState(() => _pendingSpeed = null);
    if (!ok) _showActionError();
  }

  void _onCurrentLimitChanging(double value) {
    setState(() => _pendingCurrentLimit = value);
  }

  Future<void> _commitCurrentLimit(double value) async {
    final request = ++_currentLimitRequest;
    final ok = await _controller.setCurrentLimit(value.round());
    if (!mounted || request != _currentLimitRequest) return;
    setState(() => _pendingCurrentLimit = null);
    if (!ok) _showActionError();
  }

  Future<void> _pickCustomColor(DeviceStatus status) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final chosen = await showMoonColorPicker(
      context,
      initialColor: status.customColor,
    );
    if (!mounted || chosen == null) return;
    final ok = await _controller.setCustomColor(chosen);
    if (!mounted) return;
    if (!ok) _showActionError();
  }

  Future<void> _pickCustomGradient(
    DeviceStatus status,
    String paletteId,
  ) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final triple = paletteId == kCustom3PaletteId;
    final result = await showMoonGradientEditor(
      context,
      paletteId: paletteId,
      colors: [
        status.customColor,
        status.gradientColor2,
        if (triple) status.gradientColor3,
      ],
      positions: status.gradientPositions,
    );
    if (!mounted || result == null) return;
    final ok = await _controller.setCustomGradient(
      palette: paletteId,
      colors: result.colors,
      positions: result.positions,
    );
    if (!mounted) return;
    if (!ok) _showActionError();
  }

  Future<void> _setClockClockwise(bool clockwise) async {
    final ok = await _controller.setClockClockwise(clockwise);
    if (!mounted) return;
    if (!ok) _showActionError();
  }

  void _showActionError() {
    final message = _controller.actionError;
    if (!mounted || message == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openDeviceSheet() {
    return showDeviceSheet(context, _controller);
  }

  Future<void> _openSchedule() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ScheduleScreen(controller: _controller),
      ),
    );
  }

  Future<void> _openUpdates() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            UpdatesScreen(device: _controller, updates: widget.updates),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_controller, widget.updates]),
      builder: (context, _) {
        final status = _controller.status;
        final online = _controller.isOnline;
        final activePalette = status == null
            ? kPalettes.first
            : status.activePalette;
        return NightBackground(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            body: SafeArea(
              bottom: false,
              child: RefreshIndicator(
                onRefresh: () async {
                  await _controller.refresh();
                },
                color: AppColors.moon,
                backgroundColor: AppColors.surfaceHigh,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Header(
                        controller: _controller,
                        hasUpdate: widget.updates.hasAnyUpdate,
                        onOpenUpdates: _openUpdates,
                        onOpenDevice: _openDeviceSheet,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              status == null
                                  ? 'Подключаемся к вашей луне'
                                  : 'Свет под ваше настроение',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.textSecondary,
                                    letterSpacing: 0.15,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            key: const Key('open-schedule'),
                            onPressed: online && status != null
                                ? _openSchedule
                                : null,
                            icon: const Icon(
                              Icons.calendar_month_rounded,
                              size: 18,
                            ),
                            label: const Text('Расписание'),
                          ),
                        ],
                      ),
                      if (_controller.actionError != null) ...[
                        const SizedBox(height: 14),
                        _NoticeBanner(
                          color: AppColors.red,
                          icon: Icons.error_outline_rounded,
                          title: 'Не получилось',
                          message: _controller.actionError!,
                          onClose: _controller.clearActionError,
                        ),
                      ],
                      if (status == null)
                        _EmptyState(controller: _controller)
                      else ...[
                        const SizedBox(height: 2),
                        _MoonAndStatus(status: status),
                        if (!online) ...[
                          const SizedBox(height: 14),
                          _NoticeBanner(
                            color: AppColors.red,
                            icon: Icons.wifi_off_rounded,
                            title: 'Связь с Луной потеряна',
                            message:
                                _controller.lastError ??
                                'Проверьте, что телефон в той же Wi-Fi сети.',
                            actionLabel: 'Подключение',
                            onAction: _openDeviceSheet,
                          ),
                        ],
                        if (status.portalActive) ...[
                          const SizedBox(height: 14),
                          _NoticeBanner(
                            color: AppColors.accent,
                            icon: Icons.wifi_tethering_rounded,
                            title: 'Луна ждёт данные вашей Wi-Fi',
                            message:
                                'Подключитесь к точке ${status.apSsid.isEmpty ? 'MoonLamp-Setup' : status.apSsid} и откройте http://192.168.4.1. Укажите домашнюю сеть 2,4 ГГц и пароль — лампа запомнит их и сама перейдёт в домашнюю сеть.',
                          ),
                        ],
                        const SizedBox(height: 8),
                        AnimatedOpacity(
                          duration: const Duration(milliseconds: 180),
                          opacity: online ? 1 : 0.55,
                          child: IgnorePointer(
                            ignoring: !online,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _PowerAndBrightnessCard(
                                  status: status,
                                  brightnessOverride: _pendingBrightness,
                                  online: online,
                                  onPower: () {
                                    unawaited(_controller.togglePower());
                                  },
                                  onBrightnessChanging: _onBrightnessChanging,
                                  onBrightnessCommit: (value) {
                                    unawaited(_commitBrightness(value));
                                  },
                                ),
                                const SizedBox(height: 26),
                                _SectionTitle(
                                  title: 'Анимация',
                                  subtitle: effectFor(status.mode).description,
                                  trailing: '${kEffects.length} режимов',
                                ),
                                const SizedBox(height: 12),
                                _EffectGrid(
                                  selectedId: status.mode,
                                  palette: activePalette,
                                  onSelected: (effect) {
                                    if (!online) return;
                                    unawaited(_controller.setMode(effect.id));
                                  },
                                ),
                                const SizedBox(height: 26),
                                _SectionTitle(
                                  title: 'Палитра',
                                  subtitle:
                                      'Цвета для «${effectFor(status.mode).title}»',
                                  trailing: activePalette.title,
                                ),
                                const SizedBox(height: 12),
                                _PaletteStrip(
                                  selectedId: status.palette,
                                  customColor: status.customColor,
                                  gradientColor2: status.gradientColor2,
                                  gradientColor3: status.gradientColor3,
                                  gradientPositions: status.gradientPositions,
                                  onCustomTap: () {
                                    if (!online) return;
                                    unawaited(_pickCustomColor(status));
                                  },
                                  onGradientTap: (paletteId) {
                                    if (!online) return;
                                    unawaited(
                                      _pickCustomGradient(status, paletteId),
                                    );
                                  },
                                  onSelected: (palette) {
                                    if (!online) return;
                                    unawaited(
                                      _controller.setPalette(palette.id),
                                    );
                                  },
                                ),
                                const SizedBox(height: 22),
                                if (status.mode == 'clock') ...[
                                  _ClockDirectionCard(
                                    clockwise: status.clockClockwise,
                                    onChanged: (value) {
                                      if (!online) return;
                                      unawaited(_setClockClockwise(value));
                                    },
                                  ),
                                  const SizedBox(height: 14),
                                ],
                                _SpeedCard(
                                  status: status,
                                  speedOverride: _pendingSpeed,
                                  onChanging: _onSpeedChanging,
                                  onCommit: (value) {
                                    unawaited(_commitSpeed(value));
                                  },
                                ),
                                const SizedBox(height: 14),
                                _CurrentLimitCard(
                                  status: status,
                                  limitOverride: _pendingCurrentLimit,
                                  onChanging: _onCurrentLimitChanging,
                                  onCommit: (value) {
                                    unawaited(_commitCurrentLimit(value));
                                  },
                                ),
                                const SizedBox(height: 24),
                                _Footer(status: status),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.controller,
    required this.hasUpdate,
    required this.onOpenUpdates,
    required this.onOpenDevice,
  });

  final MoonController controller;
  final bool hasUpdate;
  final VoidCallback onOpenUpdates;
  final VoidCallback onOpenDevice;

  @override
  Widget build(BuildContext context) {
    final status = controller.status;
    final online = controller.isOnline;
    final reconnecting = controller.isReconnecting;
    final portal = status?.portalActive ?? false;
    final pillColor = portal
        ? AppColors.accent
        : online
        ? (reconnecting ? AppColors.warning : AppColors.green)
        : AppColors.red;
    final pillText =
        controller.phase == ConnectionPhase.connecting ||
            controller.phase == ConnectionPhase.starting
        ? 'Подключение…'
        : portal
        ? 'Настройка'
        : online
        ? (reconnecting ? 'Проверяем связь…' : 'В сети')
        : 'Нет связи';
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFF4CE), AppColors.moonDeep],
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.moon.withValues(alpha: 0.25),
                blurRadius: 20,
                spreadRadius: 1,
              ),
            ],
          ),
          child: const Icon(
            Icons.nightlight_round,
            color: AppColors.onMoon,
            size: 23,
          ),
        ),
        const SizedBox(width: 12),
        const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ЛУНА',
              style: TextStyle(
                color: AppColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                letterSpacing: 4.2,
                height: 1.1,
              ),
            ),
            SizedBox(height: 3),
            Text(
              'СВЕТИЛЬНИК',
              style: TextStyle(
                color: AppColors.textMuted,
                fontSize: 9.3,
                fontWeight: FontWeight.w600,
                letterSpacing: 2.5,
                height: 1.1,
              ),
            ),
          ],
        ),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: Material(
              color: pillColor.withValues(alpha: 0.11),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(99),
                side: BorderSide(color: pillColor.withValues(alpha: 0.25)),
              ),
              child: InkWell(
                key: const Key('connection-pill'),
                onTap: onOpenDevice,
                borderRadius: BorderRadius.circular(99),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: pillColor,
                          boxShadow: [
                            BoxShadow(
                              color: pillColor.withValues(alpha: 0.55),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            pillText,
                            maxLines: 1,
                            style: TextStyle(
                              color: pillColor,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              key: const Key('open-updates'),
              tooltip: 'Обновления',
              onPressed: onOpenUpdates,
              icon: const Icon(Icons.cloud_download_outlined, size: 22),
            ),
            if (hasUpdate)
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppColors.warning,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.background, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
        IconButton(
          key: const Key('open-device-sheet'),
          tooltip: 'Подключение к лампе',
          onPressed: onOpenDevice,
          icon: const Icon(Icons.tune_rounded, size: 22),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.controller});

  final MoonController controller;

  @override
  Widget build(BuildContext context) {
    final searching =
        controller.phase == ConnectionPhase.starting ||
        controller.phase == ConnectionPhase.connecting ||
        controller.discovering;
    final forgotten = controller.wifiForgottenMessage;
    final found = controller.discovered;
    final multiple = found.length > 1;
    return Column(
      children: [
        const MoonVisual(status: null),
        const SizedBox(height: 8),
        Text(
          searching
              ? 'Ищем вашу луну…'
              : (forgotten != null
                    ? 'Нужно заново настроить Wi‑Fi'
                    : (multiple
                          ? 'Найдено несколько лун'
                          : 'Луна пока не на связи')),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 10),
        Text(
          searching
              ? 'Светильник и телефон должны быть в одной Wi-Fi сети 2,4 ГГц. Можно также указать адрес вручную.'
              : forgotten ?? controller.lastError ?? 'Проверьте питание светильника и Wi-Fi. Первое подключение описано в инструкции: лампа создаёт точку MoonLamp-Setup.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if (!searching && found.isNotEmpty) ...[
          const SizedBox(height: 16),
          for (final device in found)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _FoundLampTile(
                device: device,
                onTap: () => unawaited(controller.connectToDiscovered(device)),
              ),
            ),
        ],
        const SizedBox(height: 22),
        FilledButton.icon(
          key: const Key('discover-button'),
          onPressed: controller.discovering
              ? null
              : () => unawaited(controller.discover(autoConnect: true)),
          icon: controller.discovering
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.radar_rounded),
          label: Text(
            controller.discovering ? 'Ищем в сети…' : 'Найти луну в сети',
          ),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => unawaited(showDeviceSheet(context, controller)),
          icon: const Icon(Icons.link_rounded, size: 19),
          label: const Text('Подключиться по адресу'),
        ),
      ],
    );
  }
}

class _FoundLampTile extends StatelessWidget {
  const _FoundLampTile({required this.device, required this.onTap});

  final DiscoveredDevice device;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh.withValues(alpha: 0.84),
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        key: Key('found-lamp-${device.ip}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 11, 10, 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.outline),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.moon.withValues(alpha: 0.12),
                ),
                child: const Icon(
                  Icons.nights_stay_rounded,
                  size: 20,
                  color: AppColors.moon,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Луна · ${device.ip}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      device.version.isEmpty
                          ? device.hostname
                          : '${device.hostname} · прошивка ${device.version}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11.4,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoonAndStatus extends StatelessWidget {
  const _MoonAndStatus({required this.status});

  final DeviceStatus status;

  @override
  Widget build(BuildContext context) {
    final tempColor = !status.temperatureValid
        ? AppColors.warning
        : AppColors.textSecondary;
    final tempIcon = status.temperatureValid
        ? Icons.thermostat_rounded
        : Icons.thermostat_auto_rounded;
    final tempText = status.temperatureValid
        ? '${status.temperatureLabel} в комнате'
        : 'Датчик комнаты не отвечает';
    final wifiText = status.portalActive
        ? 'Точка ${status.apSsid.isEmpty ? 'MoonLamp-Setup' : status.apSsid}'
        : status.connected
        ? status.signalLabel
        : 'Домашняя сеть не найдена';
    return Column(
      children: [
        const SizedBox(height: 4),
        MoonVisual(status: status),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            _StatusChip(icon: tempIcon, label: tempText, color: tempColor),
            _StatusChip(
              icon: status.portalActive
                  ? Icons.wifi_tethering_rounded
                  : Icons.wifi_rounded,
              label: wifiText,
              color: status.connected
                  ? AppColors.textSecondary
                  : AppColors.accent,
            ),
          ],
        ),
        if (!status.temperatureValid) ...[
          const SizedBox(height: 10),
          Text(
            'Проверьте выносной DS18B20: данные идут на D7, нужна подтяжка 4,7 кОм к 3V3. Свет при этом продолжает работать.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.warning.withValues(alpha: 0.90),
              fontSize: 11.6,
              height: 1.42,
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.75)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                height: 1.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PowerAndBrightnessCard extends StatelessWidget {
  const _PowerAndBrightnessCard({
    required this.status,
    required this.brightnessOverride,
    required this.online,
    required this.onPower,
    required this.onBrightnessChanging,
    required this.onBrightnessCommit,
  });

  final DeviceStatus status;
  final double? brightnessOverride;
  final bool online;
  final VoidCallback onPower;
  final ValueChanged<double> onBrightnessChanging;
  final ValueChanged<double> onBrightnessCommit;

  @override
  Widget build(BuildContext context) {
    final palette = status.activePalette;
    final brightness = (brightnessOverride ?? status.brightness.toDouble())
        .clamp(1.0, 100.0)
        .toDouble();
    final lit = status.outputOn;
    final title = status.power ? 'Луна светит' : 'Луна спит';
    final subtitle = status.power
        ? '${effectFor(status.mode).title} · ${palette.title}'
        : 'Нажмите, чтобы зажечь луну';
    return Container(
      padding: const EdgeInsets.fromLTRB(17, 17, 17, 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.84),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.9)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              _PowerButton(
                lit: lit,
                powered: status.power,
                palette: palette,
                onTap: online ? onPower : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontSize: 20),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${brightness.round()}%',
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 23,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.5,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'ЯРКОСТЬ',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 9.2,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.6,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          Divider(height: 18, color: AppColors.outline.withValues(alpha: 0.55)),
          Row(
            children: [
              const Icon(
                Icons.brightness_low_rounded,
                size: 19,
                color: AppColors.textMuted,
              ),
              Expanded(
                child: Slider(
                  key: const Key('brightness-slider'),
                  value: brightness,
                  min: 1,
                  max: 100,
                  divisions: 99,
                  onChanged: online ? onBrightnessChanging : null,
                  onChangeEnd: online ? onBrightnessCommit : null,
                ),
              ),
              const Icon(
                Icons.brightness_high_rounded,
                size: 21,
                color: AppColors.moon,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PowerButton extends StatelessWidget {
  const _PowerButton({
    required this.lit,
    required this.powered,
    required this.palette,
    required this.onTap,
  });

  final bool lit;
  final bool powered;
  final PaletteDef palette;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: powered ? 'Выключить свет' : 'Включить свет',
      child: Material(
        key: const Key('power-button'),
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: lit
                  ? LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [palette.lightColor, palette.mainColor],
                    )
                  : null,
              color: lit ? null : AppColors.surfaceHigher,
              border: Border.all(
                color: lit
                    ? palette.lightColor.withValues(alpha: 0.7)
                    : AppColors.outlineBright,
              ),
              boxShadow: lit
                  ? [
                      BoxShadow(
                        color: palette.mainColor.withValues(alpha: 0.36),
                        blurRadius: 22,
                        spreadRadius: 1,
                      ),
                    ]
                  : null,
            ),
            child: Icon(
              Icons.power_settings_new_rounded,
              size: 27,
              color: lit
                  ? AppColors.onMoon
                  : powered
                  ? AppColors.warning
                  : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  final String title;
  final String subtitle;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 3),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              trailing!,
              style: const TextStyle(
                color: AppColors.moon,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _EffectGrid extends StatelessWidget {
  const _EffectGrid({
    required this.selectedId,
    required this.palette,
    required this.onSelected,
  });

  final String selectedId;
  final PaletteDef palette;
  final ValueChanged<EffectDef> onSelected;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: kEffects.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: 72,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemBuilder: (context, index) {
        final effect = kEffects[index];
        final selected = effect.id == selectedId;
        return Material(
          color: selected
              ? Color.alphaBlend(
                  palette.mainColor.withValues(alpha: 0.12),
                  AppColors.surfaceHigh,
                )
              : AppColors.surface.withValues(alpha: 0.68),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            key: Key('effect-${effect.id}'),
            onTap: () => onSelected(effect),
            borderRadius: BorderRadius.circular(20),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? palette.mainColor.withValues(alpha: 0.80)
                      : AppColors.outline.withValues(alpha: 0.72),
                  width: selected ? 1.3 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? palette.mainColor.withValues(alpha: 0.20)
                          : AppColors.surfaceHigher.withValues(alpha: 0.85),
                    ),
                    child: Icon(
                      effect.icon,
                      size: 18,
                      color: selected
                          ? palette.lightColor
                          : AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          effect.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: selected
                                ? AppColors.textPrimary
                                : AppColors.textPrimary.withValues(alpha: 0.90),
                            fontSize: 12.2,
                            fontWeight: FontWeight.w600,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          effect.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 9.7,
                            height: 1.26,
                          ),
                        ),
                      ],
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

class _PaletteStrip extends StatelessWidget {
  const _PaletteStrip({
    required this.selectedId,
    required this.customColor,
    required this.gradientColor2,
    required this.gradientColor3,
    required this.gradientPositions,
    required this.onSelected,
    required this.onCustomTap,
    required this.onGradientTap,
  });

  final String selectedId;
  final int customColor;
  final int gradientColor2;
  final int gradientColor3;
  final List<int> gradientPositions;
  final ValueChanged<PaletteDef> onSelected;
  final VoidCallback onCustomTap;
  final ValueChanged<String> onGradientTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 100,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        itemCount: kPalettes.length + kCustomPaletteIds.length,
        separatorBuilder: (_, _) => const SizedBox(width: 9),
        itemBuilder: (context, index) {
          final customIndex = index - kPalettes.length;
          final isCustom = customIndex >= 0;
          final customId = isCustom ? kCustomPaletteIds[customIndex] : null;
          final palette = !isCustom
              ? kPalettes[index]
              : customId == kCustomPaletteId
              ? customPaletteForRgb(customColor)
              : customGradientPalette(
                  id: customId!,
                  color1: customColor,
                  color2: gradientColor2,
                  color3: gradientColor3,
                  positions: gradientPositions,
                );
          final selected = palette.id == selectedId;
          final accentColor = isCustom ? palette.lightColor : palette.mainColor;
          return Material(
            color: selected
                ? AppColors.surfaceHigher
                : AppColors.surface.withValues(alpha: 0.70),
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              key: Key('palette-${palette.id}'),
              onTap: !isCustom
                  ? () => onSelected(palette)
                  : customId == kCustomPaletteId
                  ? onCustomTap
                  : () => onGradientTap(customId!),
              borderRadius: BorderRadius.circular(18),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: isCustom && customId != kCustomPaletteId ? 138 : 108,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: selected
                        ? accentColor.withValues(alpha: 0.95)
                        : AppColors.outline,
                    width: selected ? 1.35 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 34,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(11),
                        gradient: paletteGradient(palette),
                      ),
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 5),
                      child: selected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              size: 18,
                              color: Colors.white,
                              shadows: [
                                Shadow(color: Color(0x99000000), blurRadius: 6),
                              ],
                            )
                          : isCustom
                          ? Icon(
                              customId == kCustomPaletteId
                                  ? Icons.colorize_rounded
                                  : Icons.gradient_rounded,
                              size: 17,
                              color: Colors.white,
                              shadows: const [
                                Shadow(color: Color(0x99000000), blurRadius: 5),
                              ],
                            )
                          : null,
                    ),
                    const Spacer(),
                    Text(
                      palette.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: selected
                            ? AppColors.textPrimary
                            : AppColors.textSecondary,
                        fontSize: 12.5,
                        height: 1.1,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ClockDirectionCard extends StatelessWidget {
  const _ClockDirectionCard({
    required this.clockwise,
    required this.onChanged,
  });

  final bool clockwise;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 10, 15),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.8)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.moon.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.access_time_filled_rounded,
              size: 21,
              color: AppColors.moon,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Направление часов',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  clockwise
                      ? 'По часовой стрелке'
                      : 'Против часовой стрелки',
                  key: const Key('clock-direction-label'),
                  style: const TextStyle(
                    color: AppColors.moon,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Цвет 1 — фон, цвет 2 — часовая стрелка, цвет 3 — минутная. '
                  'Для одного цвета обе стрелки одного цвета.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11.2,
                    color: AppColors.textMuted,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Switch(
            key: const Key('clock-direction-switch'),
            value: clockwise,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _SpeedCard extends StatelessWidget {
  const _SpeedCard({
    required this.status,
    required this.speedOverride,
    required this.onChanging,
    required this.onCommit,
  });

  final DeviceStatus status;
  final double? speedOverride;
  final ValueChanged<double> onChanging;
  final ValueChanged<double> onCommit;

  @override
  Widget build(BuildContext context) {
    final speed = (speedOverride ?? status.speed.toDouble())
        .clamp(1.0, 100.0)
        .toDouble();
    final staticEffect = status.mode == 'solid';
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.8)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.speed_rounded,
                  size: 21,
                  color: AppColors.accent,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Скорость анимации',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      staticEffect
                          ? 'Для ровного света не влияет — пригодится в других режимах'
                          : 'От медленного перетекания до быстрого движения',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${speed.round()}%',
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            key: const Key('speed-slider'),
            value: speed,
            min: 1,
            max: 100,
            divisions: 99,
            onChanged: onChanging,
            onChangeEnd: onCommit,
          ),
        ],
      ),
    );
  }
}

class _CurrentLimitCard extends StatelessWidget {
  const _CurrentLimitCard({
    required this.status,
    required this.limitOverride,
    required this.onChanging,
    required this.onCommit,
  });

  final DeviceStatus status;
  final double? limitOverride;
  final ValueChanged<double> onChanging;
  final ValueChanged<double> onCommit;

  @override
  Widget build(BuildContext context) {
    final limit = (limitOverride ?? status.currentLimitMa.toDouble())
        .clamp(100.0, 5000.0)
        .toDouble();
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.8)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.electric_bolt_rounded,
                  size: 21,
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Лимит потребления',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status.powerLimited
                          ? 'Яркость сейчас снижается ограничителем тока'
                          : 'Защита блока питания: яркость снизится автоматически',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontSize: 11.3,
                        color: status.powerLimited
                            ? AppColors.warning
                            : AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${limit.round()} мА',
                style: const TextStyle(
                  color: AppColors.warning,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Slider(
            key: const Key('current-limit-slider'),
            value: limit,
            min: 100,
            max: 5000,
            divisions: 49,
            label: '${limit.round()} мА',
            onChanged: onChanging,
            onChangeEnd: onCommit,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '100 мА',
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.2,
                    ),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'для 82 LED нужно до ~4,9 А на белом',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10,
                      height: 1.25,
                    ),
                  ),
                ),
                const Expanded(
                  child: Text(
                    '5000 мА',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: AppColors.textMuted,
                      fontSize: 10.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer({required this.status});

  final DeviceStatus status;

  @override
  Widget build(BuildContext context) {
    final address = status.ip.isEmpty ? '' : ' · ${status.ip}';
    return Column(
      children: [
        const Icon(
          Icons.nights_stay_rounded,
          color: AppColors.textMuted,
          size: 18,
        ),
        const SizedBox(height: 7),
        Text(
          'Луна · ${status.ledCount} LED · прошивка ${status.version}$address',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: AppColors.textMuted,
            fontSize: 11.2,
            letterSpacing: 0.15,
          ),
        ),
        if (status.timezone.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'Время светильника: ${status.timeSynced ? status.clockLabel : 'ждём синхронизацию NTP'} · ${status.timezone}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 10.5),
          ),
        ],
      ],
    );
  }
}

class _NoticeBanner extends StatelessWidget {
  const _NoticeBanner({
    required this.color,
    required this.icon,
    required this.title,
    required this.message,
    this.onClose,
    this.actionLabel,
    this.onAction,
  });

  final Color color;
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onClose;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 12, 8, 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.085),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.1,
                    height: 1.38,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...[
                  const SizedBox(height: 5),
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      foregroundColor: color,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(actionLabel!),
                  ),
                ],
              ],
            ),
          ),
          if (onClose != null)
            IconButton(
              tooltip: 'Скрыть',
              onPressed: onClose,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close_rounded, size: 18),
              color: AppColors.textSecondary,
            ),
        ],
      ),
    );
  }
}
