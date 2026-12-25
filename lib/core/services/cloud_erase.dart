import 'package:cloud_firestore/cloud_firestore.dart';

const cloudCollections = [
  'tasks',
  'notes',
  'categories',
  'focus_sessions',
  'steps',
  'food_entries',
  'nutrition',
  'tombstones',
];

Future<void> eraseCloudAccount(
  FirebaseFirestore db,
  String uid, {
  String? username,
}) async {
  const limit = Duration(seconds: 20);
  const server = GetOptions(source: Source.server);
  final user = db.collection('users').doc(uid);
  final profile = await user.get(server).timeout(limit);

  for (final name in cloudCollections) {
    final docs = (await user.collection(name).get(server).timeout(limit)).docs;
    for (var i = 0; i < docs.length; i += 400) {
      final batch = db.batch();
      for (final doc in docs.skip(i).take(400)) {
        batch.delete(doc.reference);
      }
      await batch.commit().timeout(limit);
    }
  }

  final names = {username, profile.data()?['username'] as String?};
  for (final name in names) {
    if (name == null || !RegExp(r'^[a-zA-Z0-9._-]{1,64}$').hasMatch(name)) {
      continue;
    }
    final claim = db.collection('usernames').doc(name);
    try {
      final saved = await claim.get(server).timeout(limit);
      if (saved.data()?['uid'] == uid) {
        await claim.delete().timeout(limit);
      }
    } on FirebaseException catch (e) {
      if (e.code != 'permission-denied') rethrow;
    }
  }

  final last = db.batch()
    ..delete(user.collection('playTrial').doc('access'))
    ..delete(user.collection('playTrial').doc('confirmed'))
    ..delete(user);
  await last.commit().timeout(limit);
}
