import 'package:flutter/material.dart';

/// Estilo padronizado de selo de Tier (usado no Dashboard, Perfil e Gamificação).
class AppTierStyle {
  const AppTierStyle({
    required this.background,
    required this.foreground,
    required this.border,
  });

  final Color background;
  final Color foreground;
  final Color border;
}

/// Paleta semântica mobile-first do aplicativo EcoTech em sRGB.
class AppColors {
  AppColors._();

  // Marca (esmeralda com tint natural)
  static const primary = Color(0xFF1E6A43);
  static const primaryLight = Color(0xFF2F8558);
  static const primaryDark = Color(0xFF154B2D);
  static const secondary = Color(0xFFE6F0E9);
  static const avatarBg = Color(0xFFD5ECDC);
  static const accent = primaryLight;

  // Gradiente hero (cartões de destaque verde)
  static const gradientStart = Color(0xFF267B4F);
  static const gradientMid = Color(0xFF1E6A43);
  static const gradientEnd = Color(0xFF154B2D);

  // Tipografia (neutros com leve tint esverdeado)
  static const textDark = Color(0xFF18231B);
  static const textLight = Color(0xFF656E68);
  static const textMuted = Color(0xFF8E9791);

  // Superfícies, divisores e bordas suaves
  static const background = Color(0xFFFFFFFF);
  static const canvas = Color(0xFFF5F7F5);
  static const backgroundAlt = canvas;
  static const surfaceSubtle = Color(0xFFF5F7F5);
  static const divider = Color(0xFFEBEEE9);
  static const border = Color(0xFFE3E8E4);
  static const navBorder = Color(0xFFEAEEEB);
  static const navInactive = Color(0xFF656E68);
  static const navSelectedPill = Color(0xFFE6F0E9);
  static const cardShadow = Color(0x14154B2D);

  // Rodapé escuro
  static const darkFooter = Color(0xFF101315);
  static const footerText = Color(0xFFCCD0CE);
  static const footerMuted = Color(0xFF9CA3A0);

  // Recompensas / destaque dourado
  static const gold = Color(0xFFECD37B);
  static const goldSoft = Color(0xFFFCF3D6);
  static const goldBorder = Color(0xFFF2DFA0);
  static const goldText = Color(0xFF845F15);

  // Semântica e status
  static const badgeRed = Color(0xFFE30620);
  static const error = Color(0xFFEF4444);
  static const errorSoft = Color(0xFFFBE4E4);
  static const errorText = Color(0xFF9F3030);
  static const success = Color(0xFF10B981);
  static const successSoft = Color(0xFFE3F1EA);
  static const successText = Color(0xFF1E6A43);
  static const warning = Color(0xFFF59E0B);
  static const warningSoft = Color(0xFFFFF0C9);
  static const warningText = Color(0xFF7A5200);

  /// Retorna a paleta canônica para cada nível de Tier (consistente em todo o app).
  static AppTierStyle tierStyle(String tier) {
    final norm = tier.trim().toLowerCase();
    if (norm.contains('diamante')) {
      return const AppTierStyle(
        background: Color(0xFFE0F2FE),
        foreground: Color(0xFF0369A1),
        border: Color(0xFFBAE6FD),
      );
    }
    if (norm.contains('platina')) {
      return const AppTierStyle(
        background: Color(0xFFE0E8EE),
        foreground: Color(0xFF394A56),
        border: Color(0xFFC8D6E0),
      );
    }
    if (norm.contains('ouro')) {
      return const AppTierStyle(
        background: goldSoft,
        foreground: goldText,
        border: goldBorder,
      );
    }
    if (norm.contains('prata')) {
      return const AppTierStyle(
        background: Color(0xFFEAEEF2),
        foreground: Color(0xFF475569),
        border: Color(0xFFD2DAE2),
      );
    }
    return const AppTierStyle(
      background: Color(0xFFF6E7D8),
      foreground: Color(0xFF7C4A1D),
      border: Color(0xFFE5C7AA),
    );
  }
}
