import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/update_service.dart';
import 'package:nudgr/shared/providers/theme_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const repo = 'Shubhamf4x/Nudgr';
  UpdateCheckResult release(String tag, List<String> names) =>
      UpdateService.evaluateRelease(
        {
          'tag_name': tag,
          'assets': [
            for (final name in names)
              {
                'name': name,
                'browser_download_url':
                    'https://github.com/$repo/releases/download/$tag/$name',
              },
          ],
        },
        '1.0.0',
        '1',
        repo,
      );

  test('update downloads must match the advertised release and file', () {
    final result = UpdateService.evaluateRelease(
      {
        'tag_name': 'v2.0.0',
        'assets': [
          {
            'name': 'universal.apk',
            'browser_download_url':
                'https://github.com/$repo/releases/download/v1.0.0/universal.apk',
          },
        ],
      },
      '1.0.0',
      '1',
      repo,
    ) as UpdateAvailable;
    expect(result.isApk, isFalse);
    expect(result.downloadUrl, endsWith('/tag/v2.0.0'));
  });

  test(
    'updates compare release and build numbers and select compatible downloads',
    () {
      expect(release('v1.0.0', []), isA<UpdateUpToDate>());
      expect(release('v1.0.0+1', []), isA<UpdateUpToDate>());
      expect(release('v0.9.0+7', []), isA<UpdateUpToDate>());
      expect(release('latest', []), isA<UpdateCheckError>());
      final update = release('v1.0.0+2', [
        'arm64.apk',
        'universal.apk',
      ]) as UpdateAvailable;
      expect(update.downloadUrl, endsWith('/universal.apk'));
      expect(update.isApk, true);
      final split =
          release('v1.1.0', ['arm64.apk', 'x86.apk']) as UpdateAvailable;
      expect(split.isApk, false);
      expect(split.downloadUrl, 'https://github.com/$repo/releases/tag/v1.1.0');
    },
  );

  test('upgrade preserves local Dark while restoring an old backup defaults to Light', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final upgrade in [true, false]) {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      SharedPreferences.setMockInitialValues({'appearance:user': 'dark'});
      final prefs = await SharedPreferences.getInstance();
      PackageInfo.setMockInitialValues(
        appName: 'Nudgr',
        packageName: 'nudgr',
        version: '1.0.0',
        buildNumber: '1',
        buildSignature: '',
        installTime: DateTime(2026),
        updateTime: DateTime(2026, 1, upgrade ? 2 : 1),
      );
      await ThemeProvider.initialize(prefs, 'user');
      expect(
        ThemeProvider(prefs, 'user').themeType,
        upgrade ? AppThemeType.dark : AppThemeType.light,
      );
      await ThemeProvider(prefs, 'user').setTheme(AppThemeType.dark);
      await ThemeProvider.initialize(prefs, 'user');
      expect(ThemeProvider(prefs, 'user').themeType, AppThemeType.dark);
      expect(prefs.getKeys().where((k) => k.startsWith('appearance')), isEmpty);
      await ThemeProvider.forget('user');
      expect(ThemeProvider(prefs, 'user').themeType, AppThemeType.light);
    }
  });
}
