import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hsu_schedule/app_controller.dart';
import 'package:hsu_schedule/timetable_release_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  Future<_ReleaseServer> startReleaseServer({String? revision}) async {
    final text = await File('assets/preloaded_schedules.json').readAsString();
    final schedules =
        (jsonDecode(text) as Map<String, dynamic>)['schedules'] as List;
    final rev = revision ?? 'test-r1';
    final release = jsonEncode({
      'schemaVersion': 1,
      'revision': rev,
      'publishedAt': '2026-12-18T13:30:00+08:00',
      'schedules': schedules,
    });
    final bytes = utf8.encode(release);
    final digest = sha256.convert(bytes).toString();
    final manifest = jsonEncode({
      'schemaVersion': 1,
      'revision': rev,
      'publishedAt': '2026-12-18T13:30:00+08:00',
      'file': 'releases/$rev.json',
      'sha256': digest,
    });
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      if (request.uri.path == '/manifest.json') {
        request.response
          ..headers.contentType = ContentType.json
          ..write(manifest);
      } else if (request.uri.path == '/releases/$rev.json') {
        request.response
          ..headers.contentType = ContentType.json
          ..add(bytes);
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    return _ReleaseServer(server, rev);
  }

  test(
    'fetches and verifies a versioned release, then skips a known revision',
    () async {
      final server = await startReleaseServer();
      addTearDown(() => server.close());
      final manifestUri = Uri.parse(
        'http://127.0.0.1:${server.port}/manifest.json',
      );
      final first = await TimetableReleaseService.fetch(manifestUri);
      expect(first.manifest.revision, 'test-r1');
      expect(first.hasData, isTrue);
      expect(
        (jsonDecode(first.json!) as Map<String, dynamic>)['schedules'],
        hasLength(8),
      );

      final second = await TimetableReleaseService.fetch(
        manifestUri,
        knownRevision: 'test-r1',
        hasCache: true,
      );
      expect(second.hasData, isFalse);
    },
  );

  test(
    'controller applies a remote timetable and can restore the bundled one',
    () async {
      final server = await startReleaseServer(revision: 'controller-r1');
      addTearDown(() => server.close());
      SharedPreferences.setMockInitialValues({
        'auto_sync': false,
        'timetable_manifest_url':
            'http://127.0.0.1:${server.port}/manifest.json',
      });
      final controller = AppController();
      await controller.initialize().timeout(const Duration(seconds: 20));
      expect(controller.usingPresetSemesters, isTrue);
      expect(controller.usingRemoteTimetable, isFalse);

      await controller.refreshPresetTimetable();
      expect(controller.error, isNull);
      expect(controller.usingRemoteTimetable, isTrue);
      expect(controller.remoteTimetableRevision, 'controller-r1');
      expect(controller.schedule!.courses, hasLength(16));

      await controller.restoreBundledTimetable();
      expect(controller.usingRemoteTimetable, isFalse);
      expect(controller.remoteTimetableRevision, isNull);
      expect(controller.remoteTimetableSuspended, isTrue);
      expect(controller.schedule!.courses, hasLength(16));
      controller.dispose();
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}

class _ReleaseServer {
  final HttpServer server;
  final String revision;
  _ReleaseServer(this.server, this.revision);

  int get port => server.port;
  Future<void> close() => server.close(force: true);
}
