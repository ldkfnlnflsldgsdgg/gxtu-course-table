import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hsu_schedule/app_controller.dart';
import 'package:hsu_schedule/models.dart';
import 'package:hsu_schedule/parser.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled schedules parse into all class/language variants', () {
    final text = File('assets/preloaded_schedules.json').readAsStringSync();
    final data = jsonDecode(text) as Map<String, dynamic>;
    final entries = (data['schedules'] ?? data['semesters']) as List;
    final schedules = entries
        .map(
          (entry) => ScheduleParser.build(
            RawScrape.fromJson((entry as Map).cast<String, dynamic>()),
          ),
        )
        .toList();

    expect(schedules, hasLength(8));
    expect(schedules[0].student.name, '小霖');
    expect(schedules[0].student.id, '20260001');
    expect(schedules[0].semester.term, 1);
    expect(schedules[0].semester.academicYear, '2026-2027');
    expect(schedules[0].semester.totalWeeks, 19);
    expect(schedules[0].courses, hasLength(16));
    expect(schedules[0].periods, hasLength(10));
    expect(
      schedules[0].meetings.where((m) => m.courseName == '军训'),
      hasLength(28),
    );
    expect(schedules[0].courses.map((c) => c.name), contains('军事理论'));
    expect(
      schedules[0].meetings.where((m) => m.courseName == '军事理论'),
      hasLength(18),
    );
    expect(schedules[0].courses.map((c) => c.name), contains('大学英语1'));
    expect(schedules[0].courses.map((c) => c.name), isNot(contains('大学日语1')));
    expect(schedules[1].courses.map((c) => c.name), contains('大学日语1'));
    expect(schedules[1].courses.map((c) => c.name), isNot(contains('大学英语1')));
    expect(
      schedules[2].courses.firstWhere((c) => c.name == '工程图学').teacher,
      '李爱萍',
    );
    expect(schedules[3].courses.map((c) => c.name), contains('大学日语1'));
    expect(schedules[4].semester.term, 2);
    expect(schedules[4].semester.totalWeeks, 19);
    expect(schedules[4].courses, hasLength(12));
    expect(schedules[4].courses.map((c) => c.name), contains('工程力学'));
    expect(schedules[4].courses.map((c) => c.name), contains('大学英语2'));
    final lowerPhysics1 = schedules[4].courses.firstWhere(
      (c) => c.name == '大学物理Ⅰ',
    );
    expect(lowerPhysics1.meetings, hasLength(6));
    expect(
      lowerPhysics1.meetings.where((m) => m.startPeriod == 9),
      hasLength(2),
    );
    final lowerPolicy = schedules[4].courses.firstWhere(
      (c) => c.name == '形势与政策2',
    );
    expect(lowerPolicy.meetings.map((m) => m.day).toSet(), {2, 5});
    expect(schedules[5].courses.map((c) => c.name), contains('大学日语2'));
    expect(
      schedules[6].courses.firstWhere((c) => c.name == '工程力学').teacher,
      '邓敦杰',
    );
    expect(
      schedules[6].courses.firstWhere((c) => c.name == '大学英语2').teacher,
      '梁楷明',
    );
    final lowerPhysics2 = schedules[6].courses.firstWhere(
      (c) => c.name == '大学物理Ⅰ',
    );
    expect(lowerPhysics2.meetings, hasLength(6));
    expect(
      lowerPhysics2.meetings.where((m) => m.day == 1 && m.startPeriod == 9),
      hasLength(2),
    );
    expect(schedules[7].courses.map((c) => c.name), contains('大学日语2'));
  });

  test(
    'controller loads all variants and switches class, language and term',
    () async {
      SharedPreferences.setMockInitialValues({});
      final controller = AppController();
      await controller.initialize().timeout(const Duration(seconds: 20));

      expect(controller.hasPresetSemesters, isTrue);
      expect(controller.usingPresetSemesters, isTrue);
      expect(controller.schedule!.semester.term, 1);
      expect(controller.schedule!.courses, hasLength(16));
      expect(controller.presetSchedules, hasLength(8));
      expect(controller.currentPresetOption!.classId, 1);
      expect(controller.currentPresetOption!.language, 'en');

      await controller.switchPresetSchedule(3);
      expect(controller.schedule!.semester.term, 1);
      expect(controller.schedule!.courses, hasLength(16));
      expect(controller.currentPresetOption!.classId, 2);
      expect(controller.currentPresetOption!.language, 'jp');

      await controller.switchPresetSchedule(6);
      expect(controller.schedule!.semester.term, 2);
      expect(controller.schedule!.courses, hasLength(12));
      expect(controller.currentPresetOption!.classId, 2);
      expect(controller.currentPresetOption!.language, 'en');

      await controller.switchPresetSchedule(0);
      expect(controller.schedule!.semester.term, 1);
      expect(controller.schedule!.semester.totalWeeks, 19);
      controller.dispose();
    },
    timeout: const Timeout(Duration(seconds: 45)),
  );
}
