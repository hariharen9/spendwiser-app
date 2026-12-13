import 'package:flutter/material.dart';

import 'app_skin.dart';

/// Complete visual token layer for a Spendwiser skin.
///
/// Screens and widgets read colors, typography, radii, borders, shadows,
/// motion, and layout flags from `context.skin` instead of hardcoding values.
@immutable
class SpendSkin extends ThemeExtension<SpendSkin> {
  const SpendSkin({
    required this.id,
    required this.dark,
    required this.canvas,
    required this.surface,
    required this.surfaceAlt,
    required this.ink,
    required this.muted,
    required this.border,
    required this.primary,
    required this.primarySecondary,
    required this.onPrimary,
    required this.danger,
    required this.positive,
    required this.warning,
    required this.info,
    required this.shadowColor,
    required this.bentoPalette,
    required this.bentoInk,
    required this.displayFont,
    required this.bodyFont,
    required this.displayWeight,
    required this.headingWeight,
    required this.bodyWeight,
    required this.labelWeight,
    required this.cardRadius,
    required this.heroRadius,
    required this.tileRadius,
    required this.buttonRadius,
    required this.inputRadius,
    required this.pillRadius,
    required this.sheetRadius,
    required this.dialogRadius,
    required this.borderWidth,
    required this.thinBorderWidth,
    required this.shadowOffset,
    required this.smallShadowOffset,
    required this.cardShadow,
    required this.buttonShadow,
    required this.navShadow,
    required this.useBlur,
    required this.useGradients,
    required this.useAtmosphere,
    required this.bentoLayout,
    required this.pressMovesIntoShadow,
    required this.chartBarOutlineWidth,
    required this.chartBarRadius,
  });

  final AppSkinId id;
  final bool dark;

  // Color roles
  final Color canvas;
  final Color surface;
  final Color surfaceAlt;
  final Color ink;
  final Color muted;
  final Color border;
  final Color primary;
  final Color primarySecondary;
  final Color onPrimary;
  final Color danger;
  final Color positive;
  final Color warning;
  final Color info;
  final Color shadowColor;
  final List<Color> bentoPalette;
  final Color bentoInk;

  // Typography roles
  final String displayFont;
  final String bodyFont;
  final FontWeight displayWeight;
  final FontWeight headingWeight;
  final FontWeight bodyWeight;
  final FontWeight labelWeight;

  // Radii
  final double cardRadius;
  final double heroRadius;
  final double tileRadius;
  final double buttonRadius;
  final double inputRadius;
  final double pillRadius;
  final double sheetRadius;
  final double dialogRadius;

  // Borders
  final double borderWidth;
  final double thinBorderWidth;

  // Shadows & depth
  final Offset shadowOffset;
  final Offset smallShadowOffset;
  final List<BoxShadow> cardShadow;
  final List<BoxShadow> buttonShadow;
  final List<BoxShadow> navShadow;

  // Skin behavior & rendering flags
  final bool useBlur;
  final bool useGradients;
  final bool useAtmosphere;
  final bool bentoLayout;
  final bool pressMovesIntoShadow;
  final double chartBarOutlineWidth;
  final double chartBarRadius;

  bool get isNeobrutalism => id == AppSkinId.neobrutalism;
  bool get isClassic => id == AppSkinId.classic;

  /// Picks a deterministic flat saturated fill for bento tiles in Neobrutalism,
  /// or returns [fallback] (usually [surface]) in Classic.
  Color bentoColor(int index, {Color? fallback}) {
    if (!bentoLayout || bentoPalette.isEmpty) return fallback ?? surface;
    return bentoPalette[index % bentoPalette.length];
  }

  /// Hard offset shadow helper for custom-sized elements (pills, toggles, chips).
  List<BoxShadow> hardShadow({Offset? offset, Color? color}) {
    if (!pressMovesIntoShadow) return const [];
    final o = offset ?? shadowOffset;
    return [
      BoxShadow(
        color: color ?? shadowColor,
        offset: o,
        blurRadius: 0,
        spreadRadius: 0,
      ),
    ];
  }

  @override
  SpendSkin copyWith({
    AppSkinId? id,
    bool? dark,
    Color? canvas,
    Color? surface,
    Color? surfaceAlt,
    Color? ink,
    Color? muted,
    Color? border,
    Color? primary,
    Color? primarySecondary,
    Color? onPrimary,
    Color? danger,
    Color? positive,
    Color? warning,
    Color? info,
    Color? shadowColor,
    List<Color>? bentoPalette,
    Color? bentoInk,
    String? displayFont,
    String? bodyFont,
    FontWeight? displayWeight,
    FontWeight? headingWeight,
    FontWeight? bodyWeight,
    FontWeight? labelWeight,
    double? cardRadius,
    double? heroRadius,
    double? tileRadius,
    double? buttonRadius,
    double? inputRadius,
    double? pillRadius,
    double? sheetRadius,
    double? dialogRadius,
    double? borderWidth,
    double? thinBorderWidth,
    Offset? shadowOffset,
    Offset? smallShadowOffset,
    List<BoxShadow>? cardShadow,
    List<BoxShadow>? buttonShadow,
    List<BoxShadow>? navShadow,
    bool? useBlur,
    bool? useGradients,
    bool? useAtmosphere,
    bool? bentoLayout,
    bool? pressMovesIntoShadow,
    double? chartBarOutlineWidth,
    double? chartBarRadius,
  }) => SpendSkin(
    id: id ?? this.id,
    dark: dark ?? this.dark,
    canvas: canvas ?? this.canvas,
    surface: surface ?? this.surface,
    surfaceAlt: surfaceAlt ?? this.surfaceAlt,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    border: border ?? this.border,
    primary: primary ?? this.primary,
    primarySecondary: primarySecondary ?? this.primarySecondary,
    onPrimary: onPrimary ?? this.onPrimary,
    danger: danger ?? this.danger,
    positive: positive ?? this.positive,
    warning: warning ?? this.warning,
    info: info ?? this.info,
    shadowColor: shadowColor ?? this.shadowColor,
    bentoPalette: bentoPalette ?? this.bentoPalette,
    bentoInk: bentoInk ?? this.bentoInk,
    displayFont: displayFont ?? this.displayFont,
    bodyFont: bodyFont ?? this.bodyFont,
    displayWeight: displayWeight ?? this.displayWeight,
    headingWeight: headingWeight ?? this.headingWeight,
    bodyWeight: bodyWeight ?? this.bodyWeight,
    labelWeight: labelWeight ?? this.labelWeight,
    cardRadius: cardRadius ?? this.cardRadius,
    heroRadius: heroRadius ?? this.heroRadius,
    tileRadius: tileRadius ?? this.tileRadius,
    buttonRadius: buttonRadius ?? this.buttonRadius,
    inputRadius: inputRadius ?? this.inputRadius,
    pillRadius: pillRadius ?? this.pillRadius,
    sheetRadius: sheetRadius ?? this.sheetRadius,
    dialogRadius: dialogRadius ?? this.dialogRadius,
    borderWidth: borderWidth ?? this.borderWidth,
    thinBorderWidth: thinBorderWidth ?? this.thinBorderWidth,
    shadowOffset: shadowOffset ?? this.shadowOffset,
    smallShadowOffset: smallShadowOffset ?? this.smallShadowOffset,
    cardShadow: cardShadow ?? this.cardShadow,
    buttonShadow: buttonShadow ?? this.buttonShadow,
    navShadow: navShadow ?? this.navShadow,
    useBlur: useBlur ?? this.useBlur,
    useGradients: useGradients ?? this.useGradients,
    useAtmosphere: useAtmosphere ?? this.useAtmosphere,
    bentoLayout: bentoLayout ?? this.bentoLayout,
    pressMovesIntoShadow: pressMovesIntoShadow ?? this.pressMovesIntoShadow,
    chartBarOutlineWidth: chartBarOutlineWidth ?? this.chartBarOutlineWidth,
    chartBarRadius: chartBarRadius ?? this.chartBarRadius,
  );

  @override
  SpendSkin lerp(ThemeExtension<SpendSkin>? other, double t) {
    if (other is! SpendSkin) return this;
    return t < 0.5 ? this : other;
  }
}

extension SpendSkinContext on BuildContext {
  SpendSkin get skin =>
      Theme.of(this).extension<SpendSkin>() ??
      SpendSkin(
        id: AppSkinId.classic,
        dark: true,
        canvas: const Color(0xFF09090B),
        surface: const Color(0xFF131317),
        surfaceAlt: const Color(0xFF1C1C22),
        ink: const Color(0xFFF4F1EA),
        muted: const Color(0xFF8B8883),
        border: const Color(0x12FFFFFF),
        primary: const Color(0xFFD4FF3A),
        primarySecondary: const Color(0xFF7DFF8A),
        onPrimary: const Color(0xFF0B0D02),
        danger: const Color(0xFFFF6B4A),
        positive: const Color(0xFF22C55E),
        warning: const Color(0xFFFFD23F),
        info: const Color(0xFF6EE7FF),
        shadowColor: Colors.black.withValues(alpha: 0.38),
        bentoPalette: const [],
        bentoInk: const Color(0xFF14110F),
        displayFont: 'InstrumentSerif',
        bodyFont: 'DMSans',
        displayWeight: FontWeight.w400,
        headingWeight: FontWeight.w400,
        bodyWeight: FontWeight.w400,
        labelWeight: FontWeight.w500,
        cardRadius: 22,
        heroRadius: 28,
        tileRadius: 16,
        buttonRadius: 18,
        inputRadius: 14,
        pillRadius: 99,
        sheetRadius: 30,
        dialogRadius: 24,
        borderWidth: 1,
        thinBorderWidth: 1,
        shadowOffset: Offset.zero,
        smallShadowOffset: Offset.zero,
        cardShadow: const [],
        buttonShadow: const [],
        navShadow: const [],
        useBlur: true,
        useGradients: true,
        useAtmosphere: true,
        bentoLayout: false,
        pressMovesIntoShadow: false,
        chartBarOutlineWidth: 0,
        chartBarRadius: 6,
      );
}
