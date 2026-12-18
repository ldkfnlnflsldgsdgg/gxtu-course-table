import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hsu_schedule/app_controller.dart';
import 'package:hsu_schedule/timetable_catalog.dart';
import 'package:hsu_schedule/timetable_release_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final manifestRevision =
      (jsonDecode(File('timetable/manifest.json').readAsStringSync()) as Map)['revision']
          as String;

  Future<_ReleaseServer> startReleaseServer() async {
    final manifestText = File('timetable/manifest.json').readAsStringSync();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final path = request.uri.path;
      if (path == '/manifest.json') {
        request.response
          ..headers.contentType = ContentType.json
          ..write(manifestText);
      } else if (path.startsWith('/releases/')) {
        final file = File('timetable$path');
        if (file.existsSync()) {
          request.response
            ..headers.contentType = ContentType.json
            ..write(await file.readAsString());
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
      } else {
        request.response.statusCode = HttpStatus.notFound;
      }
      await request.response.close();
    });
    return _ReleaseServer(server);
  }

  test('fetches a v2 manifest and verifies one combination', () async {
    final server = await startReleaseServer();
    addTearDown(() => server.close());
    final manifestUri = Uri.parse(
      'http://127.0.0.1:${server.port}/manifest.json',
    );
    final result = await TimetableReleaseService.fetchManifest([manifestUri]);
    expect(result.manifest.revision, manifestRevision);
    expect(result.manifest.entries, hasLength(40));
    expect(result.manifest.catalog.colleges, hasLength(5));

    const variant = TimetableVariant(
      collegeId: 'mech',
      majorId: 'mechanical-engineering',
      grade: '2026',
      language: 'en',
      classId: '1',
      term: 1,
    );
    final entry = result.manifest.entryFor(variant);
    expect(entry, isNotNull);
    final json = await TimetableReleaseService.fetchEntry(entry!);
    final raw = parseTimetableEntryJson(json, variant);
    expect((raw.rawSchedule['kbList'] as List), isNotEmpty);
  });

  test(
    'controller downloads the selected combination, keeps old versions and can roll back',
    () async {
      final server = await startReleaseServer();
      addTearDown(() => server.close());
      SharedPreferences.setMockInitialValues({
        'auto_sync': false,
        'timetable_manifest_url':
            'http://127.0.0.1:${server.port}/manifest.json',
      });
      final controller = AppController();
      await controller.initialize().timeout(const Duration(seconds: 20));
      expect(controller.needsTimetableSelection, isTrue);
      expect(controller.usingPresetSemesters, isFalse);

      await controller.selectTimetableProfile(
        collegeId: 'mech',
        majorId: 'mechanical-engineering',
        grade: '2026',
        language: 'en',
        classId: '1',
      );
      expect(controller.usingPresetSemesters, isTrue);
      expect(controller.usingRemoteTimetable, isFalse);
      expect(controller.schedule!.courses, hasLength(16));

      await controller.refreshPresetTimetable();
      expect(controller.error, isNull);
      expect(controller.usingRemoteTimetable, isTrue);
      expect(controller.remoteTimetableRevision, manifestRevision);
      expect(controller.currentRemoteVersions, hasLength(1));
      expect(controller.schedule!.courses, hasLength(16));

      await controller.restoreBundledTimetable();
      expect(controller.usingRemoteTimetable, isFalse);
      expect(controller.activeTimetableRevision, 'bundled');
      expect(controller.currentSelectionPinned, isTrue);

      // A pinned old version is kept when a new check runs.
      await controller.refreshPresetTimetable();
      expect(controller.usingRemoteTimetable, isFalse);
      expect(controller.currentRemoteVersions, hasLength(1));

      await controller.activateTimetableVersion(manifestRevision);
      expect(controller.usingRemoteTimetable, isTrue);
      expect(controller.currentSelectionPinned, isFalse);
      controller.dispose();
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}

class _ReleaseServer {
  final HttpServer server;
  _ReleaseServer(this.server);

  int get port => server.port;
  Future<void> close() => server.close(force: true);
}
