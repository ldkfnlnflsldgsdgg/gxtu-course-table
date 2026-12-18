import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hsu_schedule/app_controller.dart';
import 'package:hsu_schedule/models.dart';
import 'package:hsu_schedule/parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hsu_schedule/timetable_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled catalog covers 5 colleges, 9 majors and 40 schedules', () {
    final text = File('assets/preloaded_schedules.json').readAsStringSync();
    final data = jsonDecode(text) as Map<String, dynamic>;
    final catalog = TimetableCatalog.fromJson(
      (data['catalog'] as Map).cast<String, dynamic>(),
    );
    final entries = data['schedules'] as List;
    final schedules = entries
        .map(
          (entry) => ScheduleParser.build(
            RawScrape.fromJson((entry as Map).cast<String, dynamic>()),
          ),
        )
        .toList();

    expect(schedules, hasLength(40));
    expect(catalog.colleges, hasLength(5));
    final majors = catalog.colleges
        .expand((college) => college.majors)
        .toList();
    expect(majors, hasLength(9));
    expect(catalog.grades, ['2026']);

    final mechanical = catalog.major('mech', 'mechanical-engineering')!;
    expect(mechanical.classes.map((e) => e.id), ['1', '2']);
    expect(mechanical.languages.map((e) => e.id), ['en', 'jp']);
    for (final major in majors) {
      expect(major.languages.map((e) => e.id), containsAll(['en', 'jp']));
      if (major.id != 'mechanical-engineering') {
        expect(major.classes, hasLength(1));
      }
    }

    final first = schedules.first;
    expect(first.student.name, '小霖');
    expect(first.student.id, '20260001');
    expect(first.semester.academicYear, '2026-2027');

    final jpTimetable = entries
        .cast<Map>()
        .map((e) => e.cast<String, dynamic>())
        .firstWhere(
          (e) =>
              e['variant']['majorId'] == 'big-data-management' &&
              e['variant']['language'] == 'jp' &&
              e['variant']['term'] == 1,
        );
    final jpSchedule = ScheduleParser.build(
      RawScrape.fromJson(jpTimetable),
    );
    expect(jpSchedule.courses.map((c) => c.name), contains('大学日语1'));
    expect(jpSchedule.courses.map((c) => c.name), isNot(contains('大学英语1')));
  });

  test(
    'controller asks for a profile, then switches term and language',
    () async {
      SharedPreferences.setMockInitialValues({'auto_sync': false});
      final controller = AppController();
      await controller.initialize().timeout(const Duration(seconds: 20));

      expect(controller.needsTimetableSelection, isTrue);
      expect(controller.schedule, isNull);
      expect(controller.catalog.colleges, hasLength(5));

      await controller.selectTimetableProfile(
        collegeId: 'mech',
        majorId: 'mechanical-engineering',
        grade: '2026',
        language: 'en',
        classId: '1',
      );
      expect(controller.needsTimetableSelection, isFalse);
      expect(controller.selection!.term, 1);
      expect(controller.schedule!.semester.term, 1);
      expect(controller.schedule!.courses, hasLength(16));
      expect(controller.schedule!.courses.map((c) => c.name), contains('大学英语1'));

      await controller.switchTerm(2);
      expect(controller.selection!.term, 2);
      expect(controller.schedule!.semester.term, 2);
      expect(controller.schedule!.courses, hasLength(13));

      await controller.selectTimetableProfile(
        collegeId: 'mech',
        majorId: 'mechanical-engineering',
        grade: '2026',
        language: 'jp',
        classId: '2',
      );
      expect(controller.selection!.language, 'jp');
      expect(controller.selection!.classId, '2');
      expect(controller.selection!.term, 1);
      expect(controller.schedule!.courses.map((c) => c.name), contains('大学日语1'));
      expect(controller.schedule!.courses.map((c) => c.name), isNot(contains('大学英语1')));
      controller.dispose();
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}
