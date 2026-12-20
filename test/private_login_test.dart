import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const saved = <String, dynamic>{
    'id': 'owner',
    'email': 'test@example.com',
    'username': 'A.lex',
    'isGoogleAccount': false,
  };
  test('existing password profiles use only exact local aliases', () {
    expect(AuthService.savedLogin(' A.LEX ', [saved]), (
      uid: 'owner',
      email: 'test@example.com',
    ));
    for (final key in [
      'a.l ex',
      'a.lex!',
      'a.lex@example.com',
      '',
      'unknown',
    ]) {
      expect(AuthService.savedLogin(key, [saved]), isNull);
    }
  });
  test(
    'a missing, ambiguous or Google profile requires the normal provider',
    () {
      for (final accounts in <List<Map<String, dynamic>>>[
        [],
        [
          saved,
          {...saved, 'id': 'second'},
        ],
        [
          {...saved, 'isGoogleAccount': true},
        ],
        [
          {...saved, 'id': null},
        ],
        [
          {...saved, 'email': null},
        ],
      ]) {
        expect(AuthService.savedLogin('a.lex', accounts), isNull);
      }
    },
  );
  test(
    'a fresh device gives email guidance without starting a network lookup',
    () async {
      SharedPreferences.setMockInitialValues({
        'auth_version': '2.0',
        'registered_users': jsonEncode([saved]),
        'session_ended': true,
        'food_diary': 'local',
      });
      final auth = AuthService.getInstance();
      await auth.initialize(firebaseUid: null);
      await expectLater(
        auth.login(email: 'unknown', password: 'not-used'),
        throwsA(predicate((e) => e.toString().contains('account email'))),
      );
      expect(auth.currentUser, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('registered_users'), jsonEncode([saved]));
      expect(prefs.getString('food_diary'), 'local');
    },
  );
}
