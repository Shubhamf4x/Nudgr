import '../../core/theme/glass.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'step_streak.dart';

import '../nutrition/diary_calendar.dart';
import 'steps_provider.dart';

class StepsScreen extends StatefulWidget {
  const StepsScreen({super.key});
  @override
  State<StepsScreen> createState() => _StepsScreenState();
}

class _StepsScreenState extends State<StepsScreen> {
  DateTime? selected;
  final scroll = ScrollController();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final provider = context.read<StepsProvider>();
      await provider.initialize();
      if (mounted &&
          TickerMode.valuesOf(context).enabled &&
          ModalRoute.isCurrentOf(context) == true) {
        await _ask();
      }
    });
  }

  Future<void> _ask() async {
    final blocked = await context.read<StepsProvider>().requestAccess();
    if (!blocked || !mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Allow step counting?'),
        content: Text(
          Theme.of(context).platform == TargetPlatform.iOS
              ? 'Allow Motion & Fitness in Settings to count steps on this iPhone.'
              : 'To count steps while your phone is locked, allow Physical activity in Android app permissions.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
    if (open == true && mounted) await openAppSettings();
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void select(DateTime d) => setState(
    () => selected = DateUtils.isSameDay(d, DateTime.now()) ? null : d,
  );

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StepsProvider>();
    final state = provider.state;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final today = DateUtils.dateOnly(DateTime.now());
    final day = selected == null || selected!.isAfter(today)
        ? today
        : selected!;
    final live = DateUtils.isSameDay(day, today);
    final record = provider.getRecordForDate(day);
    final steps = live ? state.todaySteps : record?.stepCount ?? 0;
    final minutes = record?.activeMinutes;
    final hours = record?.hourly ?? const <int>[];
    final goal = math.max(1, state.dailyGoal);
    final peak = hours.fold(1, math.max);
    final calories = dark ? const Color(0xffff8275) : const Color(0xffb34136);
    final activity = dark ? const Color(0xff82b7ff) : const Color(0xff315db2);
    final fmt = NumberFormat.decimalPattern();
    final previous = state.history.where((r) => r.stepCount > 0).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final loggedDays = previous.map((r) => r.date).toSet();
    final small = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    Widget metric(String label, String value, Color color) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.bodyMedium),
        FittedBox(
          child: Text(
            value,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              letterSpacing: -.7,
            ),
          ),
        ),
      ],
    );
    Widget panel(Widget child) => AppCard(
      margin: EdgeInsets.zero,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
    Widget detail(String label, String value, IconData icon, Color color) =>
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 21),
              const SizedBox(height: 8),
              metric(label, value, color),
              const SizedBox(height: 15),
              if (hours.length == 24 && hours.any((v) => v > 0)) ...[
                SizedBox(
                  height: 45,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final n in hours)
                        Expanded(
                          child: Center(
                            heightFactor: 1,
                            child: Container(
                              width: 3,
                              height: math.max(3.0, n * 45 / peak),
                              decoration: BoxDecoration(
                                color: n == 0 ? colors.outlineVariant : color,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 5),
                FittedBox(child: Text('00     06     12     18', style: small)),
              ] else
                Text(
                  live ? 'Today' : DateFormat.MMMd().format(day),
                  style: small,
                ),
            ],
          ),
        );
    final rings = AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (final (inset, value, color, label) in [
            (0.0, (minutes ?? 0) / 30, activity, 'Active minutes'),
            (.18, steps / goal, calories, 'Estimated calories'),
          ])
            FractionallySizedBox(
              widthFactor: 1 - inset * 2,
              heightFactor: 1 - inset * 2,
              child: CircularProgressIndicator(
                semanticsLabel: label,
                value: value.clamp(0, 1),
                color: color,
                backgroundColor: colors.surfaceContainerHighest,
                strokeWidth: 10,
                strokeCap: StrokeCap.round,
              ),
            ),
          Icon(
            Icons.directions_walk_rounded,
            color: colors.onSurface,
            size: 26,
          ),
        ],
      ),
    );
    final legend = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        metric('Calories burned', '${(steps * .04).round()} kcal', calories),
        const SizedBox(height: 14),
        metric(
          'Active minutes',
          minutes == null && steps > 0 ? '\u2014' : '${minutes ?? 0} min',
          activity,
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Steps')),
      body: state.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
              children: [
                DiaryCalendar(
                  selected: day,
                  loggedDays: loggedDays,
                  onChanged: select,
                  logLabel: 'steps recorded',
                ),
                const SizedBox(height: 16),
                panel(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.monitor_heart_outlined, size: 21),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Activity overview',
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 19),
                      LayoutBuilder(
                        builder: (_, box) =>
                            box.maxWidth < 270 ||
                                MediaQuery.textScalerOf(context).scale(14) > 22
                            ? Column(
                                children: [
                                  SizedBox(width: 126, child: rings),
                                  const SizedBox(height: 14),
                                  legend,
                                ],
                              )
                            : Row(
                                children: [
                                  Expanded(flex: 5, child: rings),
                                  const SizedBox(width: 24),
                                  Expanded(flex: 6, child: legend),
                                ],
                              ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        'Ring targets  /  ${(goal * .04).round()} kcal  /  30 min',
                        style: small,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: detail(
                        'Steps',
                        fmt.format(steps),
                        Icons.directions_walk_rounded,
                        dark
                            ? const Color(0xffed98db)
                            : const Color(0xff993f85),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: detail(
                        'Distance',
                        '${(steps * .00075).toStringAsFixed(2)} km',
                        Icons.route_outlined,
                        dark
                            ? const Color(0xffeae48a)
                            : const Color(0xff796307),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                StepStreak(day: day, loggedDays: loggedDays),
                const SizedBox(height: 10),
                Text(
                  Theme.of(context).platform == TargetPlatform.iOS
                      ? 'Distance, calories and active minutes are estimates. Motion & Fitness refreshes steps when you return.'
                      : 'Distance and calories are estimates. Active minutes count minutes with recorded steps.',
                  style: small,
                ),
                if (!live && record == null)
                  const Text('No steps recorded for this date.'),
                const SizedBox(height: 12),
                if (!state.hasSensor)
                  const Text('Step sensor unavailable on this device.')
                else if (!state.hasPermission)
                  FilledButton(
                    onPressed: _ask,
                    child: const Text('Allow activity tracking'),
                  )
                else ...[
                  if (!provider.notificationVisible)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Show live steps in notifications'),
                      trailing: TextButton(
                        onPressed: provider.enableNotification,
                        child: const Text('Enable'),
                      ),
                    ),
                ],
                if (previous.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text('Step history', style: theme.textTheme.titleLarge),
                  for (final r in previous.take(7))
                    AppCard(
                      margin: const EdgeInsets.only(top: 8),
                      child: ListTile(
                        onTap: () {
                          select(DateTime.parse(r.date));
                          ScrollPosition? position = scroll.hasClients
                              ? scroll.position
                              : null;
                          position?.animateTo(
                            0,
                            duration: const Duration(milliseconds: 300),
                            curve: Curves.easeOut,
                          );
                        },
                        title: Text(
                          DateFormat.MMMEd().format(DateTime.parse(r.date)),
                        ),
                        trailing: Text(fmt.format(r.stepCount)),
                      ),
                    ),
                ],
              ],
            ),
    );
  }
}
