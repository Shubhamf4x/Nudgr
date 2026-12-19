import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

class GlassBackground extends Decoration {
  const GlassBackground();
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _GlassPainter();
}

class _GlassPainter extends BoxPainter {
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    final w = size.width, h = size.height;
    if (size.isEmpty) return;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    final rect = Offset.zero & size;
    canvas.clipRect(rect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xff06090b),
            Color(0xff1d2527),
            Color(0xff0c1012),
            Color(0xff263237),
          ],
          stops: [0, .46, .72, 1],
        ).createShader(rect),
    );
    final unit = size.shortestSide;
    void sweep(Path path, double width, double blur, Color color) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = unit * width
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * blur),
      );
    }

    final arc = Path()
      ..moveTo(-.16 * w, .22 * h)
      ..cubicTo(.22 * w, .015 * h, 1.26 * w, .25 * h, .73 * w, .6 * h)
      ..cubicTo(.42 * w, .79 * h, -.05 * w, .69 * h, -.23 * w, 1.09 * h);
    sweep(arc, .38, .17, const Color(0x423e565d));
    sweep(arc, .12, .054, const Color(0x755e7179));
    sweep(arc, .032, .017, const Color(0x99aac0d2));
    sweep(
      Path()
        ..moveTo(-.1 * w, .93 * h)
        ..cubicTo(.36 * w, .54 * h, .66 * w, 1.07 * h, 1.15 * w, .56 * h),
      .11,
      .066,
      const Color(0x717d939b),
    );
    canvas.restore();
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.margin,
    this.padding,
    this.color,
    this.clipBehavior,
  });
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? color;
  final Clip? clipBehavior;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final body = padding == null
        ? child
        : Padding(padding: padding!, child: child);
    if (theme.scaffoldBackgroundColor != Colors.transparent || color != null) {
      return Card(
        margin: margin,
        color: color,
        clipBehavior: clipBehavior,
        child: body,
      );
    }
    final radius = BorderRadius.circular(24);
    return Padding(
      padding: margin ?? const EdgeInsets.all(4),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 13, sigmaY: 13),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(color: const Color(0x42ffffff), width: .9),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0x29ffffff),
                  Color(0x11ffffff),
                  Color(0x1ef1faff),
                ],
              ),
            ),
            child: Material(type: MaterialType.transparency, child: body),
          ),
        ),
      ),
    );
  }
}
