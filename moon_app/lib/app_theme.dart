import 'package:flutter/material.dart';

/// Ночная палитра приложения: глубокий индиго, лунное золото и холодный блик.
abstract final class AppColors {
  static const Color background = Color(0xFF070B16);
  static const Color backgroundTop = Color(0xFF101B33);
  static const Color surface = Color(0xFF0E1628);
  static const Color surfaceHigh = Color(0xFF151F36);
  static const Color surfaceHigher = Color(0xFF1D2A45);
  static const Color outline = Color(0xFF263654);
  static const Color outlineBright = Color(0xFF3B4F75);
  static const Color moon = Color(0xFFF4DDA6);
  static const Color moonDeep = Color(0xFFD9B36C);
  static const Color onMoon = Color(0xFF261B08);
  static const Color accent = Color(0xFF79C7FF);
  static const Color textPrimary = Color(0xFFF7F3EA);
  static const Color textSecondary = Color(0xFFA8B4CB);
  static const Color textMuted = Color(0xFF6E7E9B);
  static const Color green = Color(0xFF78D9B2);
  static const Color red = Color(0xFFFF9D9D);
  static const Color warning = Color(0xFFFFC46B);
}

ThemeData buildMoonTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.moon,
        brightness: Brightness.dark,
      ).copyWith(
        primary: AppColors.moon,
        onPrimary: AppColors.onMoon,
        secondary: AppColors.accent,
        onSecondary: const Color(0xFF042135),
        surface: AppColors.surface,
        onSurface: AppColors.textPrimary,
        error: AppColors.red,
        onError: const Color(0xFF3D0909),
        outline: AppColors.outline,
      );
  final baseText = Typography.material2021(platform: TargetPlatform.android)
      .white;
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    fontFamily: 'MoonSans',
    splashFactory: InkSparkle.splashFactory,
    textTheme: baseText
        .copyWith(
          headlineLarge: baseText.headlineLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
            color: AppColors.textPrimary,
          ),
          headlineMedium: baseText.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: AppColors.textPrimary,
          ),
          headlineSmall: baseText.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.1,
            color: AppColors.textPrimary,
          ),
          titleLarge: baseText.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
          titleMedium: baseText.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
          bodyLarge: baseText.bodyLarge?.copyWith(
            color: AppColors.textPrimary,
            height: 1.4,
          ),
          bodyMedium: baseText.bodyMedium?.copyWith(
            color: AppColors.textSecondary,
            height: 1.4,
          ),
          bodySmall: baseText.bodySmall?.copyWith(
            color: AppColors.textSecondary,
            height: 1.38,
          ),
          labelLarge: baseText.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        )
        .apply(fontFamily: 'MoonSans'),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.moon,
        foregroundColor: AppColors.onMoon,
        disabledBackgroundColor: AppColors.surfaceHigher,
        disabledForegroundColor: AppColors.textMuted,
        minimumSize: const Size(0, 50),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(
          fontFamily: 'MoonSans',
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        disabledForegroundColor: AppColors.textMuted,
        side: const BorderSide(color: AppColors.outlineBright),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(
          fontFamily: 'MoonSans',
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.moon,
        disabledForegroundColor: AppColors.textMuted,
        textStyle: const TextStyle(
          fontFamily: 'MoonSans',
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: AppColors.textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      labelStyle: const TextStyle(color: AppColors.textSecondary),
      hintStyle: const TextStyle(color: AppColors.textMuted),
      helperStyle: const TextStyle(color: AppColors.textMuted),
      prefixIconColor: AppColors.textSecondary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.outline),
      ),
      disabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.moon, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.red, width: 1.5),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return AppColors.onMoon;
        return AppColors.textSecondary;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return AppColors.moon;
        return AppColors.surfaceHigher;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return AppColors.moon;
        return AppColors.outline;
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: AppColors.moon,
      inactiveTrackColor: AppColors.outline,
      thumbColor: AppColors.moon,
      overlayColor: AppColors.moon.withValues(alpha: 0.13),
      trackHeight: 5,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
      valueIndicatorColor: AppColors.moon,
      valueIndicatorTextStyle: const TextStyle(
        fontFamily: 'MoonSans',
        color: AppColors.onMoon,
        fontWeight: FontWeight.w700,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceHigher,
      contentTextStyle: const TextStyle(
        fontFamily: 'MoonSans',
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w500,
      ),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      modalBackgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surfaceHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: AppColors.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: AppColors.surfaceHigh,
      dialBackgroundColor: AppColors.surfaceHigher,
      hourMinuteColor: AppColors.surfaceHigher,
      hourMinuteTextColor: AppColors.textPrimary,
      dayPeriodColor: AppColors.surfaceHigher,
      helpTextStyle: const TextStyle(
        fontFamily: 'MoonSans',
        color: AppColors.textSecondary,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
  );
}

/// Фон с мягким ночным свечением сверху.
class NightBackground extends StatelessWidget {
  const NightBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.backgroundTop,
            AppColors.background,
            Color(0xFF050810),
          ],
          stops: [0.0, 0.42, 1.0],
        ),
      ),
      child: child,
    );
  }
}
