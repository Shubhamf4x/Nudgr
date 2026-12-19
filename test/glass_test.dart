import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/theme/glass.dart';
import 'package:nudgr/shared/providers/theme_provider.dart';

void main() {
  testWidgets('rapid Glass changes preserve editor state and scroll position', (
    tester,
  ) async {
    final theme = ValueNotifier(AppThemeType.light);
    addTearDown(theme.dispose);
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: theme,
        builder: (_, value, child) => MaterialApp(
          theme: value.theme,
          themeAnimationDuration: Duration.zero,
          builder: (_, child) => ThemeBackdrop(child: child!),
          home: Scaffold(
            body: ListView(
              children: [
                const SizedBox(height: 110),
                const AppCard(child: TextField()),
                for (var i = 0; i < 30; i++)
                  AppCard(child: ListTile(title: Text('Row $i'))),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Draft');
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -65));
    await tester.pumpAndSettle();
    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    final offset = scroll.pixels;
    expect(offset, greaterThan(0));
    for (var i = 0; i < 24; i++) {
      theme.value = i.isEven
          ? AppThemeType.glass
          : AppThemeType.values[(i ~/ 2) % 3];
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.text('Draft'), findsOneWidget);
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .pixels,
        offset,
      );
      expect(find.byType(BackdropFilter), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });
}
