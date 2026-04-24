import 'package:flutter/material.dart';
import 'package:flutter_riverpod/legacy.dart';

enum AppThemeMode { light, carbon }

final themeProvider =
    StateNotifierProvider<ThemeNotifier, AppThemeMode>((ref) {
  return ThemeNotifier();
});

class ThemeNotifier extends StateNotifier<AppThemeMode> {
  ThemeNotifier() : super(AppThemeMode.light);

  void toggle() {
    state =
        state == AppThemeMode.light ? AppThemeMode.carbon : AppThemeMode.light;
  }

  void set(AppThemeMode mode) => state = mode;
}

/// IBM Carbon-inspired dark palette used for the "carbon" theme.
class CarbonPalette {
  static const Color gray100 = Color(0xFF161616); // page bg
  static const Color gray90 = Color(0xFF262626); // surface
  static const Color gray80 = Color(0xFF393939); // surface alt
  static const Color gray70 = Color(0xFF525252); // border
  static const Color gray50 = Color(0xFF8D8D8D); // muted text
  static const Color gray30 = Color(0xFFC6C6C6);
  static const Color gray10 = Color(0xFFF4F4F4); // on-dark
  static const Color blue60 = Color(0xFF0F62FE); // primary
  static const Color blue50 = Color(0xFF4589FF);
  static const Color red60 = Color(0xFFDA1E28); // error
}

ThemeData buildLightTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF3E8CFF),
    brightness: Brightness.light,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    visualDensity: VisualDensity.compact,
    popupMenuTheme: const PopupMenuThemeData(
      textStyle: TextStyle(fontSize: 12),
    ),
  );
}

ThemeData buildCarbonTheme() {
  const scheme = ColorScheme.dark(
    primary: CarbonPalette.blue60,
    onPrimary: Colors.white,
    primaryContainer: CarbonPalette.blue50,
    onPrimaryContainer: Colors.white,
    secondary: CarbonPalette.blue50,
    onSecondary: Colors.white,
    surface: CarbonPalette.gray100,
    onSurface: CarbonPalette.gray10,
    surfaceContainerHighest: CarbonPalette.gray80,
    surfaceContainerHigh: CarbonPalette.gray90,
    surfaceContainer: CarbonPalette.gray90,
    surfaceContainerLow: CarbonPalette.gray100,
    outline: CarbonPalette.gray70,
    outlineVariant: CarbonPalette.gray70,
    error: CarbonPalette.red60,
    onError: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: CarbonPalette.gray100,
    canvasColor: CarbonPalette.gray100,
    dividerColor: CarbonPalette.gray70,
    visualDensity: VisualDensity.compact,
    textTheme: ThemeData.dark().textTheme.apply(
          bodyColor: CarbonPalette.gray10,
          displayColor: CarbonPalette.gray10,
        ),
    iconTheme: const IconThemeData(color: CarbonPalette.gray10),
    popupMenuTheme: const PopupMenuThemeData(
      color: CarbonPalette.gray90,
      textStyle: TextStyle(fontSize: 12, color: CarbonPalette.gray10),
    ),
    dividerTheme: const DividerThemeData(color: CarbonPalette.gray70),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: CarbonPalette.gray80,
      border: OutlineInputBorder(
        borderSide: const BorderSide(color: CarbonPalette.gray70),
        borderRadius: BorderRadius.circular(4),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: CarbonPalette.gray70),
        borderRadius: BorderRadius.circular(4),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: const BorderSide(color: CarbonPalette.blue60, width: 1.5),
        borderRadius: BorderRadius.circular(4),
      ),
      labelStyle: const TextStyle(color: CarbonPalette.gray30, fontSize: 11),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: CarbonPalette.blue60,
        foregroundColor: Colors.white,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: CarbonPalette.blue60,
        foregroundColor: Colors.white,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: CarbonPalette.gray10),
    ),
  );
}
