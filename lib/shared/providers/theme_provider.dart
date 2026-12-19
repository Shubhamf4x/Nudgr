import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_theme.dart';

enum AppThemeType {
  light('Light'),
  dark('Dark'),
  blue('Blue'),
  purple('Purple'),
  glass('Glass');

  final String label;
  const AppThemeType(this.label);

  ThemeData get theme => switch (this) {
    light => AppTheme.lightTheme,
    dark => AppTheme.darkTheme,
    blue => AppTheme.blueTheme,
    purple => AppTheme.purpleTheme,
    glass => AppTheme.glassTheme,
  };

  static AppThemeType fromPreference(Object? value) =>
      values.firstWhere((type) => type.name == value, orElse: () => light);
}

class ThemeProvider extends ChangeNotifier {
  static SharedPreferencesWithCache? _deviceStore;
  final SharedPreferences _prefs;
  final String? _userId;
  AppThemeType _themeType;

  ThemeProvider(this._prefs, this._userId)
    : _themeType = AppThemeType.fromPreference(
        _userId == null
            ? null
            : _deviceStore == null
            ? _prefs.get('appearance:$_userId')
            : _deviceStore!.get('appearance:$_userId'),
      );

  static Future<void> initialize(SharedPreferences prefs, String? owner) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      await migrate(prefs, owner);
      return;
    }
    final store = await SharedPreferencesWithCache.create(
      sharedPreferencesOptions: const SharedPreferencesAsyncAndroidOptions(
        backend: SharedPreferencesAndroidBackendLibrary.SharedPreferences,
        originalSharedPreferencesOptions: AndroidSharedPreferencesStoreOptions(
          fileName: 'nudgr_appearance',
        ),
      ),
      cacheOptions: const SharedPreferencesWithCacheOptions(),
    );
    _deviceStore = store;
    await migrate(prefs, owner);
    final keys = prefs
        .getKeys()
        .where((k) => k.startsWith('appearance:'))
        .toList();
    if (keys.isEmpty) return;
    final info = await PackageInfo.fromPlatform();
    final upgrade =
        info.installTime != null &&
        info.updateTime != null &&
        info.updateTime!.isAfter(info.installTime!);
    for (final key in keys) {
      if (upgrade && !store.containsKey(key)) {
        await store.setString(
          key,
          AppThemeType.fromPreference(prefs.get(key)).name,
        );
      }
      await prefs.remove(key);
    }
  }

  static Future<void> forget(String uid) async {
    await _deviceStore?.remove('appearance:$uid');
  }

  static Future<void> migrate(
    SharedPreferences prefs,
    String? previousOwner,
  ) async {
    final saved = prefs.get('appearance');
    final legacy = prefs.get('app_theme');
    if (saved == null && legacy == null) return;
    if (previousOwner != null &&
        !prefs.containsKey('appearance:$previousOwner')) {
      final dark =
          saved == 'dark' ||
          (saved == null && legacy is int && legacy >= 1 && legacy <= 6);
      await prefs.setString(
        'appearance:$previousOwner',
        dark ? 'dark' : 'light',
      );
    }
    await prefs.remove('appearance');
    await prefs.remove('app_theme');
  }

  AppThemeType get themeType => _themeType;
  ThemeData get theme => _themeType.theme;
  Brightness get brightness => theme.brightness;
  Future<void> setTheme(AppThemeType type) async {
    if (_userId == null || type == _themeType) return;
    _themeType = type;
    notifyListeners();
    if (_deviceStore != null) {
      await _deviceStore!.setString('appearance:$_userId', type.name);
    } else {
      await _prefs.setString('appearance:$_userId', type.name);
    }
  }
}
