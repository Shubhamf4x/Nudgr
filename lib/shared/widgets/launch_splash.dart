import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

class LaunchSplash extends StatefulWidget {
  const LaunchSplash({super.key});

  @override
  State<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends State<LaunchSplash>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  late final _listener = ImageStreamListener(_onLogo);
  late final _stream = const ResizeImage(
    AssetImage('assets/branding/nudgr.png'),
    width: 328,
  ).resolve(ImageConfiguration.empty);
  ImageInfo? _logo;

  @override
  void initState() {
    super.initState();
    _stream.addListener(_listener);
  }

  void _onLogo(ImageInfo image, bool synchronous) {
    _logo?.dispose();
    setState(() => _logo = image);
    if (!synchronous) _startMotion();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startMotion();
  }

  void _startMotion() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    } else if (_logo != null && _motion.isDismissed) {
      _motion.forward();
    }
  }

  @override
  void dispose() {
    _stream.removeListener(_listener);
    _motion.dispose();
    _logo?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logo = _logo;
    return ColoredBox(
      color: Colors.white,
      child: Center(
        child: Semantics(
          label: 'Opening Nudgr',
          image: true,
          child: SizedBox.square(
            dimension: 164,
            child: logo == null
                ? null
                : CustomPaint(painter: _DovePainter(logo.image, _motion)),
          ),
        ),
      ),
    );
  }
}

class _DovePainter extends CustomPainter {
  _DovePainter(this.image, this.motion) : super(repaint: motion);

  final ui.Image image;
  final Animation<double> motion;
  static const _columns = 28;
  static const _rows = 32;
  static const _edge = 922 / 1254;
  static final _texture = [
    for (var row = 0; row <= _rows; row++)
      for (var col = 0; col <= _columns; col++)
        Offset(_edge * col / _columns, row / _rows),
  ];
  late final _pixels = _texture
      .map((point) => point * image.width.toDouble())
      .toList();
  static final _indices = [
    for (var i = 0; i < _rows * (_columns + 1); i++)
      if (i % (_columns + 1) != _columns) ...[
        i,
        i + 1,
        i + _columns + 1,
        i + 1,
        i + _columns + 2,
        i + _columns + 1,
      ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = motion.value;
    final approach = const Interval(
      0,
      .45,
      curve: Curves.easeInOut,
    ).transform(t);
    final settle = const Interval(
      .45,
      1,
      curve: Curves.easeOutCubic,
    ).transform(t);
    final reach = approach - settle;
    final flap = math.sin(t * math.pi * 4) * math.sin(t * math.pi);
    final positions = <Offset>[];
    for (final point in _texture) {
      final x = point.dx;
      final y = point.dy;
      final wing =
          (1 - const Interval(.47, .63, curve: Curves.easeInOut).transform(y)) *
          (1 - const Interval(.42, .56, curve: Curves.easeInOut).transform(x));
      final lift = flap * wing;
      positions.add(
        Offset(
              x + reach * .011 + lift * (.49 - y) * .18,
              y - reach * .046 - lift * (.52 - x) * .28,
            ) *
            size.width,
      );
    }
    final mesh = ui.Vertices(
      ui.VertexMode.triangles,
      positions,
      textureCoordinates: _pixels,
      indices: _indices,
    );
    final shader = ui.ImageShader(
      image,
      TileMode.clamp,
      TileMode.clamp,
      Matrix4.identity().storage,
      filterQuality: FilterQuality.medium,
    );
    canvas.drawVertices(mesh, BlendMode.srcOver, Paint()..shader = shader);
    mesh.dispose();
    shader.dispose();

    final dot = Rect.fromLTRB(_edge, .34, .85, .47);
    final nudge = const Interval(
      .45,
      .73,
      curve: Curves.easeOutCubic,
    ).transform(t);
    final rebound = const Interval(
      .73,
      1,
      curve: Curves.easeInOut,
    ).transform(t);
    final displacement = nudge - rebound;
    canvas.drawImageRect(
      image,
      dot.scaleBy(image.width.toDouble()),
      dot.shift(Offset(.072, -.019) * displacement).scaleBy(size.width),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(_DovePainter oldDelegate) => oldDelegate.image != image;
}

extension on Rect {
  Rect scaleBy(double factor) => Rect.fromLTRB(
    left * factor,
    top * factor,
    right * factor,
    bottom * factor,
  );
}
