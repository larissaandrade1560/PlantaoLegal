import 'package:flutter/material.dart';

/// Paleta do protótipo de alta fidelidade (Figma): visual escuro para uso
/// noturno, azul para calma/ações e vermelho para alerta de excesso.
class AppColors {
  const AppColors._();

  static const background = Color(0xFF0C0F14);
  static const panel = Color(0xFF151A21);
  static const panelAlt = Color(0xFF10141A);
  static const border = Color(0xFF262E38);
  static const muted = Color(0xFF7F8A97);
  static const text = Color(0xFFE6EAF0);
  static const blue = Color(0xFF4DA3FF);
  static const blueDark = Color(0xFF0E2238);
  static const orange = Color(0xFFF0883E);
  static const yellow = Color(0xFFD9A53B);
  static const green = Color(0xFF2EA043);
  static const greenBg = Color(0xFF0E2417);
  static const greenBorder = Color(0xFF1D4D2E);
  static const red = Color(0xFFE5484D);
  static const redBg = Color(0xFF2A1214);
}

class AppTheme {
  const AppTheme._();

  static const fontFamily = 'monospace';

  static ThemeData get dark {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
    );
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: const ColorScheme.dark(
        primary: AppColors.blue,
        onPrimary: Color(0xFF061423),
        secondary: AppColors.orange,
        surface: AppColors.panel,
        error: AppColors.red,
      ),
      textTheme: base.textTheme.apply(
        bodyColor: AppColors.text,
        displayColor: AppColors.text,
        fontFamily: fontFamily,
      ),
      dividerColor: AppColors.border,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.panel,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        hintStyle: const TextStyle(color: AppColors.muted, fontSize: 13),
        labelStyle: const TextStyle(color: AppColors.muted, fontSize: 13),
        prefixIconColor: AppColors.muted,
        suffixIconColor: AppColors.muted,
        border: _border(AppColors.border),
        enabledBorder: _border(AppColors.border),
        focusedBorder: _border(AppColors.blue),
        errorBorder: _border(AppColors.red),
        focusedErrorBorder: _border(AppColors.red),
        errorStyle: const TextStyle(color: AppColors.red, fontSize: 11),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.blue,
          foregroundColor: const Color(0xFF061423),
          disabledBackgroundColor: AppColors.blue.withValues(alpha: 0.4),
          minimumSize: const Size.fromHeight(50),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w800,
            letterSpacing: 2,
            fontSize: 13,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.text,
          minimumSize: const Size.fromHeight(44),
          side: const BorderSide(color: AppColors.border),
          backgroundColor: AppColors.panel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.2,
            fontSize: 11,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.blue,
          textStyle: const TextStyle(fontFamily: fontFamily, fontSize: 12),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: AppColors.panel,
        contentTextStyle: TextStyle(color: AppColors.text, fontSize: 12),
        behavior: SnackBarBehavior.floating,
      ),
      dialogTheme: const DialogThemeData(backgroundColor: AppColors.panel),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.panel,
      ),
    );
  }

  static OutlineInputBorder _border(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: BorderSide(color: c),
  );
}

/// Estilos de texto recorrentes do protótipo.
class AppText {
  const AppText._();

  /// Rótulo pequeno em caixa alta e espaçado ("ESTA SEMANA").
  static const label = TextStyle(
    color: AppColors.muted,
    fontSize: 9,
    letterSpacing: 1.6,
    fontWeight: FontWeight.w600,
  );

  static const value = TextStyle(
    color: AppColors.text,
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );

  static const title = TextStyle(
    color: AppColors.text,
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
  );

  static const small = TextStyle(color: AppColors.muted, fontSize: 10);
}
