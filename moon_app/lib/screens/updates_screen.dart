import 'dart:async';

import 'package:flutter/material.dart';

import '../app_info.dart';
import '../app_theme.dart';
import '../controller.dart';
import '../updater.dart';

String _formatMegabytes(int bytes) {
  final mb = bytes / (1024 * 1024);
  if (mb >= 10) return '${mb.toStringAsFixed(0)} МБ';
  return '${mb.toStringAsFixed(1)} МБ';
}

String _formatChecked(DateTime? time) {
  if (time == null) return '';
  final hh = time.hour.toString().padLeft(2, '0');
  final mm = time.minute.toString().padLeft(2, '0');
  return 'Проверено в $hh:$mm';
}

Future<void> _confirmFirmwareUpload(
  BuildContext context,
  UpdateManager updates,
) async {
  final firmware = updates.catalog?.firmware;
  if (firmware == null) return;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: const Text('Обновить прошивку лампы?'),
        content: Text(
          'Лампа получит прошивку v${firmware.version} с телефона. Во время загрузки свет '
          'погаснет, а после записи лампа перезагрузится. Не выключайте её питание и не '
          'уходите из зоны Wi‑Fi примерно на минуту.\n\n'
          'Настройки, расписание и Wi‑Fi сохраняются. Если связь оборвётся, приложение '
          'попробует дождаться лампы с новой версией.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            key: const Key('confirm-firmware-upload'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Обновить'),
          ),
        ],
      );
    },
  );
  if (confirmed == true && context.mounted) {
    unawaited(updates.uploadDownloadedFirmware());
  }
}

class UpdatesScreen extends StatelessWidget {
  const UpdatesScreen({super.key, required this.device, required this.updates});

  final MoonController device;
  final UpdateManager updates;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([device, updates]),
      builder: (context, _) {
        final checking = updates.checking;
        return Scaffold(
          backgroundColor: AppColors.background,
          body: NightBackground(
            child: SafeArea(
              child: RefreshIndicator(
                color: AppColors.moon,
                backgroundColor: AppColors.surfaceHigh,
                onRefresh: updates.checkForUpdates,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 36),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            key: const Key('updates-back'),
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
                                  'Обновления',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall,
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'GitHub · hayatodzava/moon-illuminator',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.accent.withValues(alpha: 0.065),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: AppColors.accent.withValues(alpha: 0.20),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.cloud_download_outlined,
                              color: AppColors.accent,
                              size: 21,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Приложение проверяет последний релиз на GitHub. Прошивка сначала '
                                'скачивается в память телефона и проверяется по SHA‑256, затем '
                                'передаётся лампе по Wi‑Fi. Для скачивания нужен интернет.',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(fontSize: 12.1, height: 1.42),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 13),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const Key('check-updates-button'),
                          onPressed: checking
                              ? null
                              : () => unawaited(updates.checkForUpdates()),
                          icon: checking
                              ? const SizedBox(
                                  width: 17,
                                  height: 17,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded, size: 20),
                          label: Text(
                            checking
                                ? 'Проверяем GitHub…'
                                : 'Проверить обновления',
                          ),
                        ),
                      ),
                      if (updates.lastCheckedAt != null && !checking)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            _formatChecked(updates.lastCheckedAt),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11.2,
                            ),
                          ),
                        ),
                      if (updates.checkError != null) ...[
                        const SizedBox(height: 12),
                        _UpdateBanner(
                          color: AppColors.red,
                          icon: Icons.cloud_off_rounded,
                          text: updates.checkError!,
                        ),
                      ],
                      const SizedBox(height: 16),
                      _AppUpdateCard(updates: updates),
                      const SizedBox(height: 14),
                      _FirmwareUpdateCard(device: device, updates: updates),
                      const SizedBox(height: 16),
                      Center(
                        child: TextButton.icon(
                          key: const Key('open-release-page'),
                          onPressed: () => unawaited(updates.openReleasePage()),
                          icon: const Icon(Icons.open_in_new_rounded, size: 17),
                          label: const Text('Открыть релизы на GitHub'),
                        ),
                      ),
                      const SizedBox(height: 3),
                      const Text(
                        'APK в этом релизе подписан отладочным ключом. Это домашний проект: '
                        'ставьте обновления только из официального репозитория hayatodzava/moon-illuminator.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 10.6,
                          height: 1.4,
                        ),
                      ),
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

class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner({
    required this.color,
    required this.icon,
    required this.text,
  });

  final Color color;
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.085),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 12.2, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

class _UpdateCard extends StatelessWidget {
  const _UpdateCard({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.outline.withValues(alpha: 0.9)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: iconColor, size: 21),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _VersionRow extends StatelessWidget {
  const _VersionRow({
    required this.label,
    required this.version,
    this.accent = false,
  });

  final String label;
  final String version;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12.2),
          ),
        ),
        Text(
          version,
          style: TextStyle(
            color: accent ? AppColors.moon : AppColors.textPrimary,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _AppUpdateCard extends StatelessWidget {
  const _AppUpdateCard({required this.updates});

  final UpdateManager updates;

  @override
  Widget build(BuildContext context) {
    final app = updates.catalog?.app;
    final available = updates.appUpdateAvailable;
    return _UpdateCard(
      icon: Icons.smartphone_rounded,
      iconColor: AppColors.accent,
      title: 'Приложение',
      children: [
        _VersionRow(label: 'Установлено на телефоне', version: 'v$kAppVersion'),
        const SizedBox(height: 7),
        _VersionRow(
          label: 'Последний релиз на GitHub',
          version: app == null ? '—' : 'v${app.version}',
          accent: available,
        ),
        const SizedBox(height: 12),
        if (app == null)
          Text(
            updates.checking ? 'Проверяем GitHub…' : 'Нажмите «Проверить обновления», чтобы узнать последнюю версию.',
            style: Theme.of(context).textTheme.bodySmall,
          )
        else if (!available)
          const _UpdateBanner(
            color: AppColors.green,
            icon: Icons.verified_rounded,
            text: 'Установлена последняя версия приложения.',
          )
        else ...[
          _UpdateBanner(
            color: AppColors.moon,
            icon: Icons.system_update_rounded,
            text:
                'Доступно обновление приложения v${app.version}. APK ${_formatMegabytes(app.size)} откроется в браузере — подтвердите скачивание и установку.',
          ),
          if (app.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 11),
            Text(
              app.notes.trim(),
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontSize: 12, height: 1.42),
            ),
          ],
          if (updates.urlError != null) ...[
            const SizedBox(height: 9),
            _UpdateBanner(
              color: AppColors.red,
              icon: Icons.error_outline_rounded,
              text: updates.urlError!,
            ),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('download-app-button'),
            onPressed: () => unawaited(updates.openAppDownload()),
            icon: const Icon(Icons.download_rounded, size: 20),
            label: Text('Скачать APK v${app.version}'),
          ),
        ],
      ],
    );
  }
}

class _FirmwareUpdateCard extends StatelessWidget {
  const _FirmwareUpdateCard({required this.device, required this.updates});

  final MoonController device;
  final UpdateManager updates;

  @override
  Widget build(BuildContext context) {
    final status = device.status;
    final firmware = updates.catalog?.firmware;
    final downloaded = updates.downloadedFirmware;
    final isDownloaded =
        firmware != null &&
        downloaded != null &&
        downloaded.version == firmware.version;
    final available = updates.firmwareUpdateAvailable;
    final progress = updates.downloadProgress;
    final canStartNetwork = !updates.downloading && !updates.uploading;
    final canUpload =
        isDownloaded &&
        device.isOnline &&
        !updates.uploading &&
        !updates.downloading;

    return _UpdateCard(
      icon: Icons.memory_rounded,
      iconColor: AppColors.moon,
      title: 'Прошивка лампы',
      children: [
        _VersionRow(
          label: 'Версия ESP в лампе',
          version: status == null ? 'лампа не в сети' : 'v${status.version}',
        ),
        const SizedBox(height: 7),
        _VersionRow(
          label: 'Доступно на GitHub',
          version: firmware == null ? '—' : 'v${firmware.version}',
          accent: available,
        ),
        if (firmware != null) ...[
          const SizedBox(height: 5),
          Text(
            '${firmware.fileName} · ${_formatMegabytes(firmware.size)} · SHA‑256 ${firmware.sha256.substring(0, 12)}…',
            style: const TextStyle(
              color: AppColors.textMuted,
              fontSize: 10.8,
              height: 1.35,
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (updates.uploadSuccess) ...[
          _UpdateBanner(
            color: AppColors.green,
            icon: Icons.verified_rounded,
            text:
                'Прошивка лампы обновлена до v${firmware?.version ?? status?.version ?? ''}. '
                'Светильник перезагрузился и снова в сети.',
          ),
          const SizedBox(height: 5),
        ] else if (firmware == null) ...[
          Text(
            updates.checking ? 'Проверяем GitHub…' : 'Нажмите «Проверить обновления», чтобы узнать версию прошивки в последнем релизе.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ] else if (status == null) ...[
          const _UpdateBanner(
            color: AppColors.textSecondary,
            icon: Icons.link_off_rounded,
            text: 'Лампа не в сети. Подключитесь к ней, чтобы приложение проверило установленную версию ESP и разрешило загрузку.',
          ),
        ] else if (!available) ...[
          const _UpdateBanner(
            color: AppColors.green,
            icon: Icons.verified_rounded,
            text: 'В лампе установлена актуальная прошивка.',
          ),
        ] else ...[
          _UpdateBanner(
            color: AppColors.moon,
            icon: Icons.system_update_rounded,
            text:
                'Доступна прошивка v${firmware.version}. Сначала скачайте её на телефон, затем загрузите в луну.',
          ),
          if (firmware.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 11),
            Text(
              firmware.notes.trim(),
              maxLines: 8,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(fontSize: 12, height: 1.42),
            ),
          ],
          if (updates.downloadError != null) ...[
            const SizedBox(height: 10),
            _UpdateBanner(
              color: AppColors.red,
              icon: Icons.error_outline_rounded,
              text: updates.downloadError!,
            ),
          ],
          if (updates.uploadError != null) ...[
            const SizedBox(height: 10),
            _UpdateBanner(
              color: AppColors.red,
              icon: Icons.error_outline_rounded,
              text: updates.uploadError!,
            ),
          ],
          const SizedBox(height: 13),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.looks_one_outlined,
                size: 17,
                color: AppColors.textMuted,
              ),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Скачать прошивку в память телефона',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (updates.downloading) ...[
            LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              borderRadius: BorderRadius.circular(4),
              backgroundColor: AppColors.outline,
              color: AppColors.moon,
            ),
            const SizedBox(height: 7),
            Text(
              progress == null
                  ? 'Скачиваем прошивку…'
                  : 'Скачиваем прошивку… ${(progress * 100).round()}%',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ] else if (isDownloaded) ...[
            _UpdateBanner(
              color: AppColors.green,
              icon: Icons.save_alt_rounded,
              text:
                  'Прошивка v${firmware.version} сохранена на телефоне и прошла проверку SHA‑256.',
            ),
          ] else
            OutlinedButton.icon(
              key: const Key('download-firmware-button'),
              onPressed: canStartNetwork
                  ? () => unawaited(updates.downloadFirmwareToPhone())
                  : null,
              icon: const Icon(Icons.download_rounded, size: 19),
              label: Text(
                'Скачать прошивку на телефон · ${_formatMegabytes(firmware.size)}',
              ),
            ),
          const SizedBox(height: 16),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.looks_two_outlined,
                size: 17,
                color: AppColors.textMuted,
              ),
              SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Передать с телефона в луну и обновить',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (updates.uploading) ...[
            const LinearProgressIndicator(
              minHeight: 6,
              borderRadius: BorderRadius.all(Radius.circular(4)),
              backgroundColor: AppColors.outline,
              color: AppColors.accent,
            ),
            const SizedBox(height: 8),
            const Text(
              'Загружаем прошивку в луну… Свет погас, лампа перезагрузится автоматически. Не выключайте питание.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.accent,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ] else ...[
            FilledButton.icon(
              key: const Key('upload-firmware-button'),
              onPressed: canUpload
                  ? () => unawaited(_confirmFirmwareUpload(context, updates))
                  : null,
              icon: const Icon(Icons.system_update_alt_rounded, size: 20),
              label: const Text('Загрузить в луну'),
            ),
            if (!isDownloaded)
              const Padding(
                padding: EdgeInsets.only(top: 7),
                child: Text(
                  'Сначала скачайте прошивку на телефон.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11.2),
                ),
              )
            else if (!device.isOnline)
              const Padding(
                padding: EdgeInsets.only(top: 7),
                child: Text(
                  'Нужна связь с лампой по домашнему Wi‑Fi.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.warning, fontSize: 11.5),
                ),
              ),
          ],
          const SizedBox(height: 12),
          Text(
            'Во время загрузки не выключайте питание лампы. Настройки и расписание сохраняются; после перезагрузки приложение само дождётся новой версии ESP.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textMuted,
              fontSize: 11.2,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }
}
