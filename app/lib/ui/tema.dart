import 'package:flutter/material.dart';

/// Cores do aplicativo (as mesmas do SIGFrota, de onde ele veio).
const corMarca = Color(0xFF0F3D7A);
const corMarcaClara = Color(0xFF1B4E91);
const corMarcaSuave = Color(0xFFE7ECF4);
const corDestaque = Color(0xFFF97316);
const corFundo = Color(0xFFF8FAFC);
const corTexto = Color(0xFF0F172A);
const corTextoSuave = Color(0xFF64748B);
const corBorda = Color(0xFFE2E8F0);

ThemeData temaPharos() {
  final cores = ColorScheme.fromSeed(seedColor: corMarca).copyWith(
    primary: corMarca,
    onPrimary: Colors.white,
    secondary: corDestaque,
    surface: Colors.white,
    onSurface: corTexto,
  );
  final borda = OutlineInputBorder(
    borderRadius: BorderRadius.circular(8),
    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: cores,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: corFundo,
    appBarTheme: const AppBarTheme(
      backgroundColor: corMarca,
      foregroundColor: Colors.white,
      elevation: 2,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: corBorda),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: borda,
      enabledBorder: borda,
      focusedBorder: borda.copyWith(
        borderSide: const BorderSide(color: corMarca, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w600,
          fontSize: 15,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}
