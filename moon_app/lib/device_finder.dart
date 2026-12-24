import 'dart:async';

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'controller.dart';
import 'models.dart';

Future<void> _forgetWifiFromSheet(
  BuildContext context,
  MoonController controller,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Забыть Wi‑Fi на лампе?'),
        content: const Text(
          'Лампа удалит сохранённую домашнюю сеть и создаст точку доступа MoonLamp-Setup. '
          'Приложение потеряет с ней связь.\n\n'
          'Понадобится заново пройти первое подключение: подключиться к MoonLamp-Setup '
          '(пароль по умолчанию moonlamp), открыть http://192.168.4.1/setup, ввести домашнюю '
          'сеть 2,4 ГГц и снова найти луну в приложении.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            key: const Key('confirm-forget-wifi'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.red,
              foregroundColor: const Color(0xFF3C0A0A),
              minimumSize: const Size(0, 44),
            ),
            child: const Text('Забыть Wi‑Fi'),
          ),
        ],
      );
    },
  );
  if (confirmed != true || !context.mounted) return;
  final ok = await controller.forgetWifi();
  if (!context.mounted) return;
  if (ok) {
    Navigator.of(context).pop();
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Wi‑Fi забыт. Подключитесь к точке MoonLamp-Setup и пройдите настройку заново.',
        ),
      ),
    );
  } else {
    messenger.showSnackBar(
      SnackBar(
        content: Text(controller.actionError ?? 'Не удалось забыть Wi‑Fi.'),
      ),
    );
  }
}

Future<void> showDeviceSheet(BuildContext context, MoonController controller) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => DeviceSheet(controller: controller),
  );
}

class DeviceSheet extends StatelessWidget {
  const DeviceSheet({super.key, required this.controller});

  final MoonController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final status = controller.status;
        final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
        final screenHeight = MediaQuery.sizeOf(context).height;
        return Padding(
          padding: EdgeInsets.only(bottom: viewInsets),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: screenHeight * 0.92),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.outlineBright,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Подключение',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Телефон и луна должны быть в одной Wi-Fi сети. ESP8266 работает только в диапазоне 2,4 ГГц.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Закрыть',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  if (status != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHigh,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.outline),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFFFFF4CE), AppColors.moonDeep],
                              ),
                            ),
                            child: const Icon(
                              Icons.nightlight_round,
                              size: 21,
                              color: AppColors.onMoon,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Луна · прошивка ${status.version}',
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  '${status.ip.isNotEmpty ? status.ip : controller.endpoint?.authority ?? ''} · ${status.portalActive ? 'точка настройки' : status.signalLabel}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          if (!controller.isOnline)
                            const Padding(
                              padding: EdgeInsets.only(left: 8),
                              child: Text(
                                'нет связи',
                                style: TextStyle(
                                  color: AppColors.red,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(13),
                    decoration: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.065),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.accent.withValues(alpha: 0.20),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.wifi_tethering_rounded,
                            size: 19,
                            color: AppColors.accent,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Первое подключение луны',
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Подключите телефон к точке MoonLamp-Setup (пароль по умолчанию moonlamp), затем откройте в браузере http://192.168.4.1 или нажмите «Подключиться по адресу» и введите 192.168.4.1. В веб-форме укажите домашнюю сеть 2,4 ГГц и её пароль. После успеха точка настройки исчезнет, а луна появится в домашней сети.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(fontSize: 11.8, height: 1.42),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  DeviceFinder(
                    controller: controller,
                    autoDiscoverOnInit: true,
                    onConnected: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      }
                    },
                  ),
                  if (status != null &&
                      status.wifiProvisioned &&
                      controller.isOnline) ...[
                    const SizedBox(height: 20),
                    const Divider(color: AppColors.outline),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const Key('forget-wifi-button'),
                      onPressed: () =>
                          unawaited(_forgetWifiFromSheet(context, controller)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.red,
                        side: BorderSide(
                          color: AppColors.red.withValues(alpha: 0.45),
                        ),
                      ),
                      icon: const Icon(Icons.wifi_off_rounded, size: 19),
                      label: const Text('Забыть Wi‑Fi на лампе'),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      'После этого понадобится повторное первое подключение через точку MoonLamp-Setup.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textMuted,
                        fontSize: 11.2,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class DeviceFinder extends StatefulWidget {
  const DeviceFinder({
    super.key,
    required this.controller,
    this.onConnected,
    this.autoDiscoverOnInit = false,
  });

  final MoonController controller;
  final VoidCallback? onConnected;
  final bool autoDiscoverOnInit;

  @override
  State<DeviceFinder> createState() => _DeviceFinderState();
}

class _DeviceFinderState extends State<DeviceFinder> {
  final TextEditingController _addressController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.autoDiscoverOnInit) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(widget.controller.discover(autoConnect: false));
        }
      });
    }
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _connectDiscovered(DiscoveredDevice device) async {
    final ok = await widget.controller.connectToDiscovered(device);
    if (!mounted) return;
    if (ok) widget.onConnected?.call();
  }

  Future<void> _connectManual() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final ok = await widget.controller.connectToManual(_addressController.text);
    if (!mounted) return;
    if (ok) widget.onConnected?.call();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final busyConnecting = controller.phase == ConnectionPhase.connecting;
    final discovered = controller.discovered;
    final error = controller.lastError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: controller.discovering || busyConnecting
              ? null
              : () => unawaited(controller.discover(autoConnect: false)),
          icon: controller.discovering
              ? const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.radar_rounded, size: 19),
          label: Text(
            controller.discovering ? 'Ищем луну в сети…' : 'Найти луну в сети',
          ),
        ),
        if (discovered.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 7),
            child: Text(
              'Найдено устройств: ${discovered.length}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          for (final device in discovered)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _DiscoveredTile(
                device: device,
                enabled: !busyConnecting,
                onConnect: () => unawaited(_connectDiscovered(device)),
              ),
            ),
        ] else if (!controller.discovering &&
            controller.phase != ConnectionPhase.starting) ...[
          const SizedBox(height: 10),
          Text(
            'Автопоиск никого не нашёл. Если луна в домашней сети — проверьте, что телефон подключён к той же сети 2,4 ГГц. Можно ввести IP вручную.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(fontSize: 12),
          ),
        ],
        if (error != null) ...[
          const SizedBox(height: 11),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.red.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.red.withValues(alpha: 0.28)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.wifi_off_rounded,
                    size: 18,
                    color: AppColors.red,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    error,
                    style: const TextStyle(
                      color: AppColors.red,
                      fontSize: 12.5,
                      height: 1.36,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(child: Divider(color: AppColors.outline)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11),
              child: Text(
                'или укажите адрес',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: AppColors.textMuted, fontSize: 11.5),
              ),
            ),
            const Expanded(child: Divider(color: AppColors.outline)),
          ],
        ),
        const SizedBox(height: 13),
        TextField(
          controller: _addressController,
          enabled: !busyConnecting,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.done,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) {
            if (!busyConnecting) unawaited(_connectManual());
          },
          decoration: const InputDecoration(
            labelText: 'IP-адрес луны',
            hintText: '192.168.1.42',
            helperText:
                'Подойдёт moonlamp.local; в режиме настройки — 192.168.4.1',
            prefixIcon: Icon(Icons.lan_rounded),
          ),
        ),
        const SizedBox(height: 11),
        FilledButton.icon(
          key: const Key('connect-manual-button'),
          onPressed: busyConnecting ? null : () => unawaited(_connectManual()),
          icon: busyConnecting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.link_rounded),
          label: Text(
            busyConnecting ? 'Подключаемся…' : 'Подключиться по адресу',
          ),
        ),
        const SizedBox(height: 11),
        Text(
          'IP-адрес также печатается в Serial Monitor лампы на скорости 115200. Адрес из дома обычно выдаёт роутер; точка настройки всегда доступна по 192.168.4.1.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textMuted,
            fontSize: 11.2,
            height: 1.38,
          ),
        ),
      ],
    );
  }
}

class _DiscoveredTile extends StatelessWidget {
  const _DiscoveredTile({
    required this.device,
    required this.enabled,
    required this.onConnect,
  });

  final DiscoveredDevice device;
  final bool enabled;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 9, 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.outline),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.moon.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.nights_stay_rounded,
                size: 19,
                color: AppColors.moon,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Светильник Луна',
                    style: TextStyle(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${device.ip}:${device.port}'
                    '${device.version.isNotEmpty ? ' · v${device.version}' : ''}',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(fontSize: 11.3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            FilledButton.tonal(
              onPressed: enabled ? onConnect : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.moon.withValues(alpha: 0.14),
                foregroundColor: AppColors.moon,
                disabledBackgroundColor: AppColors.surfaceHigher,
                disabledForegroundColor: AppColors.textMuted,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                textStyle: const TextStyle(
                  fontFamily: 'MoonSans',
                  fontSize: 12.3,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Подключить'),
            ),
          ],
        ),
      ),
    );
  }
}
