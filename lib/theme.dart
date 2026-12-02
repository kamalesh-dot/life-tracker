import 'package:flutter/material.dart';

const kOrange = Color(0xFFFF8A3D);
const kOrangeDim = Color(0xFF5A3418);
const kBg = Color(0xFF191919);
const kSurface = Color(0xFF202020);
const kCard = Color(0xFF252525);
const kBorder = Color(0xFF2F2F2F);
const kGreen = Color(0xFF4CAF7A);
const kRed = Color(0xFFE5534B);
const kYellow = Color(0xFFFFCA28);
const kBlue = Color(0xFF42A5F5);
const kMuted = Color(0xFF9B9B9B);
const kText = Color(0xFFEDEDED);

const palette = <int>[
  0xFFFF8A3D, 0xFF4CAF7A, 0xFF42A5F5, 0xFFAB47BC, 0xFFEC407A,
  0xFFFFCA28, 0xFF26A69A, 0xFFEF5350, 0xFF5C6BC0, 0xFF8D6E63,
];

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kOrange, brightness: Brightness.dark).copyWith(
    primary: kOrange,
    onPrimary: Colors.black,
    secondary: kOrange,
    surface: kSurface,
    onSurface: kText,
    error: kRed,
  );
  const radius = BorderRadius.all(Radius.circular(14));
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBg,
    canvasColor: kBg,
    dividerColor: kBorder,
    appBarTheme: const AppBarTheme(
      backgroundColor: kBg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: kText),
    ),
    cardTheme: const CardTheme(
      color: kCard,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: radius, side: BorderSide(color: kBorder)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: kSurface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: kOrange.withOpacity(0.18),
      iconTheme: WidgetStateProperty.resolveWith((s) =>
          IconThemeData(color: s.contains(WidgetState.selected) ? kOrange : kMuted)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
          color: s.contains(WidgetState.selected) ? kOrange : kMuted)),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: kOrange,
      foregroundColor: Colors.black,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: kCard,
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: kBorder)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: kBorder)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: kOrange)),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? kOrange : Colors.transparent),
      checkColor: const WidgetStatePropertyAll(Colors.black),
      side: const BorderSide(color: kMuted, width: 1.5),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: kCard,
      selectedColor: kOrange.withOpacity(0.25),
      side: const BorderSide(color: kBorder),
      labelStyle: const TextStyle(color: kText),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dialogTheme: const DialogTheme(backgroundColor: kSurface, surfaceTintColor: Colors.transparent),
    bottomSheetTheme: const BottomSheetThemeData(backgroundColor: kSurface, surfaceTintColor: Colors.transparent),
    popupMenuTheme: const PopupMenuThemeData(color: kSurface, surfaceTintColor: Colors.transparent),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, backgroundColor: kCard, contentTextStyle: TextStyle(color: kText)),
    listTileTheme: const ListTileThemeData(iconColor: kMuted),
    sliderTheme: const SliderThemeData(activeTrackColor: kOrange, thumbColor: kOrange),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: kOrange, linearTrackColor: kBorder),
  );
}

Color scoreColor(double score, {int threshold = 70}) {
  if (score >= 100) return kGreen;
  if (score >= threshold) return const Color(0xFF9CCC65);
  if (score > 0) return kOrange;
  return kRed;
}
