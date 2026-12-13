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
    success: LightTokens.success,
    successC: LightTokens.successC,
    onSuccessC: LightTokens.onSuccessC,
    errorC: LightTokens.errorC,
    onErrorC: LightTokens.onErrorC,
    primaryC: LearningColors.mint,
    onPrimaryC: LightTokens.onPrimaryC,
    surface2: Color(0xFFF1F3EA),
    surface3: LightTokens.surface3,
    text2: Color(0xFF526B63),
    border: LightTokens.border,
  );
  static const dark = AppColors(
    reward: DarkTokens.reward,
    rewardC: DarkTokens.rewardC,
    onRewardC: DarkTokens.onRewardC,
    success: DarkTokens.success,
    successC: DarkTokens.successC,
    onSuccessC: DarkTokens.onSuccessC,
    errorC: DarkTokens.errorC,
    onErrorC: DarkTokens.onErrorC,
    primaryC: DarkTokens.primaryC,
    onPrimaryC: DarkTokens.onPrimaryC,
    surface2: DarkTokens.surface2,
    surface3: DarkTokens.surface3,
    text2: DarkTokens.text2,
    border: DarkTokens.border,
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
    primary: dark ? DarkTokens.primary : LearningColors.green,
    // dark mode: white on the lighter dark-mode primary is 3.57:1 → use the dark background colour (5.17:1)
    onPrimary: dark ? DarkTokens.bg : LightTokens.onPrimary,
    primaryContainer: dark ? DarkTokens.primaryC : LearningColors.mint,
    onPrimaryContainer: dark ? DarkTokens.onPrimaryC : LightTokens.onPrimaryC,
    secondary: dark ? DarkTokens.success : LightTokens.success,
    onSecondary:
        dark ? DarkTokens.bg : Colors.white, // dark: 6.57:1 (white was 2.81:1)
    tertiary: dark ? DarkTokens.reward : LightTokens.reward,
    onTertiary:
        dark ? DarkTokens.bg : LightTokens.text, // white on gold would be < 3:1
    error: dark
        ? DarkTokens.onErrorC
        : LightTokens.error, // dark: error text 9.54:1 on surface (was 4.11:1)
    onError: dark ? DarkTokens.bg : Colors.white,
    surface: dark ? DarkTokens.surface : LightTokens.surface,
    onSurface: dark ? DarkTokens.text : LightTokens.text,
    onSurfaceVariant: dark ? DarkTokens.text2 : LightTokens.text2,
    outline: dark ? DarkTokens.borderStrong : LightTokens.borderStrong,
    outlineVariant: dark ? DarkTokens.border : LightTokens.border,
    surfaceContainerHighest: dark ? DarkTokens.surface2 : LightTokens.surface2,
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
    scaffoldBackgroundColor: dark ? DarkTokens.bg : LearningColors.warm,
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
        backgroundColor: dark ? DarkTokens.bg : LearningColors.warm,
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
        fontWeight: weight,
        color: Theme.of(context).colorScheme.onSurface);
