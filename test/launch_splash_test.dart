import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/shared/widgets/launch_splash.dart';

void main() {
  testWidgets('startup can replace the splash mid-animation', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LaunchSplash()));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(const MaterialApp(home: Text('Ready')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion opens with the logo assembled', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: LaunchSplash(),
        ),
      ),
    );
    final bands = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(LaunchSplash),
        matching: find.byType(Transform),
      ),
    );
    expect(bands, hasLength(3));
    for (final band in bands) {
      expect(band.transform.isIdentity(), isTrue);
    }
  });
}
