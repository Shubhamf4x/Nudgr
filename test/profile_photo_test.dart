import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudgr/core/services/database_service.dart';
import 'package:nudgr/core/services/profile_photo.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('photo edits and removals stay with the owner across offline account switches', () async {
    SharedPreferences.setMockInitialValues({});
    final db = DatabaseService.getInstance();
    await db.initialize();
    await db.activateOwner('first', null);
    await ProfilePhoto.edit(Uint8List.fromList([1, 2, 3]));
    final pending = ProfilePhoto.record!;
    expect(pending['pending'], true);
    await db.activateOwner('second', 'first');
    expect(ProfilePhoto.record, isNull);
    await db.activateOwner('first', 'second');
    expect(ProfilePhoto.record, pending);
    await ProfilePhoto.write({...pending, 'pending': false});
    await ProfilePhoto.edit(null);
    expect(ProfilePhoto.record!['pending'], true);
    expect(ProfilePhoto.image, isNull);
    await db.eraseOwner('first');
    expect(ProfilePhoto.record, isNull);
  });
}
