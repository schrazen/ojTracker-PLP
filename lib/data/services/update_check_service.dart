import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// User-friendly error thrown when checking or parsing an app update fails.
class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Parsed metadata for the latest published GitHub Release.
class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.releaseName,
    required this.releaseNotes,
    required this.htmlUrl,
    this.apkDownloadUrl,
    this.apkSizeBytes,
    this.publishedAt,
  });

  final String tagName;
  final String version;
  final String releaseName;
  final String releaseNotes;
  final String htmlUrl;
  final String? apkDownloadUrl;
  final int? apkSizeBytes;
  final DateTime? publishedAt;
}

/// Comparison result between the installed version and the latest GitHub release.
class AppUpdateCheckResult {
  const AppUpdateCheckResult({
    required this.currentVersion,
    required this.latest,
    required this.hasUpdate,
  });

  final String currentVersion;
  final AppReleaseInfo latest;
  final bool hasUpdate;
}

/// Checks `schrazen/ojTracker-PLP` GitHub Releases on demand using `dart:io`
/// [HttpClient] and opens release/APK links natively on Android.
class UpdateCheckService {
  const UpdateCheckService();

  static const String repoOwner = 'schrazen';
  static const String repoName = 'ojTracker-PLP';
  static const String latestReleaseApiUrl =
      'https://api.github.com/repos/$repoOwner/$repoName/releases/latest';
  static const String fallbackAppVersion = '1.3.0';

  static const MethodChannel _platformChannel =
      MethodChannel('com.personal.ojt.ojt_tracker/platform');

  /// Strips leading `v`/`V`, `+build`, and `-prerelease` metadata.
  static String normalizeVersion(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) {
      s = s.substring(1);
    }
    final plusIdx = s.indexOf('+');
    if (plusIdx != -1) {
      s = s.substring(0, plusIdx);
    }
    final dashIdx = s.indexOf('-');
    if (dashIdx != -1) {
      s = s.substring(0, dashIdx);
    }
    return s.trim();
  }

  /// Compares two semantic version strings (`-1`, `0`, or `1`).
  static int compareVersions(String a, String b) {
    final partsA = _parseVersionParts(a);
    final partsB = _parseVersionParts(b);
    final len = partsA.length > partsB.length ? partsA.length : partsB.length;
    for (int i = 0; i < len; i++) {
      final va = i < partsA.length ? partsA[i] : 0;
      final vb = i < partsB.length ? partsB[i] : 0;
      if (va < vb) return -1;
      if (va > vb) return 1;
    }
    return 0;
  }

  static List<int> _parseVersionParts(String raw) {
    final norm = normalizeVersion(raw);
    if (norm.isEmpty) return const <int>[0, 0, 0];
    return norm
        .split('.')
        .map((seg) => int.tryParse(seg.trim()) ?? 0)
        .toList(growable: false);
  }

  /// Parses GitHub `/releases/latest` JSON payload into [AppReleaseInfo].
  static AppReleaseInfo parseGithubReleaseJson(String rawBody) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } catch (_) {
      throw const UpdateCheckException('Invalid response from GitHub Releases.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const UpdateCheckException('Unexpected release payload format.');
    }

    final rawTag = (decoded['tag_name'] as String?)?.trim() ?? '';
    final rawHtmlUrl = (decoded['html_url'] as String?)?.trim() ?? '';
    if (rawTag.isEmpty || rawHtmlUrl.isEmpty) {
      throw const UpdateCheckException(
        'Latest GitHub release is missing version metadata.',
      );
    }

    final rawName = (decoded['name'] as String?)?.trim() ?? '';
    final releaseName = rawName.isNotEmpty ? rawName : rawTag;
    final releaseNotes = (decoded['body'] as String?)?.trim() ?? '';
    final rawPublished = (decoded['published_at'] as String?)?.trim();
    final publishedAt =
        rawPublished != null && rawPublished.isNotEmpty
            ? DateTime.tryParse(rawPublished)
            : null;

    String? apkUrl;
    int? apkSize;
    final rawAssets = decoded['assets'];
    if (rawAssets is List) {
      for (final asset in rawAssets) {
        if (asset is! Map<String, dynamic>) continue;
        final name = (asset['name'] as String?)?.trim().toLowerCase() ?? '';
        final downloadUrl =
            (asset['browser_download_url'] as String?)?.trim() ?? '';
        if (name.endsWith('.apk') && downloadUrl.isNotEmpty) {
          apkUrl = downloadUrl;
          apkSize = (asset['size'] as num?)?.toInt();
          break;
        }
      }
    }

    return AppReleaseInfo(
      tagName: rawTag,
      version: normalizeVersion(rawTag),
      releaseName: releaseName,
      releaseNotes: releaseNotes,
      htmlUrl: rawHtmlUrl,
      apkDownloadUrl: apkUrl,
      apkSizeBytes: apkSize,
      publishedAt: publishedAt,
    );
  }

  /// Formats a file byte size for display (e.g. `25.7 MB`).
  static String formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024.0;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    final mb = kb / 1024.0;
    return '${mb.toStringAsFixed(1)} MB';
  }

  /// Reads the running APK's `versionName` via Android `PackageManager`.
  Future<String> getCurrentVersion() async {
    try {
      final raw =
          await _platformChannel.invokeMethod<String>('getAppVersion');
      final trimmed = raw?.trim() ?? '';
      return trimmed.isNotEmpty
          ? normalizeVersion(trimmed)
          : fallbackAppVersion;
    } on MissingPluginException {
      return fallbackAppVersion;
    } on PlatformException {
      return fallbackAppVersion;
    }
  }

  /// Queries GitHub Releases for the latest release of `schrazen/ojTracker-PLP`.
  Future<AppUpdateCheckResult> checkForUpdates({
    String? currentVersionOverride,
  }) async {
    final currentVersion = normalizeVersion(
      currentVersionOverride ?? await getCurrentVersion(),
    );

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);

    try {
      final request = await client
          .getUrl(Uri.parse(latestReleaseApiUrl))
          .timeout(const Duration(seconds: 12));
      request.headers.set('Accept', 'application/vnd.github+json');
      request.headers.set('User-Agent', 'ojTracker-Android/$currentVersion');

      final response = await request.close().timeout(const Duration(seconds: 12));
      final body = await utf8.decodeStream(response).timeout(
            const Duration(seconds: 12),
          );

      if (response.statusCode == 404) {
        throw const UpdateCheckException(
          'No published releases found on GitHub yet.',
        );
      }
      if (response.statusCode == 403) {
        throw const UpdateCheckException(
          'GitHub API rate limit reached. Try again later.',
        );
      }
      if (response.statusCode != 200) {
        throw UpdateCheckException(
          'Update check failed (HTTP ${response.statusCode}).',
        );
      }

      final latest = parseGithubReleaseJson(body);
      final hasUpdate = compareVersions(latest.version, currentVersion) > 0;
      return AppUpdateCheckResult(
        currentVersion: currentVersion,
        latest: latest,
        hasUpdate: hasUpdate,
      );
    } on UpdateCheckException {
      rethrow;
    } on SocketException {
      throw const UpdateCheckException(
        'No internet connection. Connect to check for updates.',
      );
    } on TimeoutException {
      throw const UpdateCheckException(
        'No internet connection. Connect to check for updates.',
      );
    } on HttpException catch (e) {
      throw UpdateCheckException('Unable to reach GitHub: ${e.message}');
    } finally {
      client.close(force: true);
    }
  }

  /// Opens [url] in the system browser or package downloader.
  Future<void> openExternalUrl(String url) async {
    await _platformChannel.invokeMethod<bool>(
      'openExternalUrl',
      <String, Object>{'url': url},
    );
  }
}
