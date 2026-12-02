import 'package:material_ui/material_ui.dart';

import '../storage/prefs.dart';

/// ArshiaVPN's dark palette: charcoal and graphite under soft white text,
/// with one restrained accent.
abstract final class Palette {
  static const black = Color(0xFF07080A);
  static const charcoal = Color(0xFF0E1013);
  static const graphite = Color(0xFF16191E);
  static const graphiteHigh = Color(0xFF1D2127);
  static const steel = Color(0xFF2A2F37);
  static const hairline = Color(0x1FFFFFFF);
  static const hairlineStrong = Color(0x33FFFFFF);
  static const text = Color(0xFFF2F4F5);
  static const textSoft = Color(0xFFB4BAC2);
  static const textMuted = Color(0xFF7D848E);
  static const emerald = Color(0xFF10B981);
  static const neon = Color(0xFF39FF14);
  static const amber = Color(0xFFF5B83D);
  static const danger = Color(0xFFF0616D);
  static const download = Color(0xFFC9F25C);
  static const upload = Color(0xFF39D98A);
}

/// The accent the user chose; every one stays in the dark green family.
Color accentColor(Accent a) => switch (a) {
  Accent.emerald => Palette.emerald,
  Accent.neon => const Color(0xFF4BE37A),
  Accent.jade => const Color(0xFF2FC4A0),
  Accent.aqua => const Color(0xFF34C6D3),
};

/// The accent's bright tone, for small highlights (the ping, the rim).
Color accentBright(Accent a) => switch (a) {
  Accent.emerald => const Color(0xFF34E3A2),
  Accent.neon => Palette.neon,
  Accent.jade => const Color(0xFF5FF0CC),
  Accent.aqua => const Color(0xFF7BEAF4),
};

/// The color of a measured delay.
Color pingColor(int ms, Color good) => ms <= 0
    ? Palette.textMuted
    : ms < 150
    ? good
    : ms < 400
    ? Palette.amber
    : Palette.danger;

/// The accent and its bright tone for the widgets below the theme.
class AccentScope extends InheritedWidget {
  const AccentScope({
    super.key,
    required this.accent,
    required this.bright,
    required super.child,
  });

  final Color accent;
  final Color bright;

  static AccentScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AccentScope>() ??
      const AccentScope(
        accent: Palette.emerald,
        bright: Color(0xFF34E3A2),
        child: SizedBox(),
      );

  @override
  bool updateShouldNotify(AccentScope old) =>
      old.accent != accent || old.bright != bright;
}

/// The font for a language: Vazirmatn for Persian, Inter otherwise.
String fontFor(Locale locale) =>
    locale.languageCode == 'fa' ? 'Vazirmatn' : 'Inter';

ThemeData arshiaTheme(Locale locale, Accent accent) {
  final a = accentColor(accent);
  final font = fontFor(locale);
  final scheme = ColorScheme.fromSeed(seedColor: a, brightness: Brightness.dark)
      .copyWith(
        primary: a,
        onPrimary: Palette.black,
        secondary: accentBright(accent),
        surface: Palette.graphite,
        onSurface: Palette.text,
        surfaceContainerLowest: Palette.black,
        surfaceContainerLow: Palette.charcoal,
        surfaceContainer: Palette.graphite,
        surfaceContainerHigh: Palette.graphiteHigh,
        surfaceContainerHighest: Palette.steel,
        onSurfaceVariant: Palette.textSoft,
        outline: Palette.hairlineStrong,
        outlineVariant: Palette.hairline,
        error: Palette.danger,
      );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: font,
    scaffoldBackgroundColor: Palette.charcoal,
    canvasColor: Palette.charcoal,
    splashFactory: InkSparkle.splashFactory,
  );
  final text = base.textTheme.apply(
    bodyColor: Palette.text,
    displayColor: Palette.text,
    fontFamily: font,
  );
  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: Palette.text,
      titleTextStyle: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        fontSize: 19,
      ),
    ),
    cardTheme: CardThemeData(
      color: Palette.graphite,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Palette.hairline),
      ),
    ),
    dividerTheme: const DividerThemeData(color: Palette.hairline, space: 1),
    listTileTheme: const ListTileThemeData(
      iconColor: Palette.textSoft,
      textColor: Palette.text,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected)
            ? Palette.black
            : Palette.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? a : Palette.steel,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: a,
        foregroundColor: Palette.black,
        textStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Palette.text,
        side: const BorderSide(color: Palette.hairlineStrong),
        textStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: accentBright(accent)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.graphite,
      hintStyle: const TextStyle(color: Palette.textMuted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Palette.hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: Palette.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: a),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.graphite,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Palette.hairline),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Palette.graphite,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Palette.steel,
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: Palette.graphiteHigh,
      contentTextStyle: TextStyle(fontFamily: font, color: Palette.text),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Palette.hairline),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: a),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: Palette.graphite,
      side: const BorderSide(color: Palette.hairline),
      labelStyle: TextStyle(fontFamily: font, color: Palette.textSoft),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
  );
}
