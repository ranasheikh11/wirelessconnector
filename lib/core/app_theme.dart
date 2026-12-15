import 'package:flutter/material.dart';

/// Colour tokens. One accent, warm-neutral greys, no gradients.
class AppColors {
  static const bg = Color(0xFF141517);
  static const panel = Color(0xFF1A1B1E);
  static const raised = Color(0xFF232428);
  static const hover = Color(0xFF2A2B30);
  static const line = Color(0xFF303237);

  static const accent = Color(0xFF4ADE9B);
  static const onAccent = Color(0xFF06231A);
  static const accentSoft = Color(0x264ADE9B);

  static const danger = Color(0xFFF4685F);
  static const warn = Color(0xFFF2B84B);

  static const text = Color(0xFFEDEDEF);
  static const textMuted = Color(0xFF9C9EA6);
  static const textFaint = Color(0xFF686A72);

  // Kept for older call sites.
  static const surface = panel;
  static const surfaceAlt = raised;
  static const border = line;
  static const error = danger;
  static const connected = accent;
  static const textPrimary = text;
  static const textSecondary = textMuted;
  static const textTertiary = textFaint;
  static const sidebarBg = panel;
}

class AppTheme {
  /// System UI fonts: SF Pro on macOS, Segoe UI on Windows, Roboto/Ubuntu on
  /// Linux. Nothing is downloaded at runtime.
  static const fontFallback = ['SF Pro Text', 'Segoe UI', 'Roboto', 'Ubuntu', 'Helvetica Neue', 'Arial'];

  static ThemeData get dark {
    const scheme = ColorScheme.dark(
      primary: AppColors.accent,
      onPrimary: AppColors.onAccent,
      surface: AppColors.panel,
      onSurface: AppColors.text,
      error: AppColors.danger,
    );
    TextStyle t(double size, FontWeight w, Color c) =>
        TextStyle(fontSize: size, fontWeight: w, color: c, height: 1.35, fontFamilyFallback: fontFallback);

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      canvasColor: AppColors.panel,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: AppColors.hover,
      fontFamilyFallback: fontFallback,
      textTheme: TextTheme(
        headlineSmall: t(20, FontWeight.w600, AppColors.text),
        titleMedium: t(14, FontWeight.w600, AppColors.text),
        titleSmall: t(13, FontWeight.w600, AppColors.text),
        bodyLarge: t(14, FontWeight.w400, AppColors.text),
        bodyMedium: t(13, FontWeight.w400, AppColors.textMuted),
        bodySmall: t(12, FontWeight.w400, AppColors.textMuted),
        labelLarge: t(13, FontWeight.w500, AppColors.text),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.line, thickness: 1, space: 1),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.line),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppColors.raised,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: AppColors.line),
        ),
        textStyle: t(12, FontWeight.w400, AppColors.text),
        waitDuration: const Duration(milliseconds: 500),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.all(AppColors.line),
        radius: const Radius.circular(4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.raised,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        hintStyle: t(13, FontWeight.w400, AppColors.textFaint),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.accent, width: 1.2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          textStyle: t(13, FontWeight.w600, AppColors.onAccent),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          minimumSize: const Size(0, 38),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          side: const BorderSide(color: AppColors.line),
          textStyle: t(13, FontWeight.w500, AppColors.text),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.textMuted,
          textStyle: t(13, FontWeight.w500, AppColors.textMuted),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    );
  }
}
