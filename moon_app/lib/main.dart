import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'app_theme.dart';
import 'controller.dart';
import 'screens/home_screen.dart';
import 'updater.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: AppColors.background,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  runApp(const MoonApp());
}

class MoonApp extends StatefulWidget {
  const MoonApp({
    super.key,
    this.controller,
    this.updates,
    this.autoCheckUpdates = true,
  });

  /// Для тестов и предпросмотра можно передать подготовленный контроллер.
  final MoonController? controller;
  final UpdateManager? updates;
  final bool autoCheckUpdates;

  @override
  State<MoonApp> createState() => _MoonAppState();
}

class _MoonAppState extends State<MoonApp> {
  late final MoonController _controller;
  late final UpdateManager _updates;
  late final bool _ownsController;
  late final bool _ownsUpdates;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? MoonController();
    _ownsUpdates = widget.updates == null;
    _updates = widget.updates ?? UpdateManager(device: _controller);
    unawaited(_controller.start());
    if (widget.autoCheckUpdates) unawaited(_updates.checkForUpdates());
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    if (_ownsUpdates) _updates.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Луна',
      debugShowCheckedModeBanner: false,
      theme: buildMoonTheme(),
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: HomeScreen(controller: _controller, updates: _updates),
    );
  }
}
