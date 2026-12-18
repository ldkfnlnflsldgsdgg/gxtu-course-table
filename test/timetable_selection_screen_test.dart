import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hsu_schedule/app_controller.dart';
import 'package:hsu_schedule/ui/timetable_selection_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('first-run selection follows college → major → grade → language → class',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 3000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('home_widget'),
      (_) async => true,
    );
    SharedPreferences.setMockInitialValues({'auto_sync': false});
    final controller = AppController();
    await tester.runAsync(controller.initialize);

    await tester.pumpWidget(
      MaterialApp(
        home: TimetableSelectionScreen(
          controller: controller,
          onboarding: true,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('选择你的课表'), findsOneWidget);

    Future<void> pick(String label) async {
      final finder = find.widgetWithText(ChoiceChip, label);
      await tester.tap(finder);
      await tester.pump();
    }

    await pick('机电工程与自动化学院');
    await pick('机械工程');
    await pick('2026级');
    expect(find.widgetWithText(ChoiceChip, '英语'), findsOneWidget);
    await pick('英语');
    await pick('1班');
    expect(find.widgetWithText(ChoiceChip, '1班'), findsOneWidget);

    final submit = find.widgetWithText(FilledButton, '进入课表');
    await tester.tap(submit);
    // The onboarding screen stays mounted in this isolated test while its
    // button shows a spinner; don't wait for animations to settle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(controller.selection, isNotNull);
    expect(controller.selection!.collegeId, 'mech');
    expect(controller.selection!.majorId, 'mechanical-engineering');
    expect(controller.selection!.language, 'en');
    expect(controller.selection!.classId, '1');
    expect(controller.schedule, isNotNull);
    expect(controller.schedule!.semester.term, 1);
    controller.dispose();
  });
}
