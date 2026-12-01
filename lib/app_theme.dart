import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'services/app_settings_service.dart';

// Dynamic color helpers
Color get appPrimary => AppSettingsService.accentColorNotifier.value;
Color get appPrimaryDark {
  final hsv = HSVColor.fromColor(appPrimary);
  return hsv.withValue((hsv.value * 0.75).clamp(0.0, 1.0)).toColor();
}
Color get appPrimaryLight {
  final hsv = HSVColor.fromColor(appPrimary);
  return hsv.withSaturation((hsv.saturation * 0.35).clamp(0.0, 1.0)).toColor();
}

ThemeData buildAppTheme({
  bool isDark = false,
  Color? primaryColor,
  Color? darkAccentColor,
}) {
  final accent = primaryColor ?? AppSettingsService.accentColorNotifier.value;
  final onAccent = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark
      ? Colors.white
      : const Color(0xFF0F172A);

  // Neutral Graphite palette (unslop: quiet surfaces, hairline borders, 1 brand accent)
  const darkBg = Color(0xFF141415);
  const darkSurface = Color(0xFF19191B);
  const darkElevated = Color(0xFF232325);
  const darkInput = Color(0xFF141415);
  final darkBorder = const Color(0xFFEDEDED).withAlpha(20); // 8% hairline
  const darkTextPrimary = Color(0xFFEDEDED);
  const darkTextSecondary = Color(0xFFA1A1A6);

  const lightBg = Color(0xFFFAFAFA);
  const lightSurface = Color(0xFFFFFFFF);
  final lightBorder = const Color(0xFF171717).withAlpha(20); // 8% hairline
  const lightTextSecondary = Color(0xFF525252);

  if (isDark) {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'Roboto',
      colorScheme: ColorScheme(
        brightness: Brightness.dark,
        primary: accent,
        onPrimary: onAccent,
        secondary: accent,
        onSecondary: onAccent,
        primaryContainer: accent.withAlpha(45),
        onPrimaryContainer: darkTextPrimary,
        secondaryContainer: darkElevated,
        onSecondaryContainer: darkTextPrimary,
        surface: darkSurface,
        onSurface: darkTextPrimary,
        surfaceContainerLowest: darkBg,
        surfaceContainerLow: darkInput,
        surfaceContainer: darkSurface,
        surfaceContainerHigh: darkElevated,
        surfaceContainerHighest: const Color(0xFF2B2B2E),
        outline: darkBorder,
        outlineVariant: const Color(0xFFEDEDED).withAlpha(14),
        error: const Color(0xFFE5484D),
        onError: Colors.white,
      ),
      scaffoldBackgroundColor: darkBg,
      appBarTheme: AppBarTheme(
        backgroundColor: darkSurface,
        foregroundColor: darkTextPrimary,
        elevation: 0,
        centerTitle: false,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleTextStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: darkTextPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: darkSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: darkBorder, width: 1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: darkBorder, width: 1),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: darkSurface,
        modalBackgroundColor: darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: onAccent,
          disabledBackgroundColor: darkElevated,
          disabledForegroundColor: darkTextSecondary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          elevation: 0,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: darkInput,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: darkBorder, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: darkBorder, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
        labelStyle: const TextStyle(color: darkTextSecondary, fontSize: 14),
        hintStyle: const TextStyle(color: Color(0xFF85858B), fontSize: 14, fontWeight: FontWeight.normal),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: onAccent,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: darkBg,
        indicatorColor: darkElevated,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return IconThemeData(color: accent, size: 20);
          return const IconThemeData(color: Color(0xFF85858B), size: 20);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: darkTextPrimary);
          }
          return const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: Color(0xFF85858B));
        }),
        height: 64,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: darkTextPrimary,
        unselectedLabelColor: const Color(0xFF85858B),
        indicatorColor: accent,
        labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
        indicatorSize: TabBarIndicatorSize.tab,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: darkSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: darkBorder, width: 1),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: darkElevated,
        contentTextStyle: const TextStyle(color: darkTextPrimary, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(color: darkBorder, thickness: 1, space: 1),
      chipTheme: ChipThemeData(
        backgroundColor: darkElevated,
        labelStyle: const TextStyle(color: darkTextPrimary, fontSize: 12, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: darkBorder, width: 1),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      ),
    );
  }

  // Light Theme
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: 'Roboto',
    colorScheme: ColorScheme(
      brightness: Brightness.light,
      primary: accent,
      onPrimary: onAccent,
      secondary: accent,
      onSecondary: onAccent,
      primaryContainer: accent.withAlpha(24),
      onPrimaryContainer: const Color(0xFF171717),
      secondaryContainer: const Color(0xFFF4F4F5),
      onSecondaryContainer: const Color(0xFF171717),
      surface: lightSurface,
      onSurface: const Color(0xFF171717),
      error: const Color(0xFFDC2626),
      onError: Colors.white,
    ),
    scaffoldBackgroundColor: lightBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: lightSurface,
      foregroundColor: Color(0xFF171717),
      elevation: 0,
      centerTitle: false,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        fontFamily: 'Roboto',
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: Color(0xFF171717),
      ),
    ),
    cardTheme: CardThemeData(
      color: lightSurface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: lightBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: lightSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: lightBorder),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      modalBackgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: onAccent,
        disabledBackgroundColor: const Color(0xFFF4F4F5),
        disabledForegroundColor: lightTextSecondary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        elevation: 0,
        minimumSize: const Size(44, 44),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: lightSurface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: lightBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: lightBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
      labelStyle: const TextStyle(color: Color(0xFF525252), fontSize: 14),
      hintStyle: const TextStyle(color: Color(0xFF737373), fontSize: 14, fontWeight: FontWeight.normal),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: onAccent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: lightSurface,
      indicatorColor: const Color(0xFFF4F4F5),
      surfaceTintColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return IconThemeData(color: accent, size: 20);
        return const IconThemeData(color: Color(0xFF737373), size: 20);
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF171717));
        }
        return const TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: Color(0xFF737373));
      }),
      height: 64,
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: const Color(0xFF171717),
      unselectedLabelColor: const Color(0xFF737373),
      indicatorColor: accent,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
      indicatorSize: TabBarIndicatorSize.tab,
    ),
    dividerTheme: DividerThemeData(color: lightBorder, thickness: 1, space: 1),
    chipTheme: ChipThemeData(
      backgroundColor: const Color(0xFFF4F4F5),
      labelStyle: const TextStyle(color: Color(0xFF171717), fontSize: 12, fontWeight: FontWeight.w500),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: BorderSide(color: lightBorder),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    ),
  );
}

// Backward compatibility constants (compile-time constant for const widgets)
const kDefaultPrimary     = Color(0xFFA2EBFB);
const kDefaultAccent      = Color(0xFF00B4D8);
const kDefaultDark        = Color(0xFF0F172A);
const kDefaultPrimaryDark = Color(0xFF0077B6);

const kPrimary     = Color(0xFFA2EBFB);
const kAccent      = Color(0xFF00B4D8);
const kDark        = Color(0xFF0F172A);
const kPrimaryDark = Color(0xFF0077B6);
const kBg          = Color(0xFFF8FAFC);
const kSurface     = Colors.white;
const kTextDark    = Color(0xFF0F172A);
const kTextMid     = Color(0xFF0077B6);
const kTextLight   = Color(0xFF90E0EF);
const kDivider     = Color(0xFFE2E8F0);
