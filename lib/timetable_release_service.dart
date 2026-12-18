import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'app_meta.dart';

class TimetableReleaseException implements Exception {
  final String message;
  const TimetableReleaseException(this.message);

  @override
  String toString() => message;
}

class TimetableManifest {
  final String revision;
  final DateTime publishedAt;
  final Uri file;
  final String sha256;
  final String notes;

  const TimetableManifest({
    required this.revision,
    required this.publishedAt,
    required this.file,
    required this.sha256,
    this.notes = '',
  });
}

class TimetableFetchResult {
  final TimetableManifest manifest;
  final String? json;

  const TimetableFetchResult(this.manifest, this.json);

  bool get hasData => json != null;
}

/// Fetches a versioned timetable release from a static HTTPS directory.
///
/// The manifest is the only mutable file: release files are immutable and
/// addressed by revision. Data is verified before the caller is allowed to
/// replace the last known-good timetable.
class TimetableReleaseService {
  static const _timeout = Duration(seconds: 20);
  static const _maxManifestBytes = 256 * 1024;
  static const _maxReleaseBytes = 5 * 1024 * 1024;
  static String get _userAgent => 'course-table/${AppMeta.version}';

  static Future<TimetableFetchResult> fetch(
    Uri manifestUri, {
    String? knownRevision,
    bool hasCache = false,
  }) async {
    final scheme = manifestUri.scheme.toLowerCase();
    if ((scheme != 'https' && scheme != 'http') || manifestUri.host.isEmpty) {
      throw const TimetableReleaseException('课表更新地址必须是完整的 http(s) 地址');
    }
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..userAgent = _userAgent;
    try {
      final manifestBytes = await _getBytes(
        client,
        manifestUri,
        _maxManifestBytes,
      );
      final manifest = _parseManifest(utf8.decode(manifestBytes), manifestUri);
      if (hasCache && knownRevision == manifest.revision) {
        return TimetableFetchResult(manifest, null);
      }
      final releaseBytes = await _getBytes(
        client,
        manifest.file,
        _maxReleaseBytes,
      );
      final actual = sha256.convert(releaseBytes).toString();
      if (actual.toLowerCase() != manifest.sha256.toLowerCase()) {
        throw const TimetableReleaseException('课表文件校验失败，已保留当前课表');
      }
      return TimetableFetchResult(manifest, utf8.decode(releaseBytes));
    } on TimetableReleaseException {
      rethrow;
    } on TimeoutException {
      throw const TimetableReleaseException('连接课表更新地址超时，已保留当前课表');
    } on SocketException {
      throw const TimetableReleaseException('无法连接课表更新地址，已保留当前课表');
    } on FormatException {
      throw const TimetableReleaseException('课表更新地址返回的数据格式不正确');
    } finally {
      client.close(force: true);
    }
  }

  static TimetableManifest _parseManifest(String text, Uri manifestUri) {
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const TimetableReleaseException('manifest.json 格式不正确');
    }
    final map = decoded.cast<String, dynamic>();
    final schema = int.tryParse(map['schemaVersion']?.toString().trim() ?? '');
    if (schema != 1) {
      throw const TimetableReleaseException('不支持的课表版本格式');
    }
    final revision = map['revision']?.toString().trim() ?? '';
    if (revision.isEmpty || revision.length > 128 || revision.contains('\n')) {
      throw const TimetableReleaseException('manifest.json 缺少有效版本号');
    }
    final publishedAt = DateTime.tryParse(map['publishedAt']?.toString() ?? '');
    if (publishedAt == null) {
      throw const TimetableReleaseException('manifest.json 缺少有效发布时间');
    }
    final fileText = map['file']?.toString().trim() ?? '';
    if (fileText.isEmpty) {
      throw const TimetableReleaseException('manifest.json 缺少课表文件地址');
    }
    final file = manifestUri.resolve(fileText);
    final fileScheme = file.scheme.toLowerCase();
    if ((fileScheme != 'https' && fileScheme != 'http') || file.host.isEmpty) {
      throw const TimetableReleaseException('manifest.json 的课表文件地址不正确');
    }
    final sha = map['sha256']?.toString().trim() ?? '';
    if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha)) {
      throw const TimetableReleaseException('manifest.json 的校验值不正确');
    }
    return TimetableManifest(
      revision: revision,
      publishedAt: publishedAt,
      file: file,
      sha256: sha.toLowerCase(),
      notes: map['notes']?.toString() ?? '',
    );
  }

  static Future<List<int>> _getBytes(
    HttpClient client,
    Uri uri,
    int maxBytes,
  ) async {
    final request = await client.getUrl(uri).timeout(_timeout);
    request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(_timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.drain<void>();
      throw TimetableReleaseException('课表更新地址返回 HTTP ${response.statusCode}');
    }
    final length = response.contentLength;
    if (length > maxBytes) {
      await response.drain<void>();
      throw const TimetableReleaseException('课表更新文件过大');
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(_timeout)) {
      builder.add(chunk);
      if (builder.length > maxBytes) {
        throw const TimetableReleaseException('课表更新文件过大');
      }
    }
    return builder.takeBytes();
  }
}
