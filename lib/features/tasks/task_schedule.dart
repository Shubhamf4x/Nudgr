import '../../core/theme/glass.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../shared/models/task_model.dart';
import 'tasks_provider.dart';
import 'add_task_screen.dart';

DateTime scheduledTime(TaskModel task) {
  final date = task.dueDate ?? task.dueTime!;
  final time = task.dueTime;
  return DateTime(
    date.year,
    date.month,
    date.day,
    time?.hour ?? 23,
    time?.minute ?? 59,
    59,
    999,
  );
}

int bySchedule(TaskModel a, TaskModel b) =>
    scheduledTime(a).compareTo(scheduledTime(b));

List<TaskModel> upcoming(Iterable<TaskModel> tasks, DateTime now) =>
    (tasks
            .where(
              (t) =>
                  !t.isCompleted &&
                  (t.dueDate != null || t.dueTime != null) &&
                  !scheduledTime(t).isBefore(now),
            )
            .toList()
          ..sort(bySchedule))
        .take(2)
        .toList();

class UpNext extends StatefulWidget {
  const UpNext({super.key, required this.onShowAll});
  final VoidCallback onShowAll;
  @override
  State<UpNext> createState() => _UpNextState();
}

class _UpNextState extends State<UpNext> with WidgetsBindingObserver {
  Timer? _expiry;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() {});
  }

  @override
  void dispose() {
    _expiry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final items = upcoming(context.watch<TasksProvider>().state.tasks, now);
    _expiry?.cancel();
    if (items.isEmpty) return const SizedBox.shrink();
    _expiry = Timer(
      scheduledTime(items.first).difference(now) +
          const Duration(milliseconds: 1),
      () {
        if (mounted) setState(() {});
      },
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 18, 22, 0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Up next',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton(
                onPressed: widget.onShowAll,
                child: const Text('Show all'),
              ),
            ],
          ),
          for (final task in items) ScheduleCard(task: task, showDate: true),
        ],
      ),
    );
  }
}

class ScheduleCard extends StatelessWidget {
  const ScheduleCard({super.key, required this.task, this.showDate = false});
  final TaskModel task;
  final bool showDate;
  static Color marker(TaskModel task) => task.isCompleted
      ? const Color(0xff93949b)
      : switch (task.priority) {
          'high' => const Color(0xffec8068),
          'low' => const Color(0xff5296da),
          _ => const Color(0xff8b78eb),
        };
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = task.dueTime;
    final when = [
      if (showDate)
        DateUtils.isSameDay(scheduledTime(task), DateTime.now())
            ? 'Today'
            : DateFormat.MMMd().format(scheduledTime(task)),
      time == null ? 'All day' : TimeOfDay.fromDateTime(time).format(context),
    ].join('  /  ');
    return AppCard(
      margin: const EdgeInsets.only(top: 9),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => AddTaskScreen(existingTask: task)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 16),
          child: Row(
            children: [
              if (showDate)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(Icons.event_note_rounded, size: 20),
                )
              else
                Container(
                  width: 4,
                  height: 42,
                  decoration: BoxDecoration(
                    color: marker(task),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      when,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      task.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        decoration: task.isCompleted
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                    if (!showDate && (task.description ?? '').isNotEmpty)
                      Text(
                        task.description!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              if (showDate)
                const Icon(Icons.arrow_forward_ios_rounded, size: 15)
              else
                Checkbox(
                  value: task.isCompleted,
                  onChanged: (_) =>
                      context.read<TasksProvider>().toggleTask(task),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
