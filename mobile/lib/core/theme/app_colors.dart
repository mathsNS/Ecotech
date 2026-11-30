import 'package:flutter/material.dart';

/// Paleta semântica do aplicativo EcoTech em sRGB.
class AppColors {
  AppColors._();

  // Marca
  static const primary = Color(0xFF2F6A48);
  static const primaryLight = Color(0xFF469A6A);
  static const primaryDark = Color(0xFF17482D);
  static const secondary = Color(0xFFE1F2E6);
  static const accent = primaryLight;

  // Gradiente hero (cartões de destaque verde)
  static const gradientStart = Color(0xFF479268);
  static const gradientMid = Color(0xFF2D7652);
  static const gradientEnd = Color(0xFF195437);

  // Tipografia
  static const textDark = Color(0xFF0F1215);
  static const textLight = Color(0xFF585E66);
  static const textMuted = Color(0xFF90979D);

  // Superfícies e bordas
  static const background = Color(0xFFFFFFFF);
  static const canvas = Color(0xFFF8FAFC);
  static const backgroundAlt = canvas;
  static const surfaceSubtle = Color(0xFFF4F8F5);
  static const border = Color(0xFFE1E4E8);
  static const navBorder = Color(0xFFDDE1E4);
  static const navInactive = Color(0xFF56606A);
  static const navSelectedPill = Color(0xFFEAF3EE);
  static const cardShadow = Color(0x0E000000);

  // Rodapé escuro
  static const darkFooter = Color(0xFF101315);
  static const footerText = Color(0xFFCCD0CE);
  static const footerMuted = Color(0xFF9CA3A0);

  // Recompensas / destaque dourado
  static const gold = Color(0xFFFFD574);
  static const goldSoft = Color(0xFFFFF5D6);
  static const goldBorder = Color(0xFFFFDF8A);
  static const goldText = Color(0xFF6B4A00);

  // Semântica e status
  static const badgeRed = Color(0xFFE30620);
  static const error = Color(0xFFEF4444);
  static const errorSoft = Color(0xFFFBE4E4);
  static const errorText = Color(0xFF9F3030);
  static const success = Color(0xFF10B981);
  static const successSoft = Color(0xFFE3F1EA);
  static const successText = Color(0xFF23774E);
  static const warning = Color(0xFFF59E0B);
  static const warningSoft = Color(0xFFFFF0C9);
  static const warningText = Color(0xFF7A5200);
}
