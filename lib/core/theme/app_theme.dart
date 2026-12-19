import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

import 'package:flutter/services.dart';

class AppTheme {
  static final lightTheme = _build(false);
  static final darkTheme = _build(true);

  static final limeTheme = _build(false, pastel: const Color(0xfff4fcde));
  static final peachTheme = _build(false, pastel: const Color(0xffffe6d2));

  static ThemeData _build(bool dark, {Color? pastel}) {
    final brightness = dark ? Brightness.dark : Brightness.light;
    final canvas = pastel ?? (dark ? const Color(0xff101011) : Colors.white);
    Color tone(Color light, Color night, Color tinted) =>
        pastel != null ? tinted : (dark ? night : light);
    const black = Color(0xff161616);
    final panel = tone(
      Colors.white,
      const Color(0xff202022),
      Color.lerp(canvas, Colors.white, .42)!,
    );
    final ink = tone(black, const Color(0xfff7f7f8), black);
    final muted = tone(
      const Color(0xff595959),
      const Color(0xffbdbdc2),
      const Color(0xff383838),
    );
    final edge = tone(
      const Color(0xffe2e2e2),
      const Color(0xff404043),
      Color.lerp(canvas, black, .18)!,
    );
    final accent = tone(black, const Color(0xfff5f5f6), black);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: pastel ?? black,
          brightness: brightness,
          dynamicSchemeVariant: pastel == null
              ? DynamicSchemeVariant.monochrome
              : DynamicSchemeVariant.tonalSpot,
        ).copyWith(
          primary: accent,
          surfaceTint: tone(Colors.transparent, accent, accent),
          surfaceContainer: tone(
            const Color(0xfff6f6f6),
            const Color(0xff202022),
            panel,
          ),
          onPrimary: dark ? const Color(0xff151516) : Colors.white,
          secondary: tone(const Color(0xff484848), muted, muted),
          surface: panel,
          onSurface: ink,
          onSurfaceVariant: muted,
          outlineVariant: edge,
          surfaceContainerLow: panel,
          surfaceContainerHighest: tone(
            const Color(0xffeeeeee),
            const Color(0xff323235),
            Color.lerp(canvas, black, .08)!,
          ),
          primaryContainer: tone(
            const Color(0xffededed),
            const Color(0xff39393c),
            Color.lerp(canvas, black, .12)!,
          ),
          onPrimaryContainer: tone(
            const Color(0xff161616),
            const Color(0xfff5f5f6),
            black,
          ),
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: BorderSide(color: edge),
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: edge),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: AppConstants.fontFamily,
      scaffoldBackgroundColor: canvas,
      cardColor: panel,
      canvasColor: canvas,
      dividerColor: edge,
      cardTheme: CardThemeData(
        color: panel,
        surfaceTintColor: Colors.transparent,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: dark ? .36 : .16),
        shape: shape,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        systemOverlayStyle: dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),
      iconTheme: IconThemeData(color: muted),
      dividerTheme: DividerThemeData(color: edge, thickness: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: panel,
        hintStyle: TextStyle(color: muted),
        border: field,
        enabledBorder: field,
        focusedBorder: field.copyWith(
          borderSide: BorderSide(color: accent, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(
          vertical: 14,
          horizontal: 16,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: scheme.onPrimary,
          elevation: 1,
          shape: const StadiumBorder(),
          minimumSize: const Size(48, 48),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: panel,
        selectedColor: scheme.primaryContainer,
        side: BorderSide(color: edge),
        shape: const StadiumBorder(),
        labelStyle: TextStyle(color: ink),
      ),
      dialogTheme: DialogThemeData(backgroundColor: panel, shape: shape),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: panel,
        showDragHandle: true,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
