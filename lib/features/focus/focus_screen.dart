import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/utils/helpers.dart';
import 'focus_provider.dart';

class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key});

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<FocusProvider>().loadData();
    });
  }

  Future<void> _confirmReset(FocusProvider timer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset focus history?'),
        content: const Text(
          'This stops the timer and permanently clears all focus sessions, including synced history. Your session count will return to 0/4.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Clear history'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await timer.resetHistory();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not finish resetting focus history.'),
        ),
      );
    }
  }

  Future<void> _editDuration(FocusProvider timer) async {
    final mode = timer.mode;
    double minutes = timer.minutes.toDouble();
    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${mode.label} duration',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 20),
                Text(
                  Helpers.formatDuration(Duration(minutes: minutes.round())),
                  style: Theme.of(context).textTheme.displaySmall,
                ),
                Slider(
                  value: minutes,
                  min: 1,
                  max: 360,
                  divisions: 359,
                  onChanged: (value) => update(() => minutes = value),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, minutes.round()),
                  child: const Text('Set duration'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || result == null) return;
    switch (mode) {
      case FocusMode.focus:
        timer.setDurations(focusDuration: result);
      case FocusMode.shortBreak:
        timer.setDurations(shortBreak: result);
      case FocusMode.longBreak:
        timer.setDurations(longBreak: result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final timer = context.watch<FocusProvider>();
    final state = timer.state;
    final colors = Theme.of(context).colorScheme;
    final idle = state.status == FocusStatus.idle;
    final paused = state.status == FocusStatus.paused;
    final playing = !idle && !paused;
    final background = colors.surface == Colors.white
        ? const Color(0xfff3f3f5)
        : Theme.of(context).scaffoldBackgroundColor;
    final shadow = BoxShadow(
      color: Colors.black.withValues(alpha: .07),
      blurRadius: 18,
      offset: const Offset(0, 7),
    );
    final secondary = TextStyle(color: colors.onSurfaceVariant, fontSize: 14);
    final buttonStyle = TextButton.styleFrom(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      minimumSize: const Size(0, 54),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      textStyle: Theme.of(context).textTheme.labelLarge!
          .copyWith(fontSize: 15, fontWeight: FontWeight.w600),
    );
    Widget action(String label, IconData icon, VoidCallback? onPressed) {
      return Expanded(
        child: DecoratedBox(
          decoration: BoxDecoration(
            boxShadow: [shadow],
            borderRadius: BorderRadius.circular(36),
          ),
          child: TextButton(
            onPressed: onPressed,
            style: buttonStyle,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  Icon(icon, size: 21),
                  const SizedBox(width: 6),
                  Text(label),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final duration = timer.minutes;
    final seconds = idle ? duration * 60 : state.remainingSeconds;
    final screen = MediaQuery.sizeOf(context);
    final available = screen.height - MediaQuery.paddingOf(context).vertical;
    final dialSize = math.min(
      (available - 418).clamp(252.0, 340.0),
      screen.width - 50,
    );
    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.surface,
                          shape: BoxShape.circle,
                          boxShadow: [shadow],
                        ),
                        child: IconButton(
                          tooltip: 'Back',
                          onPressed: () => Navigator.maybePop(context),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            const Text(
                              'Focus Session',
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -.8,
                              ),
                            ),
                            if (state.taskTitle != null)
                              Text(
                                state.taskTitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: secondary,
                              )
                            else
                              Text(
                                idle
                                    ? 'Ready to start'
                                    : paused
                                    ? 'Paused'
                                    : timer.isBreak
                                    ? 'On a break'
                                    : 'In progress',
                                style: secondary,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(40),
                      boxShadow: [shadow],
                    ),
                    child: Row(
                      children: [
                        for (final mode in FocusMode.values)
                          Expanded(
                            child: Semantics(
                              selected: timer.mode == mode,
                              child: TextButton(
                                onPressed: idle
                                    ? () => timer.selectMode(mode)
                                    : null,
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  minimumSize: const Size(0, 46),
                                  backgroundColor: timer.mode == mode
                                      ? colors.primary
                                      : Colors.transparent,
                                  disabledBackgroundColor: timer.mode == mode
                                      ? colors.primary
                                      : Colors.transparent,
                                  foregroundColor: timer.mode == mode
                                      ? colors.onPrimary
                                      : colors.onSurface,
                                  disabledForegroundColor: timer.mode == mode
                                      ? colors.onPrimary
                                      : colors.onSurfaceVariant,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    children: [
                                      if (timer.mode == mode &&
                                          mode == FocusMode.focus) ...[
                                        const Icon(
                                          Icons.timer_outlined,
                                          size: 17,
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        mode.label,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    timer.isBreak ? timer.mode.label : 'Deep Focus',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SizedBox.square(
                    dimension: dialSize,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _DialPainter(
                              state.progress,
                              colors.onSurface,
                            ),
                          ),
                        ),
                        Container(
                          width: dialSize * .70,
                          height: dialSize * .70,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: background,
                            border: Border.all(
                              color: colors.surface,
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: .12),
                                blurRadius: 26,
                                offset: const Offset(7, 15),
                              ),
                              BoxShadow(
                                color: colors.surface,
                                blurRadius: 18,
                                offset: const Offset(-7, -8),
                              ),
                            ],
                          ),
                        ),
                        Material(
                          elevation: 4,
                          shadowColor: Colors.black26,
                          color: colors.surface,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: idle ? () => _editDuration(timer) : null,
                            child: SizedBox.square(
                              dimension: dialSize * .54,
                              child: Center(
                                child: FractionallySizedBox(
                                  widthFactor: .81,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                      children: [
                                        Text(
                                          Helpers.formatTimer(
                                            Duration(seconds: seconds),
                                          ),
                                          style: const TextStyle(
                                            fontSize: 55,
                                            fontWeight: FontWeight.w300,
                                            letterSpacing: -1.5,
                                            fontFeatures: [
                                              FontFeature.tabularFigures(),
                                            ],
                                            height: 1.12,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              idle
                                                  ? '$duration min'
                                                  : 'of $duration min',
                                              style: secondary.copyWith(
                                                fontSize: 16,
                                              ),
                                            ),
                                            if (idle) ...[
                                              const SizedBox(width: 5),
                                              Icon(
                                                Icons.edit_outlined,
                                                size: 15,
                                                color: colors.onSurfaceVariant,
                                              ),
                                            ],
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: dialSize * .045,
                          left: dialSize * .13,
                          child: Text('0m', style: secondary),
                        ),
                        Positioned(
                          bottom: dialSize * .045,
                          right: dialSize * .13,
                          child: Text('${duration}m', style: secondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _Metric(
                          label: 'Session',
                          value:
                              '${state.currentSession} / ${state.totalSessions}',
                          trailing: Row(
                            children: [
                              const SizedBox(width: 10),
                              for (var i = 0; i < state.totalSessions; i++)
                                Container(
                                  width: 7,
                                  height: 7,
                                  margin: const EdgeInsets.only(right: 4),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i < state.currentSession
                                        ? colors.onSurface
                                        : colors.outlineVariant,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: _Metric(
                          label: 'Focused today',
                          value: Helpers.formatDuration(
                            Duration(minutes: state.todayFocusMinutes),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 26),
                  Row(
                    children: [
                      action(
                        'Reset',
                        Icons.restart_alt_rounded,
                        () => _confirmReset(timer),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: IconButton.filled(
                          tooltip: playing
                              ? 'Pause'
                              : paused
                              ? 'Resume'
                              : 'Start',
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(72),
                            backgroundColor: colors.primary,
                            elevation: 6,
                            shadowColor: Colors.black38,
                          ),
                          iconSize: 34,
                          onPressed: playing
                              ? timer.pause
                              : paused
                              ? timer.resume
                              : () => timer.start(),
                          icon: Icon(
                            playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: colors.onPrimary,
                          ),
                        ),
                      ),
                      action(
                        'Skip',
                        Icons.skip_next_outlined,
                        idle ? null : timer.skip,
                      ),
                    ],
                  ),
                  const SizedBox(height: 36),
                  const _History(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value, this.trailing});
  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final align = trailing == null
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start;
    return Column(
      crossAxisAlignment: align,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              Text(
                value,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.8,
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ],
    );
  }
}

class _History extends StatelessWidget {
  const _History();
  @override
  Widget build(BuildContext context) {
    final sessions = context.select((FocusProvider p) => p.state.sessions);
    final recent = sessions.where((s) => s.sessionType == 'focus').toList()
      ..sort((a, b) => b.startTime.compareTo(a.startTime));
    if (recent.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Recent sessions',
          style: TextStyle(fontSize: 19, fontWeight: FontWeight.w600),
        ),
        for (final session in recent.take(10))
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              session.isCompleted
                  ? Icons.check_circle_outline
                  : Icons.timelapse,
            ),
            title: Text(
              session.taskTitle ?? 'Focus',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(Helpers.formatRelativeTime(session.startTime)),
            trailing: Text('${session.actualDurationMinutes} min'),
          ),
      ],
    );
  }
}

class _DialPainter extends CustomPainter {
  const _DialPainter(this.progress, this.ink);
  final double progress;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.width / 2;
    canvas.translate(radius, radius);
    const start = math.pi * .75;
    const sweep = math.pi * 1.5;
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i <= 60; i++) {
      final direction = Offset.fromDirection(start + sweep * i / 60);
      paint.color = i <= progress * 60 ? ink : ink.withValues(alpha: .22);
      paint.strokeWidth = i % 5 == 0 ? 2 : 1.6;
      canvas.drawLine(
        direction * (radius - 4),
        direction * (radius - (i % 5 == 0 ? 17 : 12)),
        paint,
      );
    }
    canvas.rotate(start + sweep * progress);
    canvas.translate(radius - 23, 0);
    paint.color = ink;
    canvas.drawPath(
      Path()
        ..moveTo(4, 0)
        ..lineTo(-5, -5)
        ..lineTo(-5, 5)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_DialPainter oldDelegate) =>
      progress != oldDelegate.progress || ink != oldDelegate.ink;
}
