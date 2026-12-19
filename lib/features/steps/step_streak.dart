import '../../core/theme/glass.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

String _key(DateTime date) => date.toIso8601String().substring(0, 10);
DateTime _offset(DateTime day, int offset) =>
    DateTime(day.year, day.month, day.day + offset);

int streakAt(Set<String> logged, DateTime day, DateTime today) {
  final grace = DateUtils.isSameDay(day, today) && !logged.contains(_key(day))
      ? 1
      : 0;
  var count = 0;
  while (logged.contains(_key(_offset(day, -count - grace)))) {
    count++;
  }
  return count;
}

class StepStreak extends StatelessWidget {
  const StepStreak({super.key, required this.day, required this.loggedDays});
  final DateTime day;
  final Set<String> loggedDays;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final today = DateTime.now();
    final count = streakAt(loggedDays, day, today);
    final pending =
        DateUtils.isSameDay(day, today) && !loggedDays.contains(_key(day));
    final days = List.generate(7, (i) => _offset(day, i - 6));
    return AppCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    color: colors.onPrimary,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$count-day streak',
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        pending && count > 0
                            ? 'Walk today to keep it going'
                            : 'Consecutive days with steps',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                for (final d in days) Expanded(child: _day(context, d)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _day(BuildContext context, DateTime date) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final done = loggedDays.contains(_key(date));
    final selected = DateUtils.isSameDay(date, day);
    return Semantics(
      label:
          '${DateFormat.MMMEd().format(date)}, ${done ? "steps recorded" : "no steps recorded"}',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            MaterialLocalizations.of(context).narrowWeekdays[date.weekday % 7],
            style: theme.textTheme.labelSmall?.copyWith(
              color: selected ? colors.onSurface : colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? colors.primary : colors.surfaceContainerHighest,
              border: selected
                  ? Border.all(color: colors.primary, width: 1.4)
                  : null,
            ),
            child: done
                ? Icon(Icons.check_rounded, color: colors.onPrimary, size: 17)
                : Icon(Icons.circle, size: 5, color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
