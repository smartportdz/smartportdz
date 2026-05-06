import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider extends ChangeNotifier {
  final String _themeKey = "is_dark_mode";
  bool _isDarkMode = true; // جعلنا الافتراضي داكن ليتناسب مع فخامة الألوان

  bool get isDarkMode => _isDarkMode;

  ThemeProvider() {
    _loadThemeFromPrefs();
  }

  void toggleTheme() async {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
    await _saveThemeToPrefs(_isDarkMode);
  }

  Future<void> _saveThemeToPrefs(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_themeKey, isDark);
  }

  Future<void> _loadThemeFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool(_themeKey) ?? true;
    notifyListeners();
  }

  // ============================================================
  // 🌲 DEEP EMERALD NOIR PALETTE (استنباط الألوان المعطاة)
  // ============================================================

  // Backgrounds & Surfaces
  static const Color bg        = Color(0xFF080F0F); // أسود بلمحة غابة
  static const Color surface   = Color(0xFF0D1A1A); // أفتح قليلاً للأسطح
  static const Color card      = Color(0xFF112020); // لون البطاقات
  static const Color border    = Color(0xFF1A3030); // الحدود الراقية

  // Accent Colors (Emerald System)
  static const Color emerald   = Color(0xFF10B981); // اللون الأساسي
  static const Color emeraldLt = Color(0xFF34D399); // للإضاءة
  static const Color emeraldDk = Color(0xFF059669); // للضغط والتركيز

  // Semantic
  static const Color warning   = Color(0xFFF59E0B);
  static const Color danger    = Color(0xFFEF4444);
  static const Color blue      = Color(0xFF3B82F6);

  // Typography
  static const Color textPrim  = Color(0xFFF0FDF4); // أبيض مخضرّ مريح
  static const Color textSec   = Color(0xFF6B7280); // رمادي هادئ
  static const Color textMid   = Color(0xFF9CA3AF); // رمادي متوسط

  // ============================================================
  // 🌙 DARK THEME (The Core Identity)
  // ============================================================
  ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: bg,

      colorScheme: const ColorScheme.dark(
        primary: emerald,
        onPrimary: bg,
        secondary: emeraldLt,
        surface: surface,
        background: bg,
        error: danger,
        onSurface: textPrim,
      ),

      // AppBar بلمسة زجاجية غامقة
      appBarTheme: const AppBarTheme(
        backgroundColor: bg,
        elevation: 0,
        centerTitle: true,
        foregroundColor: textPrim,
        surfaceTintColor: Colors.transparent,
      ),

      // بطاقات بحدود ناعمة جداً تبرز وسط السواد
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: border, width: 1),
        ),
      ),

      // أزرار تشع باللون الزمردي
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: emerald,
          foregroundColor: bg,
          elevation: 4,
          shadowColor: emerald.withOpacity(0.4),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),

      // مدخلات نصية (Inputs) غامقة وأنيقة
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.all(18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: emerald, width: 1.5),
        ),
        labelStyle: const TextStyle(color: textMid),
        hintStyle: const TextStyle(color: textSec),
      ),

      textTheme: const TextTheme(
        headlineMedium: TextStyle(color: textPrim, fontWeight: FontWeight.bold, letterSpacing: -0.5),
        bodyLarge: TextStyle(color: textPrim, fontSize: 16),
        bodyMedium: TextStyle(color: textMid),
        bodySmall: TextStyle(color: textSec),
      ),

      dividerTheme: const DividerThemeData(color: border, thickness: 1),
    );
  }

  // ============================================================
  // 🌞 LIGHT THEME (Inverted Emerald)
  // ============================================================
  ThemeData get lightTheme {
    // تم تصميم الوضع الفاتح ليكون هادئاً أيضاً بعيداً عن البياض الصارخ
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: const Color(0xFFF9FBFB), // أبيض بلمحة ثلجية

      colorScheme: const ColorScheme.light(
        primary: emeraldDk,
        secondary: emerald,
        surface: Colors.white,
        background: Color(0xFFF9FBFB),
      ),

      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.white,
        elevation: 0,
        foregroundColor: bg,
      ),

      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 2,
        shadowColor: Colors.black.withOpacity(0.05),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFFE5E7EB)),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: emeraldDk,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
    );
  }
}