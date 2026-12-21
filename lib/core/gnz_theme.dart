import 'package:flutter/material.dart';

class GnzTheme {
  static const bgCanvas = Color(0xFF070A12);
  static const surface = Color(0xFF0D1220);
  static const surfaceElevated = Color(0xFF141B2D);
  static const accent = Color(0xFF38BDF8);
  static const indigo = Color(0xFF6366F1);
  static const purple = Color(0xFFA855F7);
  static const aqua = Color(0xFF22D3EE);
  static const genesisCore = Color(0xFF0B1020);
  static const verifiedBlue = Color(0xFF38BDF8);
  static const secretEmerald = Color(0xFF10B981);

  static ThemeData build({String themeKey = 'default'}) {
    final primary = switch (themeKey) {
      'indigo' => indigo,
      'emerald' => secretEmerald,
      _ => accent,
    };

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bgCanvas,
      colorScheme: ColorScheme.dark(
        primary: primary,
        secondary: indigo,
        surface: surface,
        onPrimary: const Color(0xFF04101C),
        onSurface: const Color(0xFFF1F5F9),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: Color(0xFFF1F5F9),
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.white.withOpacity(0.08)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceElevated,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
      ),
    );
  }
}
