import 'package:flutter/material.dart';

import '../../shared/models/food_entry.dart';

class DiaryCalendar extends StatelessWidget {
  const DiaryCalendar({
    super.key,
    this.logLabel = 'food logged',
    required this.selected,
    required this.loggedDays,
    required this.onChanged,
  });
  final String logLabel;
  final DateTime selected;
  final Set<String> loggedDays;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    final dates = MaterialLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final today = DateUtils.dateOnly(DateTime.now());
    DateTime offset(int n) =>
        DateTime(selected.year, selected.month, selected.day + n);
    final start = -((selected.weekday - dates.firstDayOfWeekIndex) % 7);
    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous week',
              onPressed: () => onChanged(offset(-7)),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: TextButton.icon(
                icon: const Icon(Icons.calendar_month_outlined, size: 18),
                label: Text(dates.formatMonthYear(selected)),
                onPressed: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: selected,
                    firstDate: DateTime(1),
                    lastDate: today,
                  );
                  if (date != null && context.mounted) onChanged(date);
                },
              ),
            ),
            IconButton(
              tooltip: 'Next week',
              onPressed: offset(start + 7).isAfter(today)
                  ? null
                  : () =>
                        onChanged(offset(7).isAfter(today) ? today : offset(7)),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Row(
          children: List.generate(7, (index) {
            final date = offset(start + index);
            final active = DateUtils.isSameDay(date, selected);
            final logged = loggedDays.contains(FoodEntry.dayKey(date));
            final enabled = !date.isAfter(today);
            final ink = active
                ? colors.onPrimary
                : enabled
                ? colors.onSurface
                : Theme.of(context).disabledColor;
            return Expanded(
              child: Semantics(
                button: true,
                selected: active,
                enabled: enabled,
                label:
                    '${dates.formatFullDate(date)}${logged ? ', $logLabel' : ''}',
                child: InkWell(
                  key: ValueKey(FoodEntry.dayKey(date)),
                  onTap: enabled ? () => onChanged(date) : null,
                  borderRadius: BorderRadius.circular(14),
                  child: ExcludeSemantics(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: active ? colors.primary : null,
                      ),
                      child: Column(
                        children: [
                          Text(
                            dates.narrowWeekdays[date.weekday % 7],
                            style: TextStyle(color: ink, fontSize: 12),
                          ),
                          Text(
                            '${date.day}',
                            style: TextStyle(
                              color: ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 3),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: logged ? ink : Colors.transparent,
                            ),
                            child: const SizedBox.square(dimension: 4),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
