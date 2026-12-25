import '../../core/theme/glass.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../shared/models/task_model.dart';
import '../tasks/tasks_provider.dart';
import '../tasks/task_schedule.dart';
import 'calendar_provider.dart';

enum CalendarView { month, week, day }

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  CalendarView _selectedView = CalendarView.month;

  static const _annualHolidays = <(int, int), String>{
    (1, 1): "New Year's Day",
    (1, 26): 'Republic Day',
    (2, 14): "Valentine's Day",
    (3, 8): "International Women's Day",
    (4, 14): 'Ambedkar Jayanti',
    (5, 1): 'Labour Day',
    (8, 15): 'Independence Day',
    (10, 2): 'Gandhi Jayanti',
    (10, 31): 'Halloween',
    (11, 1): "All Saints' Day",
    (12, 25): 'Christmas Day',
    (12, 31): "New Year's Eve",
  };

  static const _holidays2026 = <(int, int), String>{
    (3, 4): 'Holi',
    (3, 21): 'Eid al-Fitr',
    (3, 26): 'Ram Navami',
    (3, 31): 'Mahavir Jayanti',
    (4, 3): 'Good Friday',
    (5, 1): 'Buddha Purnima',
    (5, 27): 'Eid al-Adha',
    (6, 26): 'Muharram',
    (8, 26): 'Milad-un-Nabi',
    (9, 4): 'Janmashtami',
    (10, 20): 'Dussehra',
    (11, 8): 'Diwali',
    (11, 11): 'Bhai Dooj',
    (11, 24): 'Guru Nanak Jayanti',
  };

  static const _holidays2027 = <(int, int), String>{
    (3, 10): 'Eid al-Fitr',
    (3, 23): 'Holi',
    (3, 26): 'Good Friday',
    (4, 15): 'Ram Navami',
    (4, 19): 'Mahavir Jayanti',
    (5, 17): 'Eid al-Adha',
    (5, 20): 'Buddha Purnima',
    (6, 16): 'Muharram',
    (8, 15): 'Milad-un-Nabi',
    (8, 25): 'Janmashtami',
    (10, 9): 'Dussehra',
    (10, 29): 'Diwali',
    (10, 31): 'Bhai Dooj',
    (11, 14): 'Guru Nanak Jayanti',
  };

  String _holidayLabel(DateTime date) {
    final key = (date.month, date.day);
    return [
      ?_annualHolidays[key],
      if (date.year == 2026) ?_holidays2026[key],
      if (date.year == 2027) ?_holidays2027[key],
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final calendar = context.watch<CalendarProvider>();
    final date = calendar.state.selectedDate;
    final tasks =
        context.watch<TasksProvider?>()?.state.tasks ?? const <TaskModel>[];
    final groups = <DateTime, List<TaskModel>>{};
    for (final task in tasks) {
      final day = task.dueDate ?? task.dueTime;
      if (day != null) (groups[DateUtils.dateOnly(day)] ??= []).add(task);
    }
    final agenda = (groups[date] ?? <TaskModel>[])..sort(bySchedule);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final holiday = calendar.showAgenda ? _holidayLabel(date) : '';
    final month = _selectedView == CalendarView.month;
    final dayView = _selectedView == CalendarView.day;
    void move(int by) {
      calendar.selectDate(
        month
            ? DateTime(date.year, date.month + by)
            : DateTime(
                date.year,
                date.month,
                date.day + by * (dayView ? 1 : 7),
              ),
      );
    }

    Widget cell(BuildContext context, DateTime raw, DateTime focused) {
      final d = DateUtils.dateOnly(raw);
      final entries = groups[d] ?? const <TaskModel>[];
      final selected = isSameDay(d, date);
      final label = _holidayLabel(d);
      final today = isSameDay(d, DateTime.now());
      return Semantics(
        label: '${DateFormat.yMMMMd().format(d)}, ${entries.length} tasks',
        selected: selected,
        child: Column(
          children: [
            Container(
              width: 31,
              height: 31,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? colors.primary
                    : today
                    ? colors.primaryContainer
                    : null,
                borderRadius: BorderRadius.circular(11),
              ),
              child: FittedBox(
                child: Text(
                  '${d.day}',
                  style: TextStyle(
                    color: selected ? colors.onPrimary : colors.onSurface,
                    fontWeight: today || selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final t in entries.take(3))
                  Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: ScheduleCard.marker(t),
                    ),
                  ),
              ],
            ),
            if (label.isNotEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 9,
                      height: 1.05,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final first = DateTime(1900);
    final last = DateTime(2200, 12, 31);
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
        children: [
          Material(
            color: colors.surface,
            borderRadius: BorderRadius.circular(32),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Row(
                children: [
                  for (final view in CalendarView.values)
                    Expanded(
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: view == _selectedView
                              ? colors.primary
                              : null,
                          foregroundColor: view == _selectedView
                              ? colors.onPrimary
                              : colors.onSurface,
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: () => setState(() => _selectedView = view),
                        child: Text(['Month', 'Week', 'Day'][view.index]),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          AppCard(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous',
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: date.isAfter(first) ? () => move(-1) : null,
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(
                              (dayView ? DateFormat.MMMMd() : DateFormat.MMMM())
                                  .format(date),
                              style: theme.textTheme.titleLarge,
                              textAlign: TextAlign.center,
                            ),
                            Text.rich(
                              TextSpan(text: DateFormat.y().format(date)),
                              semanticsLabel: 'Year ${date.year}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: date.isBefore(last) ? () => move(1) : null,
                      ),
                    ],
                  ),
                  if (!dayView) ...[
                    const SizedBox(height: 10),
                    TableCalendar<TaskModel>(
                      firstDay: first,
                      lastDay: last,
                      focusedDay: date,
                      startingDayOfWeek: StartingDayOfWeek.monday,
                      headerVisible: false,
                      daysOfWeekHeight: 32,
                      rowHeight: 61,
                      availableGestures: AvailableGestures.horizontalSwipe,
                      daysOfWeekStyle: DaysOfWeekStyle(
                        dowTextFormatter: (day, _) =>
                            DateFormat.E().format(day).substring(0, 2),
                        weekdayStyle: theme.textTheme.bodySmall!,
                        weekendStyle: theme.textTheme.bodySmall!,
                      ),
                      calendarFormat: month
                          ? CalendarFormat.month
                          : CalendarFormat.week,
                      calendarStyle: CalendarStyle(outsideDaysVisible: !month),
                      calendarBuilders: CalendarBuilders(
                        defaultBuilder: cell,
                        todayBuilder: cell,
                        outsideBuilder: month ? null : cell,
                      ),
                      onDaySelected: (day, _) => calendar.selectDate(day),
                      onPageChanged: (day) {
                        if (!isSameDay(day, date)) calendar.selectDate(day);
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            DateFormat('EEEE, MMM d').format(date),
            style: theme.textTheme.titleLarge,
          ),
          if (holiday.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(holiday),
            ),
          if (agenda.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'No tasks scheduled',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
            ),
          if (dayView) ...[
            for (final t in agenda.where((t) => t.dueTime == null))
              ScheduleCard(task: t),
            for (var hour = 0; hour < 24; hour++) ...[
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  children: [
                    Text(
                      '${hour.toString().padLeft(2, '0')}:00',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(child: Divider()),
                  ],
                ),
              ),
              for (final t in agenda.where((t) => t.dueTime?.hour == hour))
                ScheduleCard(task: t),
            ],
          ] else
            for (final t in agenda) ScheduleCard(task: t),
        ],
      ),
    );
  }
}
