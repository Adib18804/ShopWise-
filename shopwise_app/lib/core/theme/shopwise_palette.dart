import 'package:flutter/material.dart';

/// Theme-aware ShopWise brand tokens used by screens instead of fixed light
/// colours. Keeps status colours vivid in both themes.
@immutable
class ShopWisePalette extends ThemeExtension<ShopWisePalette> {
  const ShopWisePalette({
    required this.primary,
    required this.primaryLight,
    required this.primaryDark,
    required this.accent,
    required this.accentLight,
    required this.accentDark,
    required this.background,
    required this.surface,
    required this.surfaceVariant,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.textOnPrimary,
    required this.textOnAccent,
    required this.border,
    required this.divider,
    required this.success,
    required this.error,
    required this.warning,
    required this.info,
    required this.riskCritical,
    required this.riskHigh,
    required this.riskMedium,
    required this.riskWarning,
    required this.riskLow,
    required this.riskNormal,
    required this.disabled,
    required this.overlay,
    required this.cardShadow,
    required this.secondary,
    required this.secondaryLight,
    required this.secondaryDark,
    required this.cardBackground,
    required this.surfaceVariantOld,
    required this.primaryGradient,
    required this.accentGradient,
    required this.successGradient,
    required this.warningGradient,
    required this.errorGradient,
  });

  final Color primary, primaryLight, primaryDark;
  final Color accent, accentLight, accentDark;
  final Color background, surface, surfaceVariant;
  final Color textPrimary, textSecondary, textDisabled;
  final Color textOnPrimary, textOnAccent;
  final Color border, divider;
  final Color success, error, warning, info;
  final Color riskCritical,
      riskHigh,
      riskMedium,
      riskWarning,
      riskLow,
      riskNormal;
  final Color disabled, overlay, cardShadow;
  final Color secondary, secondaryLight, secondaryDark;
  final Color cardBackground, surfaceVariantOld;
  final LinearGradient primaryGradient, accentGradient, successGradient;
  final LinearGradient warningGradient, errorGradient;

  static const light = ShopWisePalette(
    primary: Color(0xFF176369),
    primaryLight: Color(0xFF2A8A91),
    primaryDark: Color(0xFF0E4347),
    accent: Color(0xFFEA7D1C),
    accentLight: Color(0xFFFF9D46),
    accentDark: Color(0xFFC06012),
    background: Color(0xFFF8F9FA),
    surface: Color(0xFFFFFFFF),
    surfaceVariant: Color(0xFFF1F4F4),
    textPrimary: Color(0xFF202B2C),
    textSecondary: Color(0xFF687476),
    textDisabled: Color(0xFFADB8BA),
    textOnPrimary: Colors.white,
    textOnAccent: Colors.white,
    border: Color(0xFFE5E9EA),
    divider: Color(0xFFE5E9EA),
    success: Color(0xFF2E8B68),
    error: Color(0xFFD64545),
    warning: Color(0xFFD99A24),
    info: Color(0xFF176369),
    riskCritical: Color(0xFFD64545),
    riskHigh: Color(0xFFEA7D1C),
    riskMedium: Color(0xFFD99A24),
    riskWarning: Color(0xFFF0C060),
    riskLow: Color(0xFF2E8B68),
    riskNormal: Color(0xFF2E8B68),
    disabled: Color(0xFFE5E9EA),
    overlay: Color(0x0A000000),
    cardShadow: Color(0x14000000),
    secondary: Color(0xFF2A8A91),
    secondaryLight: Color(0xFF4DABB2),
    secondaryDark: Color(0xFF0E4347),
    cardBackground: Colors.white,
    surfaceVariantOld: Color(0xFFF1F4F4),
    primaryGradient:
        LinearGradient(colors: [Color(0xFF176369), Color(0xFF2A8A91)]),
    accentGradient:
        LinearGradient(colors: [Color(0xFFEA7D1C), Color(0xFFFF9D46)]),
    successGradient:
        LinearGradient(colors: [Color(0xFF2E8B68), Color(0xFF3DAA84)]),
    warningGradient:
        LinearGradient(colors: [Color(0xFFD99A24), Color(0xFFEFB84A)]),
    errorGradient:
        LinearGradient(colors: [Color(0xFFD64545), Color(0xFFE87070)]),
  );

  static const dark = ShopWisePalette(
    primary: Color(0xFF64B6BC),
    primaryLight: Color(0xFF8BD3D7),
    primaryDark: Color(0xFF176369),
    accent: Color(0xFFFFA34D),
    accentLight: Color(0xFFFFBD7D),
    accentDark: Color(0xFFEA7D1C),
    background: Color(0xFF101516),
    surface: Color(0xFF151B1C),
    surfaceVariant: Color(0xFF202A2B),
    textPrimary: Color(0xFFF1F5F5),
    textSecondary: Color(0xFFB4C0C1),
    textDisabled: Color(0xFF7F8D8F),
    textOnPrimary: Color(0xFF102021),
    textOnAccent: Color(0xFF251505),
    border: Color(0xFF344143),
    divider: Color(0xFF344143),
    success: Color(0xFF62C99C),
    error: Color(0xFFFF7777),
    warning: Color(0xFFF1BD58),
    info: Color(0xFF79C9CE),
    riskCritical: Color(0xFFFF7777),
    riskHigh: Color(0xFFFFA34D),
    riskMedium: Color(0xFFF1BD58),
    riskWarning: Color(0xFFFFD476),
    riskLow: Color(0xFF62C99C),
    riskNormal: Color(0xFF62C99C),
    disabled: Color(0xFF344143),
    overlay: Color(0x33000000),
    cardShadow: Color(0x66000000),
    secondary: Color(0xFF8BD3D7),
    secondaryLight: Color(0xFF9DE0E3),
    secondaryDark: Color(0xFF176369),
    cardBackground: Color(0xFF151B1C),
    surfaceVariantOld: Color(0xFF202A2B),
    primaryGradient:
        LinearGradient(colors: [Color(0xFF176369), Color(0xFF2A8A91)]),
    accentGradient:
        LinearGradient(colors: [Color(0xFFEA7D1C), Color(0xFFFF9D46)]),
    successGradient:
        LinearGradient(colors: [Color(0xFF246F55), Color(0xFF3DAA84)]),
    warningGradient:
        LinearGradient(colors: [Color(0xFF9D6D16), Color(0xFFEFB84A)]),
    errorGradient:
        LinearGradient(colors: [Color(0xFF9E3030), Color(0xFFE87070)]),
  );

  @override
  ShopWisePalette copyWith({
    Color? primary,
    Color? primaryLight,
    Color? primaryDark,
    Color? accent,
    Color? accentLight,
    Color? accentDark,
    Color? background,
    Color? surface,
    Color? surfaceVariant,
    Color? textPrimary,
    Color? textSecondary,
    Color? textDisabled,
    Color? textOnPrimary,
    Color? textOnAccent,
    Color? border,
    Color? divider,
    Color? success,
    Color? error,
    Color? warning,
    Color? info,
    Color? riskCritical,
    Color? riskHigh,
    Color? riskMedium,
    Color? riskWarning,
    Color? riskLow,
    Color? riskNormal,
    Color? disabled,
    Color? overlay,
    Color? cardShadow,
    Color? secondary,
    Color? secondaryLight,
    Color? secondaryDark,
    Color? cardBackground,
    Color? surfaceVariantOld,
    LinearGradient? primaryGradient,
    LinearGradient? accentGradient,
    LinearGradient? successGradient,
    LinearGradient? warningGradient,
    LinearGradient? errorGradient,
  }) =>
      ShopWisePalette(
        primary: primary ?? this.primary,
        primaryLight: primaryLight ?? this.primaryLight,
        primaryDark: primaryDark ?? this.primaryDark,
        accent: accent ?? this.accent,
        accentLight: accentLight ?? this.accentLight,
        accentDark: accentDark ?? this.accentDark,
        background: background ?? this.background,
        surface: surface ?? this.surface,
        surfaceVariant: surfaceVariant ?? this.surfaceVariant,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        textDisabled: textDisabled ?? this.textDisabled,
        textOnPrimary: textOnPrimary ?? this.textOnPrimary,
        textOnAccent: textOnAccent ?? this.textOnAccent,
        border: border ?? this.border,
        divider: divider ?? this.divider,
        success: success ?? this.success,
        error: error ?? this.error,
        warning: warning ?? this.warning,
        info: info ?? this.info,
        riskCritical: riskCritical ?? this.riskCritical,
        riskHigh: riskHigh ?? this.riskHigh,
        riskMedium: riskMedium ?? this.riskMedium,
        riskWarning: riskWarning ?? this.riskWarning,
        riskLow: riskLow ?? this.riskLow,
        riskNormal: riskNormal ?? this.riskNormal,
        disabled: disabled ?? this.disabled,
        overlay: overlay ?? this.overlay,
        cardShadow: cardShadow ?? this.cardShadow,
        secondary: secondary ?? this.secondary,
        secondaryLight: secondaryLight ?? this.secondaryLight,
        secondaryDark: secondaryDark ?? this.secondaryDark,
        cardBackground: cardBackground ?? this.cardBackground,
        surfaceVariantOld: surfaceVariantOld ?? this.surfaceVariantOld,
        primaryGradient: primaryGradient ?? this.primaryGradient,
        accentGradient: accentGradient ?? this.accentGradient,
        successGradient: successGradient ?? this.successGradient,
        warningGradient: warningGradient ?? this.warningGradient,
        errorGradient: errorGradient ?? this.errorGradient,
      );

  @override
  ShopWisePalette lerp(ThemeExtension<ShopWisePalette>? other, double t) =>
      other is ShopWisePalette && t >= 0.5 ? other : this;
}

extension ShopWisePaletteContext on BuildContext {
  ShopWisePalette get shopColors =>
      Theme.of(this).extension<ShopWisePalette>()!;
}
