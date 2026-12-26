import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Paleta de AquaUNI: verde casi negro, superficies grafito,
/// acento lima (planta sana) y azul agua. Inspirada en dashboards agro premium.
class C {
  static const bg = Color(0xFF0A0F0B);
  static const surface = Color(0xFF121813);
  static const surface2 = Color(0xFF1A221C);
  static const surface3 = Color(0xFF222C25);
  static const stroke = Color(0x14FFFFFF);
  static const strokeStrong = Color(0x26FFFFFF);
  static const lime = Color(0xFFC8F169);
  static const limeDeep = Color(0xFF223212);
  static const green = Color(0xFF4FA36C);
  static const water = Color(0xFF7CC8F2);
  static const waterDeep = Color(0xFF12293A);
  static const amber = Color(0xFFF4B740);
  static const red = Color(0xFFEF6A5B);
  static const text = Color(0xFFF2F5F1);
  static const muted = Color(0xFF8D998F);
  static const faint = Color(0xFF5E6A61);
}

TextStyle tx(double size,
        {FontWeight w = FontWeight.w500,
        Color c = C.text,
        double ls = 0,
        double? h}) =>
    GoogleFonts.manrope(
        fontSize: size, fontWeight: w, color: c, letterSpacing: ls, height: h);

ThemeData buildTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: C.bg,
    colorScheme: const ColorScheme.dark(
      primary: C.lime,
      onPrimary: Colors.black,
      secondary: C.water,
      surface: C.surface,
      onSurface: C.text,
      error: C.red,
    ),
  );
  return base.copyWith(
    textTheme: GoogleFonts.manropeTextTheme(base.textTheme)
        .apply(bodyColor: C.text, displayColor: C.text),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: C.surface3,
      contentTextStyle: tx(14),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}

/// Estilo de los campos de texto (Ajustes).
InputDecoration campo(String etiqueta) => InputDecoration(
      labelText: etiqueta,
      filled: true,
      fillColor: C.surface2,
      labelStyle: tx(13, c: C.muted),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: C.stroke)),
      focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: C.lime)),
    );

/// Color de la humedad del suelo segun la zona.
Color colorHumedad(int h, int umbral, {bool sensorMal = false}) {
  if (sensorMal) return C.faint;
  if (h < umbral) return C.amber;
  if (h < 60) return C.lime;
  return C.water;
}

String zonaHumedad(int h, int umbral, {bool sensorMal = false}) {
  if (sensorMal) return 'Sin lectura';
  if (h < umbral) return 'Seca';
  if (h < 60) return 'Adecuada';
  return 'Húmeda';
}
