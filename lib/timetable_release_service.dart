import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'app_meta.dart';
import 'models.dart';
import 'timetable_catalog.dart';

class TimetableReleaseException implements Exception {
  final String message;
  const TimetableReleaseException(this.message);

  @override
  String toString() => message;
}

class TimetableEntry {
  final TimetableVariant variant;
  final Uri file;
  final String sha256;
  final String dataState;

  const TimetableEntry({
    required this.variant,
    required this.file,
    required this.sha256,
    this.dataState = '',
  });
}

class TimetableManifest {
  final String revision;
  final DateTime publishedAt;
  final String notes;
  final TimetableCatalog catalog;
  final List<TimetableEntry> entries;

  const TimetableManifest({
    required this.revision,
    required this.publishedAt,
    required this.notes,
    required this.catalog,
    required this.entries,
  });

  TimetableEntry? entryFor(TimetableVariant variant) {
    for (final entry in entries) {
      if (entry.variant == variant) return entry;
    }
    return null;
  }
}

class TimetableManifestResult {
  final TimetableManifest manifest;
  final Uri manifestUri;

  const TimetableManifestResult(this.manifest, this.manifestUri);
}

/// Fetches a v2 timetable manifest and one verified combination file.
///
/// The manifest is the only mutable file. Each timetable file is immutable and
/// addressed by revision, so the app can keep several local versions and fall
/// back to the bundled timetable when a download or checksum fails.
class TimetableReleaseService {
  static const _timeout = Duration(seconds: 10);
  static const _maxManifestBytes = 512 * 1024;
  static const _maxEntryBytes = 2 * 1024 * 1024;
  static String get _userAgent => 'course-table/${AppMeta.version}';

  static Future<TimetableManifestResult> fetchManifest(
    List<Uri> manifestUris,
  ) async {
    if (manifestUris.isEmpty) {
      throw const TimetableReleaseException('尚未配置课表更新地址');
    }
    Object? lastError;
    for (final manifestUri in manifestUris) {
      try {
        final scheme = manifestUri.scheme.toLowerCase();
        if ((scheme != 'https' && scheme != 'http') ||
            manifestUri.host.isEmpty) {
          throw const TimetableReleaseException('课表更新地址必须是完整的 http(s) 地址');
        }
        final manifestBytes = await _getBytes(
          manifestUri,
          _maxManifestBytes,
          accept: 'application/json',
        );
        final manifest = parseManifest(utf8.decode(manifestBytes), manifestUri);
        return TimetableManifestResult(manifest, manifestUri);
      } on TimetableReleaseException catch (e) {
        lastError = e;
      } catch (e) {
        lastError = e;
      }
    }
    final message = lastError is TimetableReleaseException
        ? lastError.message
        : '无法连接课表更新地址，已保留当前课表';
    throw TimetableReleaseException(message);
  }

  static TimetableManifest parseManifest(String text, Uri manifestUri) {
    final decoded = jsonDecode(text);
    if (decoded is! Map) {
      throw const TimetableReleaseException('manifest.json 格式不正确');
    }
    final map = decoded.cast<String, dynamic>();
    final schema = int.tryParse(map['schemaVersion']?.toString().trim() ?? '');
    if (schema != 2) {
      throw const TimetableReleaseException('不支持的课表版本格式（需要 schemaVersion 2）');
    }
    final revision = map['revision']?.toString().trim() ?? '';
    if (revision.isEmpty || revision.length > 128 || revision.contains('\n')) {
      throw const TimetableReleaseException('manifest.json 缺少有效版本号');
    }
    final publishedAt = DateTime.tryParse(
      map['publishedAt']?.toString() ?? '',
    );
    if (publishedAt == null) {
      throw const TimetableReleaseException('manifest.json 缺少有效发布时间');
    }
    final catalogJson = map['catalog'];
    if (catalogJson is! Map) {
      throw const TimetableReleaseException('manifest.json 缺少学院/专业配置');
    }
    final catalog = TimetableCatalog.fromJson(
      catalogJson.cast<String, dynamic>(),
    );
    if (catalog.colleges.isEmpty) {
      throw const TimetableReleaseException('manifest.json 的学院/专业配置为空');
    }
    final rawEntries = map['entries'];
    if (rawEntries is! List || rawEntries.isEmpty) {
      throw const TimetableReleaseException('manifest.json 缺少课表文件列表');
    }
    final entries = <TimetableEntry>[];
    final keys = <String>{};
    for (final raw in rawEntries) {
      if (raw is! Map) {
        throw const TimetableReleaseException('manifest.json 的课表条目格式不正确');
      }
      final entry = raw.cast<String, dynamic>();
      final variant = TimetableVariant.fromJson(entry);
      if (!catalog.hasVariant(variant)) {
        throw const TimetableReleaseException('manifest.json 包含不存在的学院/专业/语种组合');
      }
      if (!keys.add(variant.key)) {
        throw const TimetableReleaseException('manifest.json 包含重复的课表组合');
      }
      final fileText = entry['file']?.toString().trim() ?? '';
      if (fileText.isEmpty) {
        throw const TimetableReleaseException('manifest.json 缺少课表文件地址');
      }
      final file = manifestUri.resolve(fileText);
      final fileScheme = file.scheme.toLowerCase();
      if ((fileScheme != 'https' && fileScheme != 'http') ||
          file.host.isEmpty) {
        throw const TimetableReleaseException('manifest.json 的课表文件地址不正确');
      }
      final sha = entry['sha256']?.toString().trim() ?? '';
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha)) {
        throw const TimetableReleaseException('manifest.json 的校验值不正确');
      }
      entries.add(
        TimetableEntry(
          variant: variant,
          file: file,
          sha256: sha.toLowerCase(),
          dataState: entry['dataState']?.toString() ?? '',
        ),
      );
    }
    return TimetableManifest(
      revision: revision,
      publishedAt: publishedAt,
      notes: map['notes']?.toString() ?? '',
      catalog: catalog,
      entries: entries,
    );
  }

  /// Downloads one combination file and verifies its SHA-256.
  static Future<String> fetchEntry(TimetableEntry entry) async {
    final bytes = await _getBytes(
      entry.file,
      _maxEntryBytes,
      accept: 'application/json',
    );
    final actual = sha256.convert(bytes).toString();
    if (actual.toLowerCase() != entry.sha256.toLowerCase()) {
      throw const TimetableReleaseException('课表文件校验失败，已保留当前课表');
    }
    return utf8.decode(bytes);
  }

  static Future<List<int>> _getBytes(
    Uri uri,
    int maxBytes, {
    String accept = 'application/json',
  }) async {
    final client = HttpClient()
      ..connectionTimeout = _timeout
      ..userAgent = _userAgent;
    try {
      final request = await client.getUrl(uri).timeout(_timeout);
      request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      // GitHub's contents API returns metadata JSON by default; requesting the
      // raw media type lets it serve the same bytes as raw.githubusercontent.
      request.headers.set(
        HttpHeaders.acceptHeader,
        uri.host == 'api.github.com'
            ? 'application/vnd.github.raw+json'
            : accept,
      );
      final response = await request.close().timeout(_timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        throw TimetableReleaseException(
          '课表更新地址返回 HTTP ${response.statusCode}',
        );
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
    } on TimetableReleaseException {
      rethrow;
    } on TimeoutException {
      throw const TimetableReleaseException('连接课表更新地址超时，已保留当前课表');
    } on SocketException {
      throw const TimetableReleaseException('无法连接课表更新地址，已保留当前课表');
    } on HandshakeException {
      throw const TimetableReleaseException('课表更新地址的 HTTPS 连接失败，已保留当前课表');
    } on FormatException {
      throw const TimetableReleaseException('课表更新地址返回的数据格式不正确');
    } finally {
      client.close(force: true);
    }
  }
}

// Kept here so callers can parse a single schedule file without depending on
// the storage layer.
RawScrape parseTimetableEntryJson(String text, TimetableVariant variant) {
  final decoded = jsonDecode(text);
  if (decoded is! Map) {
    throw const TimetableReleaseException('下载的课表文件格式不正确');
  }
  final map = decoded.cast<String, dynamic>();
  try {
    return RawScrape.fromJson(map);
  } catch (_) {
    throw const TimetableReleaseException('下载的课表文件格式不正确');
  }
}
