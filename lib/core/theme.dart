import 'package:flutter/material.dart';

import 'tokens.g.dart';

abstract final class LearningColors {
  static const forest = Color(0xFF123F35);
  static const onForest = Color(0xFFFAFFF8);
  static const lime = Color(0xFFD9F568);
  static const warm = Color(0xFFFAF9F4);
  static const green = Color(0xFF167155);
  static const mint = Color(0xFFDCF5E9);
  static const gradeSurfaces = [Color(0xFFDFEFFF), mint, Color(0xFFEDE5FF)];
  static const gradeText = [
    Color(0xFF173E50),
    Color(0xFF153E33),
    Color(0xFF34284F)
  ];
}

/// Material 3 theme from the generated tokens (same colours as the web). Solid colours only.
class AppColors extends ThemeExtension<AppColors> {
  final Color reward,
      rewardC,
      onRewardC,
      success,
      successC,
      onSuccessC,
      errorC,
      onErrorC,
      primaryC,
      onPrimaryC,
      surface2,
      surface3,
      text2,
      border;
  const AppColors({
    required this.reward,
    required this.rewardC,
    required this.onRewardC,
    required this.success,
    required this.successC,
    required this.onSuccessC,
    required this.errorC,
    required this.onErrorC,
    required this.primaryC,
    required this.onPrimaryC,
    required this.surface2,
    required this.surface3,
    required this.text2,
    required this.border,
  });

  static const light = AppColors(
    reward: LightTokens.reward,
    rewardC: LightTokens.rewardC,
    onRewardC: LightTokens.onRewardC,
    success: Color(0xFF006955),
    successC: Color(0xFFD9F5EF),
    onSuccessC: Color(0xFF006955),
    errorC: Color(0xFFFFEADC),
    onErrorC: Color(0xFF992F28),
    primaryC: Color(0xFFECEBFF),
    onPrimaryC: Color(0xFF332D92),
    surface2: Color(0xFFEEF1FA),
    surface3: LightTokens.surface3,
    text2: Color(0xFF505E76),
    border: Color(0xFFDAE0EF),
  );
  static const dark = AppColors(
    reward: DarkTokens.reward,
    rewardC: DarkTokens.rewardC,
    onRewardC: DarkTokens.onRewardC,
    success: DarkTokens.success,
    successC: Color(0xFF123F3E),
    onSuccessC: Color(0xFF9FF3DC),
    errorC: Color(0xFF542D31),
    onErrorC: Color(0xFFFFCAB8),
    primaryC: Color(0xFF383967),
    onPrimaryC: Color(0xFFE7E5FF),
    surface2: Color(0xFF273550),
    surface3: DarkTokens.surface3,
    text2: Color(0xFFBCC7DE),
    border: Color(0xFF405071),
  );

  @override
  AppColors copyWith() => this;
  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) =>
      t < .5 ? this : (other as AppColors? ?? this);
}

extension AppColorsX on BuildContext {
  AppColors get c => Theme.of(this).extension<AppColors>()!;
  bool get reduceMotion => MediaQuery.of(this).disableAnimations;
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme(
    brightness: b,
    errorContainer: dark ? AppColors.dark.errorC : AppColors.light.errorC,
    onErrorContainer: dark ? AppColors.dark.onErrorC : AppColors.light.onErrorC,
    secondaryContainer:
        dark ? AppColors.dark.primaryC : AppColors.light.primaryC,
    onSecondaryContainer:
        dark ? AppColors.dark.onPrimaryC : AppColors.light.onPrimaryC,
    primary: dark ? const Color(0xFFBCBAFF) : const Color(0xFF5047D9),

    onPrimary: dark ? const Color(0xFF10172A) : LightTokens.onPrimary,
    primaryContainer: dark ? const Color(0xFF383967) : const Color(0xFFECEBFF),
    onPrimaryContainer:
        dark ? const Color(0xFFE7E5FF) : const Color(0xFF332D92),
    secondary: dark ? DarkTokens.success : const Color(0xFF006955),
    onSecondary: dark ? const Color(0xFF10172A) : Colors.white,
    tertiary: dark ? DarkTokens.reward : LightTokens.reward,
    onTertiary: dark
        ? const Color(0xFF10172A)
        : const Color(0xFF182745), // white on gold would be < 3:1
    error: dark ? const Color(0xFFFFCAB8) : LightTokens.error,
    onError: dark ? const Color(0xFF10172A) : Colors.white,
    surface: dark ? const Color(0xFF1C2840) : const Color(0xFFFFFFFF),
    onSurface: dark ? const Color(0xFFF5F7FF) : const Color(0xFF182745),
    onSurfaceVariant: dark ? const Color(0xFFBCC7DE) : const Color(0xFF505E76),
    outline: dark ? DarkTokens.borderStrong : LightTokens.borderStrong,
    outlineVariant: dark ? const Color(0xFF405071) : const Color(0xFFDAE0EF),
    surfaceContainerHighest:
        dark ? const Color(0xFF273550) : const Color(0xFFEEF1FA),
  );
  // Body text ≥ 16 sp (spec: at least 15 sp); Arabic UI typeface, Latin falls back to Andika.
  final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'EnglishakArabic',
      fontFamilyFallback: const ['Andika']).textTheme;
  final text = base.copyWith(
    bodyLarge: base.bodyLarge?.copyWith(fontSize: 18, height: 1.6),
    bodyMedium: base.bodyMedium?.copyWith(fontSize: 16, height: 1.6),
    bodySmall: base.bodySmall?.copyWith(fontSize: 15, height: 1.5),
    labelLarge: base.labelLarge
        ?.copyWith(fontSize: 16, fontWeight: FontWeight.w600, height: 1.45),
    titleLarge:
        base.titleLarge?.copyWith(fontWeight: FontWeight.w600, height: 1.35),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor:
        dark ? const Color(0xFF10172A) : const Color(0xFFF5F7FC),
    fontFamily: 'EnglishakArabic',
    fontFamilyFallback: const ['Andika'],
    textTheme: text,
    extensions: [dark ? AppColors.dark : AppColors.light],
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          minimumSize: const Size(64, 56),
          textStyle: text.labelLarge,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 56),
          textStyle: text.labelLarge,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      indicatorColor: scheme.primaryContainer,
      backgroundColor: scheme.surface,
      iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurfaceVariant,
          )),
    ),
    cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    appBarTheme: AppBarTheme(
        backgroundColor:
            dark ? const Color(0xFF10172A) : const Color(0xFFF5F7FC),
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false),
  );
}

/// Latin text style (English words): Andika, left-to-right.
TextStyle en(BuildContext context,
        {double size = 18, FontWeight weight = FontWeight.w400}) =>
    TextStyle(
        fontFamily: 'Andika',
        fontSize: size,
        height: 1.4,
        letterSpacing: 0,
        fontWeight: weight,
        color: Theme.of(context).colorScheme.onSurface);
