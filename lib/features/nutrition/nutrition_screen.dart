import 'dart:async';

import '../../core/theme/glass.dart';

import 'package:flutter/material.dart';

import '../../core/services/database_service.dart';
import '../../core/services/sync_service.dart';
import '../../shared/models/food_entry.dart';
import 'food_editor.dart';
import 'diary_calendar.dart';
import 'nutrition_summary.dart';

class NutritionScreen extends StatefulWidget {
  const NutritionScreen({super.key});
  @override
  State<NutritionScreen> createState() => _NutritionScreenState();
}

class _NutritionScreenState extends State<NutritionScreen> {
  DateTime _day = DateUtils.dateOnly(DateTime.now());
  late final StreamSubscription<void> _restored;

  @override
  void initState() {
    super.initState();
    _restored = SyncService.getInstance().restored.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _restored.cancel();
    super.dispose();
  }

  Future<void> _open([FoodEntry? entry]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => FoodEditor(day: _day, entry: entry),
      ),
    );
    if (mounted && saved == true) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final diary = DatabaseService.getInstance().getFoodDiary();
    final entries = diary
        .where((e) => e.day == FoodEntry.dayKey(_day))
        .toList();
    return Scaffold(
      appBar: AppBar(title: const Text('NutriTracker')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
          children: [
            DiaryCalendar(
              selected: _day,
              loggedDays: diary.map((e) => e.day).toSet(),
              onChanged: (date) => setState(() => _day = date),
            ),
            const SizedBox(height: 16),
            NutritionSummary(entries: entries),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text('Food diary', style: theme.textTheme.titleLarge),
                ),
                FilledButton.icon(
                  onPressed: () => _open(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add food'),
                ),
              ],
            ),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No food logged for this day.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            for (final meal in Meal.values)
              if (entries.any((e) => e.meal == meal)) ...[
                const SizedBox(height: 18),
                Text(meal.label, style: theme.textTheme.titleSmall),
                for (final e in entries.where((e) => e.meal == meal))
                  AppCard(
                    margin: const EdgeInsets.only(top: 8),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      onTap: () => _open(e),
                      title: Text(e.name),
                      subtitle: Text(
                        '${nutrientAmount(e.protein)} g protein · ${nutrientAmount(e.carbs)} g carbs · ${nutrientAmount(e.fat)} g fat',
                      ),
                      trailing: Text('${e.calories.round()} kcal'),
                    ),
                  ),
              ],
          ],
        ),
      ),
    );
  }
}
