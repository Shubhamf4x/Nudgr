import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/database_service.dart';
import 'package:nudgr/features/nutrition/nutrition_screen.dart';
import 'package:nudgr/shared/models/food_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final db = DatabaseService.getInstance();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await db.initialize();
  });
  test(
    'diary survives account switches and participates in account deletion',
    () async {
      await db.activateOwner('a', null);
      const food = FoodEntry(
        id: '1',
        day: '2026-12-01',
        meal: Meal.lunch,
        name: 'Soup',
        protein: 5,
        carbs: 12,
        fat: 2.5,
        labelCalories: 105,
      );
      await db.saveFoodEntry(food);
      await db.activateOwner('b', 'a');
      expect(db.getFoodDiary(), isEmpty);
      await db.activateOwner('a', 'b');
      expect(db.getFoodDiary().single.calories, 105);
      await db.eraseOwner('a');
      expect(db.getFoodDiary(), isEmpty);
    },
  );
  testWidgets('log food, change days, edit and remove it', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: NutritionScreen()));
    Future<void> tapText(String label) async {
      final f = find.text(label);
      if (f.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          f,
          180,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    final fields = find.byType(TextFormField);
    await tapText('Add food');
    for (final (i, value) in ['Yogurt', '10', '12', '3.5'].indexed) {
      final field = fields.at(i);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
    }
    await tapText('Save food');
    expect(find.text('120 kcal'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Previous week'));
    await tester.pumpAndSettle();
    expect(find.text('Yogurt'), findsNothing);
    await tester.tap(find.byTooltip('Next week'));
    await tester.pumpAndSettle();
    await tapText('Yogurt');
    await tester.ensureVisible(fields.last);
    await tester.enterText(fields.last, '130');
    await tapText('Save food');
    expect(find.text('130 kcal'), findsNWidgets(2));
    await tapText('Yogurt');
    await tapText('Remove food');
    await tapText('Remove');
    expect(find.text('No food logged for this day.'), findsOneWidget);
  });
  testWidgets('selecting a previous log updates calorie and macro rings', (
    tester,
  ) async {
    final today = DateTime.now();
    final lastWeek = DateTime(today.year, today.month, today.day - 7);
    final key = FoodEntry.dayKey(lastWeek);
    await db.saveFoodEntry(
      FoodEntry(
        id: 'test',
        day: key,
        name: 'Lunch',
        meal: Meal.lunch,
        carbs: 30,
        protein: 10,
        fat: 5,
      ),
    );
    await tester.pumpWidget(const MaterialApp(home: NutritionScreen()));
    await tester.tap(find.text('Set targets'));
    await tester.pumpAndSettle();
    for (final (i, value) in ['2000', '60', '4', '50'].indexed) {
      await tester.enterText(find.byType(TextFormField).at(i), value);
    }
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('0/2000 kcal'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous week'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    expect(find.text('205/2000 kcal'), findsOneWidget);
    expect(find.text('5/4 g'), findsOneWidget);
    expect(
      tester
          .widgetList<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .map((ring) => ring.value),
      [0.5, 1.0, 0.2],
    );
  });
}
