import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/features/notes/note_editor_screen.dart';
import 'package:nudgr/shared/models/note_text.dart';
import 'package:nudgr/shared/providers/theme_provider.dart';
import 'package:nudgr/shared/widgets/floating_pill_nav_bar.dart';
import 'package:nudgr/core/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'format just the selection, then backspace through it without tags',
    (tester) async {
      await tester.pumpWidget(const MaterialApp(home: NoteEditorScreen()));
      final body = find.byType(TextField).last;
      await tester.enterText(body, 'one two three');
      final controller =
          tester.widget<TextField>(body).controller! as NoteController;
      controller.selection = const TextSelection(
        baseOffset: 7,
        extentOffset: 4,
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Bold'));
      await tester.pump();
      expect(controller.encoded, 'one [b]two[/b] three');
      expect(controller.text, 'one two three');
      final spans = controller
          .buildTextSpan(context: tester.element(body), withComposing: false)
          .children!
          .cast<TextSpan>();
      expect(spans.map((s) => s.style!.fontWeight), [
        null,
        FontWeight.bold,
        null,
      ]);
      await tester.tap(find.byTooltip('Italic'));
      await tester.pump();
      expect(controller.encoded, 'one [b][i]two[/i][/b] three');
      for (int i = controller.text.length - 1; i >= 0; i--) {
        final part = controller.text.substring(0, i);
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: part,
            selection: TextSelection.collapsed(offset: i),
          ),
        );
        await tester.pump();
        expect(controller.text, part);
        expect(NoteText.decode(controller.encoded).plain, part);
      }
      expect(controller.encoded, isEmpty);
    },
  );
  test('stored styles, overlap, literal tags, line formatting and typing', () {
    final c = NoteController('[b]red[/b] blue');
    addTearDown(c.dispose);
    expect(c.text, 'red blue');
    c.selection = const TextSelection(baseOffset: 1, extentOffset: 6);
    c.toggle('u');
    c.toggle('s');
    c.toggle('code');
    final parsed = NoteText.decode(c.encoded);
    expect(parsed.plain, c.text);
    expect(parsed.marks, [1, 29, 29, 28, 28, 28, 0, 0]);
    c.toggle('code');
    c.toggle('s');
    c.toggle('u');
    expect(c.encoded, '[b]red[/b] blue');
    c.selection = const TextSelection.collapsed(offset: 8);
    c.toggle('i');
    c.value = const TextEditingValue(
      text: 'red blue!',
      selection: TextSelection.collapsed(offset: 9),
    );
    expect(c.encoded, '[b]red[/b] blue[i]![/i]');
    c.text = '[b] example\nsecond';
    c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
    c.list(true);
    expect(c.text, '1. [b] example\n2. second');
    c.list(true);
    expect(NoteText.decode(c.encoded).plain, '[b] example\nsecond');
  });
  for (final theme in AppThemeType.values) {
    testWidgets('Steps tab and fully visible themed menu in ${theme.name}', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseService.getInstance().initialize();
      int selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme.theme,
          home: Scaffold(
            bottomNavigationBar: FloatingPillNavBar(
              currentIndex: 0,
              onTap: (index) => selected = index,
            ),
          ),
        ),
      );
      await tester.tap(find.byIcon(Icons.directions_walk_rounded));
      expect(selected, 3);
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pumpAndSettle();
      for (final icon in [
        Icons.timer_rounded,
        Icons.note_alt_rounded,
        Icons.calendar_month_rounded,
        Icons.restaurant_rounded,
        Icons.access_time_rounded,
      ]) {
        final finder = find.byIcon(icon);
        expect(
          tester.widget<Icon>(finder).color,
          theme.theme.colorScheme.onPrimary,
        );
        expect(
          tester
              .widget<Opacity>(
                find.ancestor(of: finder, matching: find.byType(Opacity)).first,
              )
              .opacity,
          1,
        );
      }
      await tester.tap(find.byIcon(Icons.restaurant_rounded));
      await tester.pumpAndSettle();
      expect(find.text('NutriTracker'), findsOneWidget);
      expect(find.text('Food diary'), findsOneWidget);
    });
  }
}
