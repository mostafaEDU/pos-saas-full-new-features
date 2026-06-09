import 'package:flutter/material.dart';

class AppTheme {
  AppTheme._();

  static const Color primary     = Color(0xFF4F52E5);
  static const Color primaryDark = Color(0xFF3636A3);
  static const Color surface     = Color(0xFFFFFFFF);
  static const Color background  = Color(0xFFF8F9FC);
  static const Color border      = Color(0xFFE5E7EB);
  static const Color textPrimary = Color(0xFF111827);
  static const Color textSecond  = Color(0xFF6B7280);
  static const Color success     = Color(0xFF10B981);
  static const Color warning     = Color(0xFFF59E0B);
  static const Color danger      = Color(0xFFEF4444);
  static const Color held        = Color(0xFF8B5CF6);

  static ThemeData get light {
    final base = ThemeData.light(useMaterial3: true);
    return base.copyWith(
      colorScheme: ColorScheme.fromSeed(
        seedColor: primary,
        brightness: Brightness.light,
        surface: surface,
      ),
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: textPrimary,
        ),
      ),
      cardTheme: CardTheme(
        color: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: border),
        ),
        margin: EdgeInsets.zero,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          side: const BorderSide(color: border),
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 15),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: primary, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      dividerTheme: const DividerThemeData(color: border, space: 1, thickness: 1),
    );
  }
}

// ── Shared text styles ────────────────────────────────────────────────────────

class AppText {
  static const h1 = TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: AppTheme.textPrimary);
  static const h2 = TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppTheme.textPrimary);
  static const h3 = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.textPrimary);
  static const body = TextStyle(fontSize: 14, color: AppTheme.textPrimary);
  static const small = TextStyle(fontSize: 12, color: AppTheme.textSecond);
  static const mono = TextStyle(fontSize: 13, fontFamily: 'monospace', color: AppTheme.textPrimary);
}

// ── Currency formatting ───────────────────────────────────────────────────────
// AFN, whole numbers only — no decimals anywhere

String formatAFN(int amount) => '؋ ${_formatNumber(amount)}';

String _formatNumber(int n) {
  // Add thousands separators: 1000 → 1,000
  final s = n.toString();
  final buf = StringBuffer();
  for (int i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return buf.toString();
}
