import '../../core/theme/glass.dart';

import 'package:flutter/material.dart';

import '../../core/services/database_service.dart';
import '../../core/services/sync_service.dart';
import '../../shared/models/food_entry.dart';

class NutritionSummary extends StatefulWidget {
  const NutritionSummary({super.key, required this.entries});
  final List<FoodEntry> entries;
  @override
  State<NutritionSummary> createState() => _NutritionSummaryState();
}

class _NutritionSummaryState extends State<NutritionSummary> {
  static const labels = ['Energy', 'Carbs', 'Fat', 'Protein'];
  final db = DatabaseService.getInstance();

  Future<void> _editTargets() async {
    final form = GlobalKey<FormState>();
    final values = {...db.nutritionTargets};
    final targets = await showDialog<Map<String, double>>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Daily targets'),
        scrollable: true,
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final label in labels)
                TextFormField(
                  initialValue: values[label]?.toString(),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: label,
                    suffixText: label == 'Energy' ? 'kcal' : 'g',
                  ),
                  validator: (s) {
                    if (s == null || s.trim().isEmpty) return null;
                    final n = double.tryParse(s.trim().replaceAll(',', '.'));
                    return n != null && n.isFinite && n >= 0.1 && n <= 1000000
                        ? null
                        : 'Enter 0.1 to 1,000,000';
                  },
                  onSaved: (s) {
                    final n = double.tryParse(
                      (s ?? '').trim().replaceAll(',', '.'),
                    );
                    if (n == null) {
                      values.remove(label);
                    } else {
                      values[label] = n;
                    }
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                form.currentState!.save();
                Navigator.pop(dialog, values);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (!mounted || targets == null) return;
    try {
      await db.saveNutritionTargets(
        targets,
        at: DateTime.now().toIso8601String(),
      );
      await SyncService.getInstance().saveTargetsToFirestore();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t save targets. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final goals = db.nutritionTargets;
    double total(double Function(FoodEntry) get) =>
        widget.entries.fold(0.0, (sum, e) => sum + get(e));
    final energy = total((e) => e.calories).round();
    final kcalGoal = goals['Energy'];
    final macros = [
      ('Carbs', total((e) => e.carbs), const Color(0xffb57a19)),
      ('Fat', total((e) => e.fat), const Color(0xffcd5843)),
      ('Protein', total((e) => e.protein), const Color(0xff6864b2)),
    ];
    return AppCard(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 14,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        kcalGoal == null
                            ? '$energy kcal'
                            : '$energy/${nutrientAmount(kcalGoal)} kcal',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                if (goals.isEmpty)
                  TextButton(
                    onPressed: _editTargets,
                    child: const Text('Set targets'),
                  )
                else
                  IconButton(
                    onPressed: _editTargets,
                    tooltip: 'Daily targets',
                    icon: const Icon(Icons.tune, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                for (final m in macros)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 28,
                        child: CircularProgressIndicator(
                          value: goals[m.$1] == null
                              ? 0
                              : (m.$2 / goals[m.$1]!).clamp(0, 1).toDouble(),
                          color: m.$3,
                          backgroundColor: m.$3.withValues(alpha: 0.20),
                          strokeWidth: 4,
                          strokeCap: StrokeCap.round,
                          semanticsLabel: m.$1,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${nutrientAmount(m.$2)}${goals[m.$1] == null ? '' : '/${nutrientAmount(goals[m.$1]!)}'} g',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(m.$1, style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
