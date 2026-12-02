import 'dart:math';

import '../../core/theme/app_text_styles.dart';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../shared/widgets/task_card.dart';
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

  String _holidayLabel(DateTime date) {
    final key = (date.month, date.day);
    return [
      ?_annualHolidays[key],
      if (date.year == 2026) ?_holidays2026[key],
    ].join('\n');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CalendarProvider>().initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context, isDark),
            _buildViewSelector(context, isDark),
            Selector<CalendarProvider, DateTime>(
              selector: (_, p) => p.state.focusedDate,
              builder: (context, focusedDay, _) {
                return _buildMonthNavigation(context, focusedDay, isDark);
              },
            ),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    Selector<
                      CalendarProvider,
                      ({
                        DateTime focusedDate,
                        DateTime selectedDate,
                        List<dynamic> tasks,
                      })
                    >(
                      selector: (_, p) => (
                        focusedDate: p.state.focusedDate,
                        selectedDate: p.state.selectedDate,
                        tasks: p.state.tasks,
                      ),
                      builder: (context, data, _) {
                        return _buildCalendar(
                          context,
                          data.focusedDate,
                          data.tasks,
                          isDark,
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    Selector<
                      CalendarProvider,
                      ({DateTime selectedDate, List<dynamic> tasks})
                    >(
                      selector: (_, p) => (
                        selectedDate: p.state.selectedDate,
                        tasks: p.state.tasks,
                      ),
                      builder: (context, data, _) {
                        return _buildSelectedDayTasks(
                          context,
                          data.selectedDate,
                          data.tasks,
                          isDark,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, bool isDark) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Calendar',
            style: AppTextStyles.googleSans(
              fontSize: AppTextStyles.pageTitleSize(context),
              fontWeight: FontWeight.w700,
              color: theme.textTheme.titleLarge?.color,
            ),
          ),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary
                  .withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.calendar_month_rounded,
              size: 22,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildViewSelector(BuildContext context, bool isDark) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: isDark ? Colors.grey.shade800 : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: CalendarView.values.map((view) {
            final isSelected = _selectedView == view;
            final label = view == CalendarView.month
                ? 'Month'
                : view == CalendarView.week
                ? 'Week'
                : 'Day';
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _selectedView = view),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Theme.of(context).colorScheme.primary
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Center(
                    child: Text(
                      label,
                      style: AppTextStyles.googleSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? Colors.white
                            : theme.textTheme.bodySmall?.color ?? Colors.grey,
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildMonthNavigation(
    BuildContext context,
    DateTime focused,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final monthName = _getMonthName(focused.month);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildNavButton(
            icon: Icons.chevron_left_rounded,
            onTap: () {
              final newDate = DateTime(focused.year, focused.month - 1, 1);
              context.read<CalendarProvider>().focusOnDate(newDate);
            },
          ),
          Text(
            '$monthName ${focused.year}',
            style: AppTextStyles.googleSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: theme.textTheme.titleLarge?.color,
            ),
          ),
          _buildNavButton(
            icon: Icons.chevron_right_rounded,
            onTap: () {
              final newDate = DateTime(focused.year, focused.month + 1, 1);
              context.read<CalendarProvider>().focusOnDate(newDate);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNavButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(
          icon,
          size: 22,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Widget _buildCalendar(
    BuildContext context,
    DateTime focusedDay,
    List<dynamic> tasks,
    bool isDark,
  ) {
    switch (_selectedView) {
      case CalendarView.month:
        return _buildMonthView(context, focusedDay, tasks, isDark);
      case CalendarView.week:
        return _buildWeekView(context, focusedDay, tasks, isDark);
      case CalendarView.day:
        return _buildDayView(context, focusedDay, tasks, isDark);
    }
  }

  Widget _buildMonthView(
    BuildContext context,
    DateTime focusedDay,
    List<dynamic> tasks,
    bool isDark,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) => TableCalendar(
        firstDay: DateTime.utc(2020, 1, 1),
        lastDay: DateTime.utc(2030, 12, 31),
        focusedDay: focusedDay,
        calendarFormat: CalendarFormat.month,
        calendarStyle: const CalendarStyle(outsideDaysVisible: false),
        rowHeight: _monthRowHeight(context, focusedDay, constraints.maxWidth),
        headerVisible: false,
        daysOfWeekHeight: 32,
        daysOfWeekVisible: true,
        selectedDayPredicate: (day) {
          final provider = context.read<CalendarProvider>();
          return isSameDay(day, provider.state.selectedDate);
        },
        onDaySelected: (selectedDay, focusedDay) {
          final provider = context.read<CalendarProvider>();
          provider.selectDate(selectedDay);
          provider.focusOnDate(focusedDay);
        },
        onPageChanged: (focusedDay) {
          context.read<CalendarProvider>().focusOnDate(focusedDay);
        },
        daysOfWeekStyle: DaysOfWeekStyle(
          weekdayStyle: AppTextStyles.googleSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.grey.shade500,
          ),
          weekendStyle: AppTextStyles.googleSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.grey.shade500,
          ),
        ),
        calendarBuilders: CalendarBuilders(
          prioritizedBuilder: (context, day, _) => _buildDayCell(context, day),
        ),
      ),
    );
  }

  static const _labelStyle = TextStyle(
    fontSize: 11,
    height: 1.16,
    fontWeight: FontWeight.w500,
  );

  double _monthRowHeight(
    BuildContext context,
    DateTime month,
    double gridWidth,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    final width = (gridWidth / 7 - 6).clamp(1.0, double.infinity);
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: scaler,
    );
    double labelHeight = 0;
    final lastDay = DateUtils.getDaysInMonth(month.year, month.month);
    for (var day = 1; day <= lastDay; day++) {
      final label = _holidayLabel(DateTime(month.year, month.month, day));
      if (label.isEmpty) continue;
      painter.text = TextSpan(
        text: label,
        style: DefaultTextStyle.of(context).style.merge(_labelStyle),
      );
      painter.layout(maxWidth: width);
      labelHeight = max(labelHeight, painter.height);
    }
    painter.dispose();
    return max(48, scaler.scale(15) * 1.5 + 25 + labelHeight.ceil());
  }

  Widget _buildDayCell(BuildContext context, DateTime day) {
    final colors = Theme.of(context).colorScheme;
    final state = context.read<CalendarProvider>().state;
    final selected = isSameDay(day, state.selectedDate);
    final today = isSameDay(day, DateTime.now());
    final holiday = _holidayLabel(day);
    final hasTasks = state.tasks.any((task) => isSameDay(day, task.dueDate));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 3),
            constraints: const BoxConstraints(minWidth: 26),
            decoration: BoxDecoration(
              color: selected ? colors.primary : null,
              border: Border.all(
                color: today ? colors.onSurface : Colors.transparent,
                width: 1.5,
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${day.day}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: selected ? colors.onPrimary : colors.onSurface,
              ),
            ),
          ),
          if (holiday.isNotEmpty) ...[
            const SizedBox(height: 2),
            Container(width: 15, height: 2, color: colors.primary),
            const SizedBox(height: 2),
            Flexible(
              child: Text(
                holiday,
                textAlign: TextAlign.center,
                style: _labelStyle.copyWith(color: colors.onSurface),
              ),
            ),
          ],
          if (hasTasks)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.secondary,
                  shape: BoxShape.circle,
                ),
                child: const SizedBox.square(dimension: 4),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildWeekView(
    BuildContext context,
    DateTime focusedDay,
    List<dynamic> tasks,
    bool isDark,
  ) {
    final startOfWeek = focusedDay.subtract(
      Duration(days: focusedDay.weekday - 1),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                  .map(
                    (day) => Expanded(
                      child: Center(
                        child: Text(
                          day,
                          style: AppTextStyles.googleSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: List.generate(7, (index) {
              final day = startOfWeek.add(Duration(days: index));
              final provider = context.read<CalendarProvider>();
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    provider.selectDate(day);
                    provider.focusOnDate(day);
                  },
                  child: _buildDayCell(context, day),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildDayView(
    BuildContext context,
    DateTime focusedDay,
    List<dynamic> tasks,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final provider = context.read<CalendarProvider>();
    final tasks = provider.state.tasksForSelectedDate;

    return SizedBox(
      height: 400,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 24,
        itemBuilder: (context, index) {
          final hour = index;
          final hourTasks = tasks.where((t) {
            if (t.dueTime == null) return false;
            return t.dueTime!.hour == hour;
          }).toList();

          return Container(
            margin: const EdgeInsets.only(bottom: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 48,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      '${hour.toString().padLeft(2, '0')}:00',
                      style: AppTextStyles.googleSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey,
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 56),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.grey.shade800 : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark
                            ? Colors.grey.shade700
                            : Colors.grey.shade300,
                        width: 1.0,
                      ),
                    ),
                    padding: const EdgeInsets.all(8),
                    child: hourTasks.isNotEmpty
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: hourTasks
                                .map(
                                  (t) => Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 4,
                                          height: 16,
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .primary,
                                            borderRadius: BorderRadius.circular(
                                              2,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            t.title,
                                            style: AppTextStyles.googleSans(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: theme
                                                  .textTheme
                                                  .bodyLarge
                                                  ?.color,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                )
                                .toList(),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSelectedDayTasks(
    BuildContext context,
    DateTime selectedDay,
    List<dynamic> tasks,
    bool isDark,
  ) {
    final theme = Theme.of(context);
    final provider = context.read<CalendarProvider>();
    final tasks = provider.state.tasksForSelectedDate;
    final selected = selectedDay;
    final dateLabel =
        '${selected.day} ${_getMonthName(selected.month)} ${selected.year}';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                dateLabel,
                style: AppTextStyles.googleSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: theme.textTheme.titleLarge?.color,
                ),
              ),
              if (tasks.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${tasks.length} task${tasks.length > 1 ? 's' : ''}',
                    style: AppTextStyles.googleSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
            ],
          ),
          if (_holidayLabel(selectedDay).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _holidayLabel(selectedDay),
                style: theme.textTheme.titleSmall,
              ),
            ),
          const SizedBox(height: 12),
          if (tasks.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: isDark ? Colors.grey.shade800 : Colors.grey.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? Colors.grey.shade700 : Colors.grey.shade300,
                  width: 1.0,
                ),
              ),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      Icons.event_available_rounded,
                      size: 40,
                      color: Colors.grey.shade400,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No tasks for this day',
                      style: AppTextStyles.googleSans(
                        color: Colors.grey,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            ...tasks.map(
              (task) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TaskCard(task: task),
              ),
            ),
          const SizedBox(height: 80),
        ],
      ),
    );
  }

  String _getMonthName(int month) {
    const names = [
      '',
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return names[month];
  }
}
