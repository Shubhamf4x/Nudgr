import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'database_service.dart';

class ProfilePhoto {
  static const key = 'profile_photo_v1';
  static const maxBytes = 480 * 1024;
  static final _db = DatabaseService.getInstance();
  static Map<String, dynamic>? get record {
    final raw = _db.prefs.getString(key);
    if (raw == null) return null;
    try {
      final value = jsonDecode(raw);
      return value is Map<String, dynamic> ? value : null;
    } on FormatException {
      return null;
    }
  }

  static ImageProvider? get image {
    final saved = record;
    if (saved != null) {
      final data = saved['jpeg'];
      if (data is! String || data.length > maxEncoded) return null;
      try {
        return MemoryImage(base64Decode(data));
      } on FormatException {
        return null;
      }
    }
    final path = _db.prefs.getString('profile_image_path');
    return path != null && File(path).existsSync()
        ? FileImage(File(path))
        : null;
  }

  static const maxEncoded = maxBytes * 4 ~/ 3;

  static bool isJpeg(Uint8List bytes) =>
      bytes.length >= 5 &&
      bytes.length <= maxBytes &&
      bytes[0] == 255 &&
      bytes[1] == 216 &&
      bytes[2] == 255 &&
      bytes[bytes.length - 2] == 255 &&
      bytes.last == 217;

  static Map<String, dynamic>? cloudRecord(Object? value) {
    if (value is! Map || !value.containsKey('jpeg')) return null;
    final revision = value['revision'];
    if (revision is! String ||
        revision.length > 40 ||
        DateTime.tryParse(revision) == null) {
      return null;
    }
    final jpeg = value['jpeg'];
    if (jpeg != null) {
      if (jpeg is! String || jpeg.length > maxEncoded) return null;
      try {
        if (!isJpeg(base64Decode(jpeg))) return null;
      } on FormatException {
        return null;
      }
    }
    return {'revision': revision, 'jpeg': jpeg};
  }

  static Future<void> edit(Uint8List? bytes) async {
    final owner = _db.getDataOwnerUid();
    if (bytes != null) {
      if (!isJpeg(bytes)) throw const FormatException('Invalid JPEG');
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          if (descriptor.width > 1024 || descriptor.height > 1024) {
            throw const FormatException('Photo too large');
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
      if (owner != _db.getDataOwnerUid()) return;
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
