import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/services/database_service.dart';
import '../../core/services/sync_service.dart';
import '../../shared/models/food_entry.dart';

class FoodEditor extends StatefulWidget {
  const FoodEditor({super.key, required this.day, this.entry});
  final DateTime day;
  final FoodEntry? entry;
  @override
  State<FoodEditor> createState() => _FoodEditorState();
}

class _FoodEditorState extends State<FoodEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.entry?.name);
  late final _protein = _number(widget.entry?.protein);
  late final _carbs = _number(widget.entry?.carbs);
  late final _fat = _number(widget.entry?.fat);
  late final _calories = _number(widget.entry?.labelCalories);
  late Meal _meal = widget.entry?.meal ?? Meal.breakfast;
  bool _saving = false;
  TextEditingController _number(double? value) => TextEditingController(
    text: value?.toString().replaceFirst(RegExp(r'\.0$'), ''),
  );
  @override
  void dispose() {
    for (final field in [_name, _protein, _carbs, _fat, _calories]) {
      field.dispose();
    }
    super.dispose();
  }

  double? _parse(String value) =>
      double.tryParse(value.trim().replaceAll(',', '.'));
  Widget _amount(
    String label,
    TextEditingController field, {
    bool optional = false,
  }) => TextFormField(
    controller: field,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    decoration: InputDecoration(
      labelText: label,
      suffixText: optional ? 'kcal' : 'g',
      helperText: optional ? 'Leave blank to estimate from macros.' : null,
    ),
    validator: (text) {
      if (optional && (text ?? '').trim().isEmpty) return null;
      final n = _parse(text ?? '');
      return n == null || !n.isFinite || n < 0 || n > 1000000
          ? 'Enter a valid amount'
          : null;
    },
  );

  Future<void> _commit({bool delete = false}) async {
    if (_saving || (!delete && !_form.currentState!.validate())) return;
    setState(() => _saving = true);
    try {
      final db = DatabaseService.getInstance();
      final sync = SyncService.getInstance();
      if (delete) {
        await Future.wait([
          db.deleteFoodEntry(widget.entry!.id),
          sync.deleteFoodFromFirestore(widget.entry!.id),
        ]);
      } else {
        final entry = FoodEntry(
          id: widget.entry?.id ?? const Uuid().v4(),
          day: FoodEntry.dayKey(widget.day),
          name: _name.text.trim(),
          meal: _meal,
          protein: _parse(_protein.text)!,
          carbs: _parse(_carbs.text)!,
          fat: _parse(_fat.text)!,
          labelCalories: _parse(_calories.text),
          updatedAt: DateTime.now(),
        );
        await Future.wait([
          db.saveFoodEntry(entry),
          sync.saveFoodToFirestore(entry),
        ]);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t save this change. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.entry == null ? 'Add food' : 'Edit food'),
    ),
    body: SafeArea(
      child: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: _name,
              maxLength: 200,
              autofocus: widget.entry == null,
              decoration: const InputDecoration(labelText: 'Food or dish'),
              validator: (s) =>
                  s == null || s.trim().isEmpty ? 'Enter a food name' : null,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<Meal>(
              initialValue: _meal,
              decoration: const InputDecoration(labelText: 'Meal'),
              items: Meal.values
                  .map((m) => DropdownMenuItem(value: m, child: Text(m.label)))
                  .toList(),
              onChanged: (m) {
                if (m != null) setState(() => _meal = m);
              },
            ),
            const SizedBox(height: 24),
            Text(
              'For the portion you ate',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            for (final field in [
              ('Protein', _protein),
              ('Carbs', _carbs),
              ('Fat', _fat),
            ]) ...[_amount(field.$1, field.$2), const SizedBox(height: 14)],
            _amount('Calories (optional)', _calories, optional: true),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _saving ? null : () => _commit(),
              child: const Text('Save food'),
            ),
            if (widget.entry != null)
              TextButton(
                onPressed: _saving
                    ? null
                    : () async {
                        final remove = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Remove this food?'),
                            content: Text(widget.entry!.name),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Remove'),
                              ),
                            ],
                          ),
                        );
                        if (mounted && remove == true) {
                          await _commit(delete: true);
                        }
                      },
                child: const Text('Remove food'),
              ),
          ],
        ),
      ),
    ),
  );
}
