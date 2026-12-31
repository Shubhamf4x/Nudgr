import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class PrivatePreferences extends SharedPreferencesStorePlatform {
  PrivatePreferences(this.store);

  final SharedPreferencesStorePlatform store;
  static const channel = MethodChannel('com.nudgr.nudgr/records');
  static const prefix = 'nudgr.enc.1:';
  Future<void> _tail = Future.value();

  static void install() {
    final current = SharedPreferencesStorePlatform.instance;
    if (Platform.isAndroid && current is! PrivatePreferences) {
      SharedPreferencesStorePlatform.instance = PrivatePreferences(current);
    }
  }

  static bool _private(String key) {
    if (!key.startsWith('flutter.')) return false;
    final name = key.substring(8);
    return const {
          'current_user',
          'registered_users',
          'tasks',
          'notes',
          'categories',
          'food_diary',
          'nutrition_targets',
          'focus_sessions',
          'focus_timer',
          'step_history',
          'profile_photo_v1',
          'profile_image_path',
          'sync_queue',
          'notifications',
          'conversations',
          'unassigned_queue_backup',
          'unassigned_local_backup',
        }.contains(name) ||
        name.startsWith('sync_queue:') ||
        name.startsWith('local_backup:') ||
        name.startsWith('messages_') ||
        name.startsWith('nudgr_chat_');
  }

  Future<T> _serialized<T>(Future<T> Function() run) {
    final next = _tail.then((_) => run());
    _tail = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<Map<String, String>> _transform(
    String method,
    Map<String, String> rows,
  ) async {
    if (rows.isEmpty) return {};
    final result = await channel.invokeMapMethod<String, String>(method, rows);
    if (result == null || !rows.keys.every(result.containsKey)) {
      throw StateError('Incomplete private storage operation');
    }
    return result;
  }

  @override
  Future<Map<String, Object>> getAll() => _serialized(() async {
    final rows = Map<String, Object>.of(await store.getAll());
    final legacy = <String, String>{};
    final sealed = <String, String>{};
    for (final entry in rows.entries) {
      final value = entry.value;
      if (value is String && _private(entry.key)) {
        (value.startsWith(prefix) ? sealed : legacy)[entry.key] = value;
      }
    }
    rows.addAll(await _transform('open', sealed));
    if (legacy.isNotEmpty) {
      final encrypted = await _transform('seal', legacy);
      final verified = await _transform('open', encrypted);
      for (final entry in legacy.entries) {
        final value = encrypted[entry.key]!;
        if (!value.startsWith(prefix) ||
            verified[entry.key] != entry.value ||
            !await store.setValue('String', entry.key, value)) {
          throw StateError('Could not migrate private records');
        }
      }
    }
    return rows;
  });

  @override
  Future<bool> setValue(String type, String key, Object value) =>
      _serialized(() async {
        if (value is String && _private(key)) {
          final encoded = await _transform('seal', {key: value});
          if (!encoded[key]!.startsWith(prefix)) {
            throw StateError('Invalid private record');
          }
          return store.setValue(type, key, encoded[key]!);
        }
        return store.setValue(type, key, value);
      });

  @override
  Future<bool> remove(String key) => _serialized(() => store.remove(key));
  @override
  Future<bool> clear() => _serialized(store.clear);
}
