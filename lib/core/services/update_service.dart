import 'package:pub_semver/pub_semver.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:package_info_plus/package_info_plus.dart';

import '../constants/app_constants.dart';

class UpdateService {
  static const String _apiBase = 'https://api.github.com/repos';

  UpdateService._();

  static Future<UpdateCheckResult> checkForUpdate() async {
    final repo = AppConstants.githubRepo;
    final PackageInfo packageInfo;
    try {
      packageInfo = await PackageInfo.fromPlatform();
    } catch (_) {
      return const UpdateCheckError('Could not read the current app version.');
    }

    final uri = Uri.parse('$_apiBase/$repo/releases/latest');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      return await _fetch(
        client,
        uri,
        packageInfo,
        repo,
      ).timeout(const Duration(seconds: 20));
    } on TimeoutException {
      return const UpdateCheckError('Update check timed out. Try again.');
    } on SocketException {
      return const UpdateCheckError(
        'Could not connect to GitHub. Check your connection and try again.',
      );
    } catch (_) {
      return const UpdateCheckError('Could not read the release information.');
    } finally {
      client.close(force: true);
    }
  }

  static Future<UpdateCheckResult> _fetch(
    HttpClient client,
    Uri uri,
    PackageInfo installed,
    String repo,
  ) async {
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.acceptHeader,
      'application/vnd.github+json',
    );
    request.headers.set(HttpHeaders.userAgentHeader, 'Nudgr-App');
    final response = await request.close();
    if (response.statusCode == 404) {
      return const UpdateCheckError('No public release is available.');
    }
    if (response.statusCode == 429 ||
        (response.statusCode == 403 &&
            response.headers.value('x-ratelimit-remaining') == '0')) {
      return const UpdateCheckError(
        'GitHub’s update limit was reached. Try again later.',
      );
    }
    if (response.statusCode != 200) {
      return UpdateCheckError(
        'GitHub could not complete the check (${response.statusCode}).',
      );
    }
    const limit = 512 * 1024;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > limit) {
        return const UpdateCheckError('Release information is too large.');
      }
      bytes.add(chunk);
    }
    final body = utf8.decode(bytes.takeBytes());
    return evaluateRelease(
      jsonDecode(body) as Map<String, dynamic>,
      installed.version,
      installed.buildNumber,
      repo,
    );
  }

  static UpdateCheckResult evaluateRelease(
    Map<String, dynamic> release,
    String localVersion,
    String localBuild,
    String repo,
  ) {
    final tag = release['tag_name'];
    if (tag is! String) {
      return const UpdateCheckError('The release has no version tag.');
    }
    final remote = tag.trim().replaceFirst(RegExp('^[vV]'), '');
    try {
      Version.parse(remote);
      final comparison = Version.parse(_normalizeVersion(remote))
          .compareTo(Version.parse(_normalizeVersion(localVersion)));
      final build = remote.contains('+')
          ? int.tryParse(remote.split('+').last)
          : null;
      if (comparison < 0 ||
          (comparison == 0 &&
              (build == null || build <= (int.tryParse(localBuild) ?? 0)))) {
        return UpdateUpToDate(currentVersion: localVersion);
      }
    } on FormatException {
      return const UpdateCheckError(
        'The release version could not be compared.',
      );
    }

    String? universal;
    final generic = <String>[];
    for (final item in (release['assets'] as List? ?? const [])) {
      if (item is! Map) continue;
      final name = item['name'];
      final url = Uri.tryParse('${item['browser_download_url']}');
      if (name is! String ||
          !name.toLowerCase().endsWith('.apk') ||
          url == null ||
          name.contains('/') ||
          name.contains('\\') ||
          url !=
              Uri.https('github.com', '/$repo/releases/download/$tag/$name')) {
        continue;
      }
      if (name.toLowerCase().contains('universal')) {
        universal = url.toString();
      } else if (!RegExp(
        r'arm|x86|mips|aarch',
        caseSensitive: false,
      ).hasMatch(name)) {
        generic.add(url.toString());
      }
    }
    final apk = universal ?? (generic.length == 1 ? generic.single : null);
    return UpdateAvailable(
      currentVersion: localVersion,
      latestVersion: remote,
      releaseNotes: release['body'] as String? ?? '',
      isApk: apk != null,
      downloadUrl:
          apk ??
          'https://github.com/$repo/releases/tag/${Uri.encodeComponent(tag)}',
    );
  }

  static String _normalizeVersion(String tag) {
    var v = tag.trim();
    if (v.startsWith('v') || v.startsWith('V')) v = v.substring(1);
    final plus = v.indexOf('+');
    if (plus >= 0) v = v.substring(0, plus);

    return v;
  }
}

sealed class UpdateCheckResult {
  const UpdateCheckResult();
}

class UpdateAvailable extends UpdateCheckResult {
  final String currentVersion;
  final String latestVersion;
  final String releaseNotes;
  final String downloadUrl;
  final bool isApk;

  const UpdateAvailable({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseNotes,
    required this.downloadUrl,
    required this.isApk,
  });
}

class UpdateUpToDate extends UpdateCheckResult {
  final String currentVersion;

  const UpdateUpToDate({required this.currentVersion});
}

class UpdateCheckError extends UpdateCheckResult {
  final String message;

  const UpdateCheckError(this.message);
}
