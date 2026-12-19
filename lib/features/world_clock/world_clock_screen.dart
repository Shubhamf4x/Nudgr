import '../../core/theme/glass.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as data;
import 'package:timezone/timezone.dart' as tz;

import 'countries.dart';

class WorldClockScreen extends StatefulWidget {
  const WorldClockScreen({super.key});
  @override
  State<WorldClockScreen> createState() => _WorldClockScreenState();
}

class _WorldClockScreenState extends State<WorldClockScreen>
    with WidgetsBindingObserver {
  late final SharedPreferences prefs;
  late final Timer timer;
  bool ready = false;
  bool military = false;
  List<String> codes = [];
  DateTime now = DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!tz.timeZoneDatabase.isInitialized) {
      data.initializeTimeZones();
    }
    _load();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (DateTime.now().millisecondsSinceEpoch ~/ 60000 !=
          now.millisecondsSinceEpoch ~/ 60000) {
        _refresh();
      }
    });
  }

  void _refresh() => setState(() => now = DateTime.now());
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    timer.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _load() async {
    prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    military = prefs.getBool('world_clock_24h') ?? false;
    final saved = prefs.getStringList('world_clock_countries');
    if (saved == null) {
      final zones = {
        ...legacyZones,
        for (final e in countries.entries)
          if (e.key != 'XK') e.value.$2: e.key,
      };
      final selected = <String>{...defaultCountries};
      for (final raw
          in prefs.getStringList('world_clock_cities') ?? <String>[]) {
        final parts = raw.split('|');
        if (parts.length < 2) continue;
        final code = zones[parts[1]];
        if (code != null) selected.add(code);
      }
      codes = selected.toList();
      _save();
    } else {
      codes = saved.where(countries.containsKey).toSet().toList();
    }
    setState(() => ready = true);
  }

  Future<void> _save() => prefs.setStringList('world_clock_countries', codes);

  Future<void> _add() async {
    var query = '';
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final available = countries.keys
              .where(
                (c) =>
                    !codes.contains(c) &&
                    ('${countries[c]!.$1} $c ${const {'GB': 'UK', 'US': 'USA', 'AE': 'UAE'}[c] ?? ''}'
                        .toLowerCase()
                        .contains(query)),
              )
              .toList();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * .68,
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search countries',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (s) =>
                        update(() => query = s.trim().toLowerCase()),
                  ),
                  Expanded(
                    child: available.isEmpty
                        ? const Center(child: Text('No matching countries'))
                        : ListView.builder(
                            itemCount: available.length,
                            itemBuilder: (context, i) => ListTile(
                              title: Text(countries[available[i]]!.$1),
                              trailing: const Icon(Icons.add),
                              onTap: () => Navigator.pop(context, available[i]),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (!mounted || result == null) return;
    setState(() => codes.add(result));
    await _save();
  }

  String offset(DateTime date) {
    final m = date.timeZoneOffset.inMinutes;
    return "UTC${m < 0 ? '-' : '+'}${m.abs() ~/ 60}:${(m.abs() % 60).toString().padLeft(2, '0')}";
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final format = military ? DateFormat.Hm() : DateFormat.jm();
    return Scaffold(
      appBar: AppBar(
        title: const Text('World Time'),
        actions: [
          TextButton(
            onPressed: !ready
                ? null
                : () {
                    setState(() => military = !military);
                    prefs.setBool('world_clock_24h', military);
                  },
            child: Text(military ? '24h' : '12h'),
          ),
          IconButton(
            tooltip: 'Add country',
            icon: const Icon(Icons.add_rounded),
            onPressed: ready ? _add : null,
          ),
        ],
      ),
      body: !ready
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
              itemCount: codes.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppCard(
                        color: colors.primary,
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.all(22),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Your time',
                                style: TextStyle(color: colors.onPrimary),
                              ),
                              FittedBox(
                                child: Text(
                                  format.format(now),
                                  style: theme.textTheme.displaySmall?.copyWith(
                                    color: colors.onPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                '${DateFormat.MMMEd().format(now)}  /  ${offset(now)}',
                                style: TextStyle(color: colors.onPrimary),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
                        child: Text(
                          'Capital time for countries with multiple zones',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  );
                }
                final code = codes[i - 1];
                final (name, zone) = countries[code]!;
                final time = tz.TZDateTime.from(now, tz.getLocation(zone));
                return Dismissible(
                  key: ValueKey(code),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) {
                    setState(() => codes.remove(code));
                    _save();
                  },
                  background: Align(
                    alignment: Alignment.centerRight,
                    child: Icon(Icons.delete_outline, color: colors.error),
                  ),
                  child: AppCard(
                    margin: const EdgeInsets.only(top: 9),
                    child: Padding(
                      padding: const EdgeInsets.all(17),
                      child: Row(
                        children: [
                          Icon(
                            time.hour >= 6 && time.hour < 18
                                ? Icons.wb_sunny_outlined
                                : Icons.nightlight_outlined,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 6,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(name, style: theme.textTheme.titleMedium),
                                Text(
                                  offset(time),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 5,
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  FittedBox(
                                    child: Text(
                                      format.format(time),
                                      style: theme.textTheme.titleLarge,
                                    ),
                                  ),
                                  Text(
                                    DateFormat.MMMEd().format(time),
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
