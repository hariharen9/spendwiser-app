import 'package:flutter/material.dart';

import '../../../data/models/app_settings.dart';
import '../app_colors.dart';
import 'app_skin.dart';
import 'spend_skin.dart';

/// Central registry that builds the active [SpendSkin] and [SpendColors]
/// from [AppSettings].
abstract final class SkinRegistry {
  static const neoYellow = Color(0xFFFFE14D);
  static const neoPink = Color(0xFFFF8FB8);
  static const neoMint = Color(0xFF7BE0B0);
  static const neoBlue = Color(0xFF7FB5FF);
  static const neoOrange = Color(0xFFFF9A4A);
  static const neoLilacBg = Color(0xFFECE8FF);
  static const neoInk = Color(0xFF14110F);

  static const neoPalette = <Color>[
    neoYellow,
    neoPink,
    neoMint,
    neoBlue,
    neoOrange,
  ];

  static SpendSkin resolve({
    required AppSkinId skinId,
    required bool dark,
    required Color accent,
    required AppFontMode font,
  }) {
    return switch (skinId) {
      AppSkinId.classic => _buildClassic(
        dark: dark,
        accent: accent,
        font: font,
      ),
      AppSkinId.neobrutalism => _buildNeobrutalism(
        dark: dark,
        accent: accent,
        font: font,
      ),
    };
  }

  static SpendSkin _buildClassic({
    required bool dark,
    required Color accent,
    required AppFontMode font,
  }) {
    final normalizedAccent = AppColors.normalizeAccent(accent);
    final secondary = AppColors.accentSecondary(normalizedAccent);
    final shadow = dark
        ? Colors.black.withValues(alpha: 0.38)
        : const Color(0xFF463714).withValues(alpha: 0.16);

    final bodyFamily = switch (font) {
      AppFontMode.dmSans => 'DMSans',
      AppFontMode.serif => 'InstrumentSerif',
      AppFontMode.mono => 'monospace',
    };
    final displayFamily = switch (font) {
      AppFontMode.mono => 'monospace',
      _ => 'InstrumentSerif',
    };

    return SpendSkin(
      id: AppSkinId.classic,
      dark: dark,
      canvas: dark ? AppColors.bg : AppColors.lightBg,
      surface: dark ? AppColors.c1 : AppColors.lightC1,
      surfaceAlt: dark ? AppColors.c2 : AppColors.lightC2,
      ink: dark ? AppColors.tx : AppColors.lightTx,
      muted: dark ? AppColors.mu : AppColors.lightMu,
      border: dark ? AppColors.ln : AppColors.lightLn,
      primary: normalizedAccent,
      primarySecondary: secondary,
      onPrimary: AppColors.aci,
      danger: AppColors.co,
      positive: const Color(0xFF22C55E),
      warning: const Color(0xFFFFD23F),
      info: const Color(0xFF6EE7FF),
      shadowColor: shadow,
      bentoPalette: const [],
      bentoInk: neoInk,
      displayFont: displayFamily,
      bodyFont: bodyFamily,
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
      cardShadow: [
        BoxShadow(
          color: shadow,
          blurRadius: 36,
          spreadRadius: -22,
          offset: const Offset(0, 16),
        ),
      ],
      buttonShadow: [
        BoxShadow(
          color: normalizedAccent.withValues(alpha: 0.25),
          blurRadius: 30,
          spreadRadius: -12,
          offset: const Offset(0, 12),
        ),
      ],
      navShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.24),
          blurRadius: 26,
          offset: const Offset(0, 12),
          spreadRadius: -6,
        ),
      ],
      useBlur: true,
      useGradients: true,
      useAtmosphere: true,
      bentoLayout: false,
      pressMovesIntoShadow: false,
      chartBarOutlineWidth: 0,
      chartBarRadius: 6,
    );
  }

  static SpendSkin _buildNeobrutalism({
    required bool dark,
    required Color accent,
    required AppFontMode font,
  }) {
    // Default Classic Lime maps to Neobrutalism Yellow (#FFE14D); otherwise
    // respect the user's chosen accent color in a flat saturated role.
    final isDefaultClassicLime = accent.toARGB32() == AppColors.ac.toARGB32();
    final primary = isDefaultClassicLime ? neoYellow : accent;

    final bodyFamily = switch (font) {
      AppFontMode.dmSans => 'BricolageGrotesque',
      AppFontMode.serif => 'InstrumentSerif',
      AppFontMode.mono => 'monospace',
    };
    final displayFamily = switch (font) {
      AppFontMode.mono => 'monospace',
      AppFontMode.serif => 'InstrumentSerif',
      AppFontMode.dmSans => 'BricolageGrotesque',
    };

    final border = dark ? const Color(0xFFF5F2FF) : neoInk;
    final shadowColor = dark ? const Color(0xFF000000) : neoInk;
    const hardOffset = Offset(4, 4);

    return SpendSkin(
      id: AppSkinId.neobrutalism,
      dark: dark,
      canvas: dark ? const Color(0xFF14110F) : neoLilacBg,
      surface: dark ? const Color(0xFF211C28) : Colors.white,
      surfaceAlt: dark ? const Color(0xFF2E2738) : const Color(0xFFE1DAFC),
      ink: dark ? const Color(0xFFF7F4FF) : neoInk,
      muted: dark ? const Color(0xFFB8B0CC) : const Color(0xFF4F4944),
      border: border,
      primary: primary,
      primarySecondary: primary,
      onPrimary: neoInk,
      danger: const Color(0xFFFF5C4D),
      positive: neoMint,
      warning: neoYellow,
      info: neoBlue,
      shadowColor: shadowColor,
      bentoPalette: neoPalette,
      bentoInk: neoInk,
      displayFont: displayFamily,
      bodyFont: bodyFamily,
      displayWeight: FontWeight.w800,
      headingWeight: FontWeight.w800,
      bodyWeight: FontWeight.w500,
      labelWeight: FontWeight.w700,
      cardRadius: 16,
      heroRadius: 16,
      tileRadius: 14,
      buttonRadius: 16,
      inputRadius: 14,
      pillRadius: 99,
      sheetRadius: 22,
      dialogRadius: 16,
      borderWidth: 3,
      thinBorderWidth: 2.5,
      shadowOffset: hardOffset,
      smallShadowOffset: const Offset(2, 2),
      cardShadow: [
        BoxShadow(
          color: shadowColor,
          offset: hardOffset,
          blurRadius: 0,
          spreadRadius: 0,
        ),
      ],
      buttonShadow: [
        BoxShadow(
          color: shadowColor,
          offset: hardOffset,
          blurRadius: 0,
          spreadRadius: 0,
        ),
      ],
      navShadow: [
        BoxShadow(
          color: shadowColor,
          offset: const Offset(4, 4),
          blurRadius: 0,
          spreadRadius: 0,
        ),
      ],
      useBlur: false,
      useGradients: false,
      useAtmosphere: false,
      bentoLayout: true,
      pressMovesIntoShadow: true,
      chartBarOutlineWidth: 2.5,
      chartBarRadius: 4,
    );
  }
}
