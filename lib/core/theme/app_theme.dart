import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

import 'package:flutter/services.dart';

class AppTheme {
  static const sage = Color(0xff596f5e);
  static const moss = Color(0xffa7b3a0);
  static const mist = Color(0xffdedfd6);
  static const ivory = Color(0xfff4efe8);
  static const sand = Color(0xffc9bdaf);
  static final lightTheme = _build(false);
  static final darkTheme = _build(true);

  static final limeTheme = _build(false, pastel: const Color(0xfff4fcde));
  static final peachTheme = _build(false, pastel: const Color(0xffffe6d2));

  static ThemeData _build(bool dark, {Color? pastel}) {
    final brightness = dark ? Brightness.dark : Brightness.light;
    final canvas = pastel ?? (dark ? const Color(0xff171d19) : ivory);
    Color tone(Color light, Color night, Color tinted) =>
        pastel != null ? tinted : (dark ? night : light);
    const black = Color(0xff161616);
    final panel = tone(
      const Color(0xfffaf7f1),
      const Color(0xff252d27),
      Color.lerp(canvas, Colors.white, .42)!,
    );
    final ink = tone(const Color(0xff27332b), const Color(0xffedf0e8), black);
    final muted = tone(
      const Color(0xff576358),
      const Color(0xffbdc6b8),
      const Color(0xff383833),
    );
    final edge = tone(
      const Color(0xffd9d4c9),
      const Color(0xff485448),
      Color.lerp(canvas, black, .18)!,
    );
    final accent = tone(sage, const Color(0xffb2c9ad), black);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: pastel ?? sage,
          brightness: brightness,
        ).copyWith(
          primary: accent,
          onPrimary: dark ? const Color(0xff203324) : Colors.white,
          secondary: tone(const Color(0xff56644c), moss, muted),
          surface: panel,
          onSurface: ink,
          onSurfaceVariant: muted,
          outlineVariant: edge,
          surfaceContainerLow: panel,
          surfaceContainerHighest: tone(
            const Color(0xffe9e6dd),
            const Color(0xff333d34),
            Color.lerp(canvas, black, .08)!,
          ),
          primaryContainer: tone(
            const Color(0xffdde5d8),
            const Color(0xff354938),
            Color.lerp(canvas, black, .12)!,
          ),
          onPrimaryContainer: tone(
            const Color(0xff304333),
            const Color(0xffdeecd9),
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
