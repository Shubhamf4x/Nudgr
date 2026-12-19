import 'package:flutter/material.dart';

import '../constants/app_constants.dart';

class AppTextStyles {
  AppTextStyles._();

  static Widget scaleText(BuildContext context, Widget? child) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(textScaler: _NudgrTextScaler(media.textScaler)),
      child: child!,
    );
  }

  static double pageTitleSize(BuildContext context) =>
      (MediaQuery.sizeOf(context).width / 14).clamp(26.0, 30.0);

  static TextStyle googleSans({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? height,
    TextDecoration? decoration,
    double? letterSpacing,
  }) {
    return TextStyle(
      fontFamily: AppConstants.fontFamily,
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      height: height,
      decoration: decoration,
      letterSpacing: letterSpacing ?? ((fontSize ?? 14) >= 20 ? -.65 : -.1),
    );
  }

  static TextStyle googleSansTextTheme() {
    return const TextStyle(fontFamily: AppConstants.fontFamily);
  }
}

class _NudgrTextScaler extends TextScaler {
  const _NudgrTextScaler(this.system);
  final TextScaler system;

  @override
  double scale(double fontSize) => system.scale(fontSize * 1.16);

  @override
  double get textScaleFactor => scale(14) / 14;

  @override
  bool operator ==(Object other) =>
      other is _NudgrTextScaler && other.system == system;

  @override
  int get hashCode => system.hashCode;
}
