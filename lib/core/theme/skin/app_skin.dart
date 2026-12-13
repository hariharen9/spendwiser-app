import 'package:flutter/material.dart';

enum AppSkinId {
  classic(
    id: 'classic',
    label: 'Classic',
    subtitle: 'Obsidian glass, serif & ambient glow',
    previewColors: [
      Color(0xFF09090B),
      Color(0xFF131317),
      Color(0xFFD4FF3A),
      Color(0xFFFF6B4A),
    ],
  ),
  neobrutalism(
    id: 'neobrutalism',
    label: 'Neobrutalism',
    subtitle: 'Lilac paper, 3px ink & hard shadows',
    previewColors: [
      Color(0xFFECE8FF),
      Color(0xFFFFE14D),
      Color(0xFFFF8FB8),
      Color(0xFF7BE0B0),
    ],
  );

  const AppSkinId({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.previewColors,
  });

  final String id;
  final String label;
  final String subtitle;
  final List<Color> previewColors;

  static AppSkinId fromId(String? raw) => AppSkinId.values.firstWhere(
    (skin) => skin.id == raw,
    orElse: () => AppSkinId.classic,
  );
}
