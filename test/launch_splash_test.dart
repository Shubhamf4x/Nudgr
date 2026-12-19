import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/shared/widgets/launch_splash.dart';

void main() {
  Future<void> loadLogo(WidgetTester tester) async {
    await tester.runAsync(
      () => precacheImage(
        const ResizeImage(AssetImage('assets/branding/nudgr.png'), width: 328),
        tester.element(find.byType(LaunchSplash)),
      ),
    );
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(LaunchSplash),
        matching: find.byType(CustomPaint),
      ),
      findsOneWidget,
    );
  }

  testWidgets('startup can replace the splash mid-animation', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LaunchSplash()));
    await loadLogo(tester);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isTrue);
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
    await loadLogo(tester);
    expect(find.bySemanticsLabel('Opening Nudgr'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
