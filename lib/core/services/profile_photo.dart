import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'database_service.dart';

class ProfilePhoto {
  static const key = 'profile_photo_v1';
  static const maxBytes = 480 * 1024;
  static final _db = DatabaseService.getInstance();
  static Map<String, dynamic>? get record {
    final raw = _db.prefs.getString(key);
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  static ImageProvider? get image {
    final saved = record;
    if (saved != null) {
      final data = saved['jpeg'] as String?;
      return data == null ? null : MemoryImage(base64Decode(data));
    }
    final path = _db.prefs.getString('profile_image_path');
    return path != null && File(path).existsSync()
        ? FileImage(File(path))
        : null;
  }

  static Future<void> edit(Uint8List? bytes) async {
    if (bytes != null && (bytes.isEmpty || bytes.length > maxBytes)) {
      throw const FormatException('Invalid profile photo size');
    }
    await write({
      'jpeg': bytes == null ? null : base64Encode(bytes),
      'revision': DateTime.now().toUtc().toIso8601String(),
      'pending': true,
    });
  }

  static Future<void> write(Map<String, dynamic> value) async {
    if (!await _db.prefs.setString(key, jsonEncode(value))) {
      throw StateError('Could not save profile photo');
    }
    notifier.value++;
  }

  static final notifier = ValueNotifier<int>(0);
}
