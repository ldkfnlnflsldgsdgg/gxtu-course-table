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

  test('bundled catalog covers 5 colleges, 9 majors and 56 schedules', () {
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

    expect(schedules, hasLength(56));
    expect(catalog.colleges, hasLength(5));
    final majors = catalog.colleges
        .expand((college) => college.majors)
        .toList();
    expect(majors, hasLength(9));
    expect(catalog.grades, ['2026']);

    final mechanical = catalog.major('mech', 'mechanical-engineering')!;
    expect(mechanical.classes.map((e) => e.id), ['1', '2']);
    expect(mechanical.languages.map((e) => e.id), ['en', 'jp']);
    const multiClassMajors = {
      'mechanical-engineering',
      'computer-science',
      'network-engineering',
      'digital-media-technology',
      'industrial-design',
    };
    for (final major in majors) {
      expect(major.languages.map((e) => e.id), containsAll(['en', 'jp']));
      if (multiClassMajors.contains(major.id)) {
        expect(
          major.classes.map((e) => e.name),
          ['1班', '2班'],
          reason: major.id,
        );
      } else {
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

  test('term-1 schedules use the expected military training rule', () {
    final text = File('assets/preloaded_schedules.json').readAsStringSync();
    final data = jsonDecode(text) as Map<String, dynamic>;
    final entries = (data['schedules'] as List).cast<Map<String, dynamic>>();
    const blocks = ['1-2', '3-4', '5-6', '7-8'];
    const splitMajors = {
      'computer-science',
      'network-engineering',
      'digital-media-technology',
      'industrial-design',
    };

    for (final entry in entries) {
      final variant = entry['variant'] as Map<String, dynamic>;
      final kb = ((entry['rawSchedule'] as Map)['kbList'] as List)
          .cast<Map<String, dynamic>>();
      final label =
          '${variant['majorId']}/${variant['classId']}/'
          '${variant['language']}/${variant['term']}';

      final theoryTeachers = kb
          .where((item) => item['kcmc'] == '军事理论')
          .map((item) => item['xm'])
          .toSet();
      if (variant['term'] != 1) {
        expect(theoryTeachers, isEmpty, reason: label);
        continue;
      }

      if (variant['majorId'] == 'mechanical-engineering') {
        final military = kb
            .where((item) => item['kcmc'] == '军事技能')
            .toList();
        expect(military, hasLength(2), reason: '$label military grid');
        expect(
          military
              .map((item) =>
                  '${item['xqj']}-${item['jc']}-${item['zcd']}')
              .toSet(),
          {'1-1-2-14-16', '7-9-10-14-16'},
          reason: '$label military grid shape',
        );
        expect(theoryTeachers, hasLength(1), reason: '$label 军事理论 teachers');
        continue;
      }

      expect(
        kb.any((item) => item['kcmc'] == '军事技能'),
        isTrue,
        reason: '$label missing 军事技能',
      );
      expect(theoryTeachers, hasLength(1), reason: '$label 军事理论 teachers');
      if (splitMajors.contains(variant['majorId'])) {
        expect(
          theoryTeachers,
          {variant['classId'] == '2' ? '石寒冬' : '刘俊杰'},
          reason: label,
        );
      }

      final military = kb
          .where(
            (item) =>
                item['kcmc'] == '军事技能' && item['zcd'] == '14-15',
          )
          .toList();
      expect(military, hasLength(28), reason: '$label military grid');
      expect(
        military.map((item) => '${item['xqj']}-${item['jc']}').toSet(),
        {
          for (var day = 1; day <= 7; day++)
            for (final block in blocks) '$day-$block',
        },
        reason: '$label military grid shape',
      );
      for (final item in kb) {
        if (item['kcmc'] == '军事技能' && item['zcd'] == '14-15') continue;
        final firstPeriod = int.parse(
          (item['jc'] as String).split('-').first,
        );
        expect(
          firstPeriod <= 8 &&
              _weeksOverlap(item['zcd'] as String, 14, 15),
          isFalse,
          reason: '$label has ${item['kcmc']} in weeks 14-15 periods 1-8',
        );
      }
    }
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
      expect(controller.schedule!.courses, hasLength(15));
      expect(controller.schedule!.courses.map((c) => c.name), contains('大学英语1'));

      await controller.switchTerm(2);
      expect(controller.selection!.term, 2);
      expect(controller.schedule!.semester.term, 2);
      expect(controller.schedule!.courses, hasLength(12));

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

bool _weeksOverlap(String zcd, int start, int end) {
  final parts = zcd
      .split('-')
      .where((part) => part.isNotEmpty)
      .map(int.parse)
      .toList();
  return parts.first <= end && parts.last >= start;
}
