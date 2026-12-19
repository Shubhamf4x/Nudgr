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
    void light(double x, double y, double angle, double spread, int color) {
      canvas.save();
      canvas.translate(w * x, h * y);
      canvas.rotate(angle);
      canvas.scale(w * .86, size.shortestSide * spread);
      const bounds = Rect.fromLTRB(-1, -1, 1, 1);
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = RadialGradient(
            colors: [Color(color), Color(color & 0x00ffffff)],
          ).createShader(bounds),
      );
      canvas.restore();
    }

    light(.4, .22, .39, .32, 0x79496570);
    light(.39, .21, .39, .065, 0x88b9cbd6);
    light(.65, .71, -.63, .24, 0x7559727c);
    light(.68, .70, -.63, .07, 0x558ea6b1);
    canvas.restore();
  }
}

class ThemeBackdrop extends StatelessWidget {
  const ThemeBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      RepaintBoundary(
        child: DecoratedBox(
          decoration:
              Theme.of(context).scaffoldBackgroundColor == Colors.transparent
              ? const GlassBackground()
              : const BoxDecoration(),
        ),
      ),
      child,
    ],
  );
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
    final glass =
        theme.scaffoldBackgroundColor == Colors.transparent && color == null;
    return Card(
      margin: margin,
      color: color,
      clipBehavior: clipBehavior ?? (glass ? Clip.antiAlias : Clip.none),
      child: DecoratedBox(
        decoration: glass
            ? const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0x1affffff),
                    Color(0x03ffffff),
                    Color(0x10f1faff),
                  ],
                ),
              )
            : const BoxDecoration(),
        child: body,
      ),
    );
  }
}
