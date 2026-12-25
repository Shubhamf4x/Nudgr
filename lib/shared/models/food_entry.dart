enum Meal {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner'),
  snack('Snack');

  const Meal(this.label);
  final String label;
}

class FoodEntry {
  const FoodEntry({
    required this.id,
    required this.day,
    required this.meal,
    required this.name,
    required this.protein,
    required this.carbs,
    required this.fat,
    this.labelCalories,
    this.updatedAt,
  });
  final DateTime? updatedAt;
  final String id, day, name;
  final Meal meal;
  final double protein, carbs, fat;
  final double? labelCalories;
  double get calories => labelCalories ?? protein * 4 + carbs * 4 + fat * 9;

  static String dayKey(DateTime date) => DateTime(
    date.year,
    date.month,
    date.day,
  ).toIso8601String().split('T').first;

  Map<String, dynamic> toJson() => {
    'id': id,
    'day': day,
    'name': name,
    'meal': meal.name,
    'protein': protein,
    'carbs': carbs,
    'fat': fat,
    'labelCalories': labelCalories,
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
  };
  factory FoodEntry.fromJson(Map<String, dynamic> row) => FoodEntry(
    id: row['id'],
    day: row['day'],
    name: row['name'],
    meal: Meal.values.byName(row['meal']),
    protein: (row['protein'] as num).toDouble(),
    carbs: (row['carbs'] as num).toDouble(),
    fat: (row['fat'] as num).toDouble(),
    labelCalories: (row['labelCalories'] as num?)?.toDouble(),
    updatedAt: DateTime.tryParse('${row['updatedAt']}'),
  );
}

String nutrientAmount(double value) =>
    value.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
