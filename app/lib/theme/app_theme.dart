import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const Color lookupInk = Color(0xFF1F2937);
const Color lookupDeep = Color(0xFF134E4A);
const Color lookupNavy = Color(0xFFF3F4F6);
const Color lookupSurface = Color(0xFFFFFFFF);
const Color lookupCard = Color(0xFFFFFFFF);
const Color lookupLine = Color(0xFFE5E7EB);
const Color lookupLime = Color(0xFF0F766E);
const Color lookupGold = Color(0xFFDCA028);
const Color lookupCream = Color(0xFF1F2937);
const Color lookupMint = Color(0xFF0F766E);
const Color lookupMuted = Color(0xFF6B7280);
const Color lookupOnLime = Color(0xFFFFFFFF);

ThemeData buildLookupTheme() {
  const scheme = ColorScheme.light(
    primary: lookupLime,
    onPrimary: lookupOnLime,
    secondary: lookupGold,
    onSecondary: lookupOnLime,
    surface: lookupSurface,
    onSurface: lookupInk,
    error: Color(0xFFDC2626),
    outline: lookupLine,
  );

  final baseText = ThemeData(brightness: Brightness.light).textTheme.apply(
    fontFamily: 'Segoe UI',
    bodyColor: lookupInk,
    displayColor: lookupInk,
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: lookupNavy,
    // Do not set ThemeData.fontFamily — on Web that replaces MaterialIcons
    // and every Icon becomes a boxed X.
    textTheme: baseText,
    iconTheme: const IconThemeData(color: lookupInk),
    actionIconTheme: const ActionIconThemeData(),
    appBarTheme: const AppBarTheme(
      backgroundColor: lookupNavy,
      foregroundColor: lookupInk,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: lookupCard,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: lookupLine),
      ),
    ),
    dividerColor: lookupLine,
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: lookupSurface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: lookupLine),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: lookupLine),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: lookupLime, width: 1.6),
      ),
      hintStyle: const TextStyle(color: lookupMuted),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return lookupLime;
        return lookupSurface;
      }),
      checkColor: const WidgetStatePropertyAll(lookupOnLime),
      side: const BorderSide(color: lookupMuted, width: 1.4),
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: lookupLime,
      thumbColor: lookupLime,
      inactiveTrackColor: lookupLine,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: lookupLime,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: lookupLime,
        foregroundColor: lookupOnLime,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: lookupLime,
      foregroundColor: lookupOnLime,
      elevation: 2,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: lookupSurface,
      elevation: 0,
      indicatorColor: lookupLime.withValues(alpha: 0.12),
      iconTheme: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return IconThemeData(color: selected ? lookupLime : lookupMuted, size: 24);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const TextStyle(color: lookupLime, fontWeight: FontWeight.w700);
        }
        return const TextStyle(color: lookupMuted);
      }),
    ),
  );
}
