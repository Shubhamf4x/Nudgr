import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/private_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const prefix = PrivatePreferences.prefix;
  const notes = 'flutter.notes';
  const saved = '[{"title":"☕"}]';
  late InMemorySharedPreferencesStore disk;
  late PrivatePreferences store;
  setUp(() {
    disk = InMemorySharedPreferencesStore.withData({
      notes: saved,
      'flutter.step_fg_steps': 52,
      'flutter.local_backup:a': '{}',
      'flutter.sync_queue:a': '[]',
    });
    store = PrivatePreferences(disk);
    messenger.setMockMethodCallHandler(PrivatePreferences.channel, (
      call,
    ) async {
      final rows = Map<String, String>.from(call.arguments);
      return rows.map(
        (key, value) => MapEntry(
          key,
          call.method == 'seal'
              ? '$prefix$value'
              : value.substring(prefix.length),
        ),
      );
    });
  });
  tearDown(
    () => messenger.setMockMethodCallHandler(PrivatePreferences.channel, null),
  );
  test(
    'migration preserves records, counters, pending sync and another account',
    () async {
      final before = Map.of(await disk.getAll());
      expect(await store.getAll(), before);
      final after = await disk.getAll();
      for (final key in [
        notes,
        'flutter.local_backup:a',
        'flutter.sync_queue:a',
      ]) {
        expect(after[key], startsWith(prefix));
      }
      expect(await PrivatePreferences(disk).getAll(), before);
      expect(await disk.getAll(), after);
    },
  );
  test('a failed verification cannot replace original records', () async {
    messenger.setMockMethodCallHandler(
      PrivatePreferences.channel,
      (call) async => {},
    );
    await expectLater(store.getAll(), throwsStateError);
    expect((await disk.getAll())[notes], saved);
  });
  test('sign out removes an in-flight profile write in order', () async {
    await Future.wait([
      store.setValue('String', 'flutter.current_user', '{}'),
      store.remove('flutter.current_user'),
    ]);
    expect((await disk.getAll()).containsKey('flutter.current_user'), false);
  });
}
