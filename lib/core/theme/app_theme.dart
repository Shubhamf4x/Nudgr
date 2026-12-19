import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

import 'package:flutter/services.dart';

class AppTheme {
  static final lightTheme = _build(false);
  static final accountTheme = lightTheme.copyWith(
    scaffoldBackgroundColor: Colors.white,
  );
  static final darkTheme = _build(true);

  static final blueTheme = _build(
    false,
    pastel: const Color(0xfff8f0e3),
    brand: const Color(0xff005487),
  );
  static final purpleTheme = _build(
    false,
    pastel: const Color(0xfff2effa),
    brand: const Color(0xff65518e),
  );
  static final glassTheme = _build(
    false,
    pastel: const Color(0xffdce6fa),
    brand: const Color(0xff35486d),
    glass: true,
  );
  static const glassBackground = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color(0xffbddffa),
        Color(0xffe0dbfb),
        Color(0xfff9e1ea),
        Color(0xffc5e6f8),
      ],
      stops: [0, .38, .68, 1],
    ),
  );

  static ThemeData _build(
    bool dark, {
    Color? pastel,
    Color? brand,
    bool glass = false,
  }) {
    final brightness = dark ? Brightness.dark : Brightness.light;
    final canvas =
        pastel ?? (dark ? const Color(0xff0b0b0c) : const Color(0xfff3f3f5));
    Color tone(Color light, Color night, Color tinted) =>
        pastel != null ? tinted : (dark ? night : light);
    const black = Color(0xff161616);
    final panel = glass
        ? const Color(0x99ffffff)
        : tone(
            Colors.white,
            const Color(0xff1b1b1e),
            Color.lerp(canvas, Colors.white, .61)!,
          );
    final ink = tone(
      black,
      const Color(0xfff7f7f8),
      Color.lerp(brand, black, .26)!,
    );
    final muted = tone(
      const Color(0xff595959),
      const Color(0xffbdbdc2),
      const Color(0xff383838),
    );
    final edge = tone(
      const Color(0xffe8e8eb),
      const Color(0xff404043),
      Color.lerp(canvas, black, .18)!,
    );
    final accent = brand ?? tone(black, const Color(0xfff5f5f6), black);
    final scheme =
        ColorScheme.fromSeed(
          seedColor: brand ?? black,
          brightness: brightness,
          dynamicSchemeVariant: pastel == null
              ? DynamicSchemeVariant.monochrome
              : DynamicSchemeVariant.tonalSpot,
        ).copyWith(
          primary: accent,
          surfaceTint: Colors.transparent,
          surfaceContainer: tone(
            const Color(0xfff6f6f6),
            const Color(0xff1b1b1e),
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
            glass ? const Color(0x99ffffff) : Color.lerp(canvas, accent, .08)!,
          ),
          primaryContainer: tone(
            const Color(0xffededed),
            const Color(0xff39393c),
            Color.lerp(canvas, accent, .15)!,
          ),
          onPrimaryContainer: tone(
            const Color(0xff161616),
            const Color(0xfff5f5f6),
            black,
          ),
        );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: glass
          ? const BorderSide(color: Color(0xafffffff))
          : BorderSide.none,
    );
    final field = OutlineInputBorder(
      borderRadius: BorderRadius.circular(18),
      borderSide: BorderSide.none,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: AppConstants.fontFamily,
      scaffoldBackgroundColor: glass ? Colors.transparent : canvas,
      cardColor: panel,
      canvasColor: canvas,
      dividerColor: edge,
      cardTheme: CardThemeData(
        color: panel,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        shadowColor: Colors.black.withValues(alpha: dark ? .15 : .055),
        shape: shape,
      ),
      textTheme: const TextTheme(
        titleLarge: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          letterSpacing: -.55,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: -.25,
        ),
        headlineSmall: TextStyle(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          letterSpacing: -.65,
        ),
      ),
      listTileTheme: ListTileThemeData(iconColor: ink, shape: shape),
      checkboxTheme: const CheckboxThemeData(shape: CircleBorder()),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: scheme.onPrimary,
        shape: const CircleBorder(),
        elevation: 1,
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: AppConstants.fontFamily,
          fontSize: 24,
          letterSpacing: -.7,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        backgroundColor: glass ? Colors.transparent : canvas,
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
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: .68),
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
        side: BorderSide.none,
        shape: const StadiumBorder(),
        labelStyle: TextStyle(color: ink),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: glass ? canvas : panel,
        shape: shape,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: glass ? canvas : panel,
        showDragHandle: true,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
