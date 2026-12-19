import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;
import 'package:nudgr/core/services/database_service.dart';
import 'package:nudgr/core/services/steps_service.dart';
import 'package:nudgr/core/theme/app_theme.dart';
import 'package:nudgr/core/theme/app_text_styles.dart';
import 'package:nudgr/features/calendar/calendar_screen.dart';
import 'package:nudgr/features/calendar/calendar_provider.dart';
import 'package:nudgr/features/tasks/tasks_provider.dart';
import 'package:nudgr/features/tasks/task_schedule.dart';
import 'package:nudgr/features/steps/steps_screen.dart';
import 'package:nudgr/features/steps/steps_provider.dart';
import 'package:nudgr/features/world_clock/world_clock_screen.dart';
import 'package:nudgr/features/world_clock/countries.dart';
import 'package:nudgr/shared/models/task_model.dart';
import 'package:nudgr/shared/models/food_entry.dart';

void main() {
  final db = DatabaseService.getInstance();
  final day = DateTime(2031, 1, 2);
  TaskModel task(String title, int? hour) => TaskModel(
    id: title,
    title: title,
    userId: '',
    dueDate: day,
    dueTime: hour == null ? null : DateTime(2031, 1, 2, hour),
    createdAt: day,
    updatedAt: day,
  );
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await db.initialize();
  });
  test(
    'upcoming skips completed, past and unscheduled tasks and sorts by time',
    () {
      final list = upcoming([
        task('today', null),
        task('later', 17),
        task('soon', 12),
        task('past', 8),
        task('done', 11).copyWith(isCompleted: true),
        task('none', null).copyWith(dueDate: null),
      ], DateTime(2031, 1, 2, 10));
      expect(list.map((t) => t.title), ['soon', 'later']);
      expect(
        upcoming([task('all day', null)], DateTime(2031, 1, 2, 23)),
        hasLength(1),
      );
    },
  );
  testWidgets('overview hides empty section and offers at most two tasks', (
    tester,
  ) async {
    final tasks = TasksProvider();
    addTearDown(tasks.dispose);
    var opened = false;
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: tasks,
        child: MaterialApp(
          home: Scaffold(body: UpNext(onShowAll: () => opened = true)),
        ),
      ),
    );
    expect(find.text('Up next'), findsNothing);
    await db.saveTasks([
      task('First', 9),
      task('Second', 10),
      task('Third', 12),
    ]);
    await tasks.loadData();
    await tester.pump();
    expect(find.byType(ScheduleCard), findsNWidgets(2));
    expect(find.text('Third'), findsNothing);
    await tester.tap(find.text('Show all'));
    expect(opened, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('calendar responds to task changes and date selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(380, 940));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final tasks = TasksProvider();
    addTearDown(tasks.dispose);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: tasks),
          ChangeNotifierProvider(
            create: (_) => CalendarProvider()..selectDate(day),
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const CalendarScreen(),
        ),
      ),
    );
    await db.saveTasks([task('Design', 9), task('Planning', 10)]);
    await tasks.loadData();
    await tester.pumpAndSettle();
    expect(find.text('Design'), findsOneWidget);
    await tester.tap(find.text('3'));
    await tester.pumpAndSettle();
    expect(find.text('Design'), findsNothing);
    await tester.tap(find.text('2'));
    await tester.pumpAndSettle();
    expect(find.text('Planning'), findsOneWidget);
  });
  test(
    'all country zones resolve with fractional offsets and daylight saving',
    () {
      data.initializeTimeZones();
      for (final c in countries.values) {
        expect(tz.getLocation(c.$2).name, isNotEmpty);
      }
      final ny = tz.getLocation(countries['US']!.$2);
      expect(tz.TZDateTime(ny, 2026, 1).timeZoneOffset.inHours, -5);
      expect(tz.TZDateTime(ny, 2026, 7).timeZoneOffset.inHours, -4);
      expect(
        tz.TZDateTime(
          tz.getLocation(countries['NP']!.$2),
          2026,
        ).timeZoneOffset.inMinutes,
        345,
      );
    },
  );
  testWidgets(
    'ten country defaults, add via search, persist without duplicate',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(350, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      const app = MaterialApp(
        builder: AppTextStyles.scaleText,
        home: WorldClockScreen(),
      );
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(db.prefs.getStringList('world_clock_countries'), hasLength(10));
      await tester.tap(find.byTooltip('Add country'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Nepal');
      await tester.pump();
      await tester.tap(find.text('Nepal').last);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(
        db.prefs.getStringList('world_clock_countries')!.toSet(),
        hasLength(11),
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'background days and active minutes survive refresh and date selection',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 790));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final today = DateTime.now();
      final yesterday = DateTime(today.year, today.month, today.day - 1);
      final key = FoodEntry.dayKey(yesterday);
      await db.prefs.setString(
        'step_day_$key',
        [1234, 17, 0, ...List.generate(24, (i) => i == 7 ? 1234 : 0)].join(','),
      );
      await StepsService.getInstance().initialize();
      const channel = MethodChannel('com.nudgr.nudgr/step_counter');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async => false);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final steps = StepsProvider();
      addTearDown(steps.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: steps,
          child: MaterialApp(
            builder: AppTextStyles.scaleText,
            theme: AppTheme.darkTheme,
            home: const StepsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(steps.getRecordForDate(yesterday)?.activeMinutes, 17);
      if (find.byKey(ValueKey(key)).evaluate().isEmpty) {
        await tester.tap(find.byTooltip('Previous week'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      expect(find.text('1,234'), findsWidgets);
      expect(find.text('17 min'), findsOneWidget);
      expect(find.text('0.93 km'), findsOneWidget);
    },
  );
}
