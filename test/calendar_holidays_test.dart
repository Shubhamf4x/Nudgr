import 'package:shared_preferences/shared_preferences.dart';
import 'package:nudgr/core/services/database_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/features/calendar/calendar_provider.dart';
import 'package:nudgr/features/calendar/calendar_screen.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('holiday names and day number coexist in month and week views', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(350, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    await DatabaseService.getInstance().initialize();
    final calendar = CalendarProvider()..focusOnDate(DateTime(2026, 5, 1));
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: calendar,
        child: const MaterialApp(home: CalendarScreen()),
      ),
    );
    await tester.pumpAndSettle();
    final holidays = find.text('Labour Day\nBuddha Purnima');
    expect(holidays, findsOneWidget);
    final cell = find
        .ancestor(of: holidays, matching: find.byType(Column))
        .first;
    expect(find.descendant(of: cell, matching: find.text('1')), findsOneWidget);
    await tester.tap(holidays);
    await tester.pumpAndSettle();
    expect(calendar.state.selectedDate.day, 1);
    expect(holidays, findsNWidgets(2));
    await tester.tap(find.text('Week'));
    await tester.pumpAndSettle();
    expect(holidays, findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'month navigation shows only dates belonging to the visible month',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseService.getInstance().initialize();
      final calendar = CalendarProvider()..focusOnDate(DateTime(2027, 1, 1));
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: calendar,
          child: const MaterialApp(home: CalendarScreen()),
        ),
      );
      await tester.pumpAndSettle();

      final numbers = find.byWidgetPredicate(
        (widget) => widget is Text && int.tryParse(widget.data ?? '') != null,
      );
      List<int> visibleDays() => tester
          .widgetList<Text>(numbers)
          .map((widget) => int.parse(widget.data!))
          .toList();
      expect(visibleDays(), List.generate(31, (i) => i + 1));
      expect(find.text("New Year's Eve"), findsNothing);
      await tester.tap(find.byIcon(Icons.chevron_right_rounded));
      await tester.pumpAndSettle();
      expect(visibleDays(), List.generate(28, (i) => i + 1));
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(visibleDays(), List.generate(31, (i) => i + 1));
    },
  );
}
