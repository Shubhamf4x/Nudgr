import '../../shared/models/task_model.dart';

import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;

import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest_all.dart' as tz_data;

import '../../core/theme/app_text_styles.dart';
import '../../core/constants/color_constants.dart';

class NotificationItem {
  final String id;
  final String title;
  final String body;
  final String type;
  final bool isRead;
  final DateTime createdAt;
  final Map<String, dynamic>? data;

  const NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.isRead = false,
    required this.createdAt,
    this.data,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) =>
      NotificationItem(
        id: json['id'] as String,
        title: json['title'] as String,
        body: json['body'] as String,
        type: json['type'] as String,
        isRead: json['isRead'] as bool? ?? false,
        createdAt: DateTime.parse(json['createdAt'] as String),
        data: json['data'] as Map<String, dynamic>?,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'body': body,
    'type': type,
    'isRead': isRead,
    'createdAt': createdAt.toIso8601String(),
    'data': data,
  };

  NotificationItem copyWith({bool? isRead}) => NotificationItem(
    id: id,
    title: title,
    body: body,
    type: type,
    isRead: isRead ?? this.isRead,
    createdAt: createdAt,
    data: data,
  );
}

class NotificationService {
  static NotificationService? _instance;
  static SharedPreferences? _prefs;
  static final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  List<NotificationItem> _notifications = [];
  static bool _initialized = false;

  NotificationService._();

  static NotificationService getInstance() {
    _instance ??= NotificationService._();
    return _instance!;
  }

  Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
    _loadNotifications();

    if (!_initialized) {
      tz_data.initializeTimeZones();

      try {
        final tzInfo = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(tzInfo.identifier));
      } catch (_) {
        try {
          final offset = DateTime.now().timeZoneOffset;
          final name =
              'Etc/GMT${offset.isNegative ? '+' : '-'}${offset.inHours.abs()}';
          tz.setLocalLocation(tz.getLocation(name));
        } catch (_) {}
      }

      const androidSettings = AndroidInitializationSettings(
        'ic_nudgr_notification',
      );
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _localNotifications.initialize(settings);
      await _createNotificationChannel();
      _initialized = true;
    }
  }

  Future<void> _createNotificationChannel() async {
    const channel = AndroidNotificationChannel(
      'task_reminders',
      'Task Reminders',
      description: 'Notifications for task due times',
      importance: Importance.high,
      enableVibration: true,
      enableLights: true,
    );
    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  List<NotificationItem> get notifications => List.unmodifiable(_notifications);
  Future<void> _alertWork = Future.value();
  int _alertRevision = 0;

  Future<void> _queueAlertWork(Future<void> Function(int) action) {
    final revision = ++_alertRevision;
    final work = _alertWork.then((_) => action(revision));
    _alertWork = work.catchError((Object _) {});
    return work;
  }

  static const _androidTasks = MethodChannel('com.nudgr.nudgr/tasks');

  static Future<void> refreshUpcoming() async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _androidTasks.invokeMethod<void>('refresh');
    }
  }

  Future<void> restoreAlerts(List<TaskModel> tasks) =>
      _queueAlertWork((revision) => _restoreAlerts(tasks, revision));

  Future<void> _restoreAlerts(List<TaskModel> tasks, int revision) async {
    if (revision != _alertRevision) return;
    await refreshUpcoming();
    final pending = await _localNotifications.pendingNotificationRequests();
    final wanted = <int>{};
    final now = DateTime.now();
    for (final task in tasks.where((t) => !t.isCompleted)) {
      if (revision != _alertRevision) return;
      final id = task.id.hashCode.abs() % 2147483647;
      if (defaultTargetPlatform != TargetPlatform.android &&
          task.dueTime?.isAfter(now) == true) {
        wanted.add(id);
        await scheduleTaskNotification(
          task.id,
          task.title,
          task.dueTime!,
          record: false,
        );
      }
      if (revision != _alertRevision) return;
      if (task.reminderTime?.isAfter(now) == true &&
          (defaultTargetPlatform != TargetPlatform.android ||
              task.dueTime == null ||
              task.reminderTime!.isBefore(
                task.dueTime!.subtract(const Duration(minutes: 5)),
              ))) {
        wanted.add(id + 1);
        await scheduleTaskReminder(
          task.id,
          task.title,
          task.reminderTime!,
          record: false,
        );
      }
    }
    for (final entry in pending) {
      if (revision != _alertRevision) return;
      if ((entry.title == 'Task Due Now' || entry.title == 'Task Reminder') &&
          !wanted.contains(entry.id)) {
        await _localNotifications.cancel(entry.id);
      }
    }
  }

  static const _focusAlertId = 2147483600;
  static Future<void> _focusWork = Future.value();

  static void setFocusAlert(DateTime? at, String title) {
    _focusWork = _focusWork.then((_) async {
      try {
        await _localNotifications.cancel(_focusAlertId);
        if (at == null || !at.isAfter(DateTime.now())) return;
        await getInstance()._zonedScheduleWithFallback(
          _focusAlertId,
          title,
          'Open Nudgr when you’re ready to continue.',
          tz.TZDateTime.from(at, tz.local),
          const NotificationDetails(
            android: AndroidNotificationDetails(
              'focus_timer',
              'Focus timer',
              channelDescription: 'Alerts when a focus session or break ends',
              importance: Importance.high,
              priority: Priority.high,
              icon: 'ic_nudgr_notification',
              category: AndroidNotificationCategory.alarm,
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentSound: true,
            ),
          ),
        );
      } catch (_) {}
    });
  }

  Future<void> suspendAccountAlerts() => _queueAlertWork((_) async {
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _androidTasks.invokeMethod<void>('suspend');
    }
    await _localNotifications.cancelAll();
  });

  void reloadForOwner() {
    _notifications = [];
    _loadNotifications();
  }

  void _loadNotifications() {
    final jsonString = _prefs?.getString('notifications');
    if (jsonString != null) {
      final jsonList = jsonDecode(jsonString) as List<dynamic>;
      _notifications = jsonList
          .map((e) => NotificationItem.fromJson(e as Map<String, dynamic>))
          .toList();
    }
  }

  Future<void> _saveNotifications() async {
    final jsonList = _notifications.map((n) => n.toJson()).toList();
    await _prefs!.setString('notifications', jsonEncode(jsonList));
  }

  Future<void> addNotification({
    required String title,
    required String body,
    required String type,
    Map<String, dynamic>? data,
  }) async {
    final notification = NotificationItem(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      title: title,
      body: body,
      type: type,
      createdAt: DateTime.now(),
      data: data,
    );
    _notifications.insert(0, notification);
    await _saveNotifications();
  }

  Future<void> clearAll() async {
    _notifications.clear();
    await _saveNotifications();
  }

  Future<void> _zonedScheduleWithFallback(
    int id,
    String title,
    String body,
    tz.TZDateTime when,
    NotificationDetails details,
  ) async {
    try {
      await _localNotifications.zonedSchedule(
        id,
        title,
        body,
        when,
        details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
      );
    } catch (_) {
      try {
        await _localNotifications.zonedSchedule(
          id,
          title,
          body,
          when,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      } catch (_) {}
    }
  }

  Future<void> scheduleTaskNotification(
    String taskId,
    String taskTitle,
    DateTime dueTime, {
    bool record = true,
  }) async {
    if (dueTime.isBefore(DateTime.now())) return;

    final notificationId = taskId.hashCode.abs() % 2147483647;

    await _zonedScheduleWithFallback(
      notificationId,
      'Task Due Now',
      taskTitle,
      tz.TZDateTime.from(dueTime, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          'task_reminders',
          'Task Reminders',
          channelDescription: 'Notifications for task due times',
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_nudgr_notification',
          enableVibration: true,
          enableLights: true,
          styleInformation: BigTextStyleInformation(''),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );

    if (!record) return;
    await addNotification(
      title: 'Task Due Now',
      body: taskTitle,
      type: 'task_due',
      data: {'taskId': taskId, 'dueTime': dueTime.toIso8601String()},
    );
  }

  Future<void> cancelTaskNotification(String taskId) async {
    try {
      final notificationId = taskId.hashCode.abs() % 2147483647;
      await _localNotifications.cancel(notificationId);
    } catch (_) {}
  }

  Future<void> cancelTaskReminder(String taskId) async {
    await _localNotifications.cancel((taskId.hashCode.abs() % 2147483647) + 1);
  }

  Future<void> scheduleTaskReminder(
    String taskId,
    String taskTitle,
    DateTime reminderTime, {
    bool record = true,
  }) async {
    if (reminderTime.isBefore(DateTime.now())) return;

    final notificationId = (taskId.hashCode.abs() % 2147483647) + 1;

    await _zonedScheduleWithFallback(
      notificationId,
      'Task Reminder',
      taskTitle,
      tz.TZDateTime.from(reminderTime, tz.local),
      NotificationDetails(
        android: AndroidNotificationDetails(
          'task_reminders',
          'Task Reminders',
          channelDescription: 'Notifications for task due times',
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_nudgr_notification',
          enableVibration: true,
          enableLights: true,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      ),
    );

    if (!record) return;
    await addNotification(
      title: 'Task Reminder',
      body: taskTitle,
      type: 'task_reminder',
      data: {'taskId': taskId, 'reminderTime': reminderTime.toIso8601String()},
    );
  }

  static Future<void> requestPermissionOnce(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('notification_prompt_shown') ?? false) return;

    bool alreadyGranted = false;
    try {
      final status = await Permission.notification.status;
      alreadyGranted = status.isGranted || status.isProvisional;
    } catch (_) {
      return;
    }

    if (alreadyGranted) {
      await prefs.setBool('notification_prompt_shown', true);
      return;
    }

    if (!context.mounted) return;

    final enable = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Theme.of(dialogContext)
            .bottomSheetTheme
            .backgroundColor,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: ColorConstants.primary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.notifications_active_rounded,
                color: ColorConstants.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              'Stay on Track',
              style: AppTextStyles.googleSans(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        content: Text(
          'Get a reminder five minutes before timed tasks and alerts for step goals.',
          style: AppTextStyles.googleSans(
            fontSize: 14,
            color: Theme.of(dialogContext).textTheme.bodySmall?.color,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(
              'Later',
              style: AppTextStyles.googleSans(
                color: Theme.of(dialogContext).textTheme.bodySmall?.color,
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: ColorConstants.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: Text(
              'Enable',
              style: AppTextStyles.googleSans(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (enable == true) {
      try {
        await Permission.notification.request();
        if (defaultTargetPlatform == TargetPlatform.android) {
          await refreshUpcoming();
        }
      } catch (_) {}
    }

    await prefs.setBool('notification_prompt_shown', true);
  }
}
