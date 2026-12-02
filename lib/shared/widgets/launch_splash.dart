import 'package:flutter/material.dart';

class LaunchSplash extends StatelessWidget {
  const LaunchSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    const size = 144.0;
    const logo = Image(
      image: AssetImage('assets/branding/nudgr.png'),
      width: size,
      height: size,
      excludeFromSemantics: true,
    );

    return ColoredBox(
      color: const Color(0xff23292a),
      child: Center(
        child: Semantics(
          label: 'Opening Nudgr',
          image: true,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: reduceMotion ? 1 : 0, end: 1),
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 700),
            builder: (context, value, _) {
              final t = reduceMotion ? 1.0 : value;
              return ShaderMask(
                shaderCallback: (bounds) => const RadialGradient(
                  radius: .7,
                  colors: [Colors.white, Colors.white, Colors.transparent],
                  stops: [0, .62, 1],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: SizedBox.square(
                  dimension: size,
                  child: Stack(
                    children: [
                      for (var band = 0; band < 3; band++)
                        Positioned(
                          top: band * size / 3,
                          left: 0,
                          right: 0,
                          height: size / 3,
                          child: ClipRect(
                            child: Transform.translate(
                              offset: Offset(
                                (band == 1 ? -30 : 22) *
                                    (1 -
                                        Interval(
                                          band * .09,
                                          .8 + band * .09,
                                          curve: Curves.easeOutCubic,
                                        ).transform(t)),
                                0,
                              ),
                              child: OverflowBox(
                                minHeight: size,
                                maxHeight: size,
                                alignment: Alignment(0, band - 1.0),
                                child: logo,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
