import 'package:equatable/equatable.dart';

class StepDayModel extends Equatable {
  final String date;
  final int stepCount;
  final int? activeMinutes;
  final List<int> hourly;
  final int sensorBaseline;
  final int lastSensorValue;
  final DateTime lastUpdated;

  const StepDayModel({
    required this.date,
    required this.stepCount,
    this.activeMinutes,
    this.hourly = const [],
    this.sensorBaseline = 0,
    this.lastSensorValue = 0,
    required this.lastUpdated,
  });

  factory StepDayModel.fromJson(Map<String, dynamic> json) => StepDayModel(
    date: json['date'] as String,
    activeMinutes: json['activeMinutes'] as int?,
    hourly:
        (json['hourly'] as List?)
            ?.map((value) => value is int ? value : 0)
            .toList() ??
        const [],
    stepCount: json['stepCount'] as int? ?? 0,
    sensorBaseline: json['sensorBaseline'] as int? ?? 0,
    lastSensorValue: json['lastSensorValue'] as int? ?? 0,
    lastUpdated: DateTime.parse(json['lastUpdated'] as String),
  );

  Map<String, dynamic> toJson() => {
    'date': date,
    if (activeMinutes != null) 'activeMinutes': activeMinutes,
    if (hourly.isNotEmpty) 'hourly': hourly,
    'stepCount': stepCount,
    'sensorBaseline': sensorBaseline,
    'lastSensorValue': lastSensorValue,
    'lastUpdated': lastUpdated.toIso8601String(),
  };

  StepDayModel copyWith({
    String? date,
    int? stepCount,
    int? sensorBaseline,
    int? lastSensorValue,
    DateTime? lastUpdated,
  }) => StepDayModel(
    date: date ?? this.date,
    activeMinutes: activeMinutes,
    hourly: hourly,
    stepCount: stepCount ?? this.stepCount,
    sensorBaseline: sensorBaseline ?? this.sensorBaseline,
    lastSensorValue: lastSensorValue ?? this.lastSensorValue,
    lastUpdated: lastUpdated ?? this.lastUpdated,
  );

  @override
  List<Object?> get props => [
    date,
    stepCount,
    sensorBaseline,
    lastSensorValue,
    activeMinutes,
    hourly,
  ];
}
