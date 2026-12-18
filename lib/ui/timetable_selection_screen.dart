import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../models.dart';
import '../timetable_catalog.dart';
import 'components.dart';

class TimetableSelectionScreen extends StatefulWidget {
  final AppController controller;
  final bool onboarding;
  const TimetableSelectionScreen({
    super.key,
    required this.controller,
    this.onboarding = false,
  });

  @override
  State<TimetableSelectionScreen> createState() =>
      _TimetableSelectionScreenState();
}

class _TimetableSelectionScreenState extends State<TimetableSelectionScreen> {
  String? _collegeId;
  String? _majorId;
  String? _grade;
  String? _language;
  String? _classId;
  bool _saving = false;
  String? _error;

  AppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    final selected = controller.selection;
    if (selected != null) {
      _collegeId = selected.collegeId;
      _majorId = selected.majorId;
      _grade = selected.grade;
      _language = selected.language;
      _classId = selected.classId;
    }
  }

  CollegeChoice? get _college =>
      _collegeId == null ? null : controller.catalog.college(_collegeId!);

  MajorChoice? get _major => _college == null || _majorId == null
      ? null
      : _college!.major(_majorId!);

  bool get _complete =>
      _college != null &&
      _major != null &&
      _grade != null &&
      _language != null &&
      _classId != null;

  void _selectCollege(String? id) {
    setState(() {
      if (_collegeId == id) return;
      _collegeId = id;
      _majorId = null;
      _grade = null;
      _language = null;
      _classId = null;
      _error = null;
    });
  }

  void _selectMajor(String? id) {
    setState(() {
      if (_majorId == id) return;
      _majorId = id;
      final major = id == null ? null : _college?.major(id);
      _grade = null;
      _language = null;
      _classId = major != null && major.classes.length == 1
          ? major.classes.first.id
          : null;
      _error = null;
    });
  }

  Future<void> _submit() async {
    final major = _major;
    if (!_complete || major == null) {
      setState(() => _error = '请先完成学院、专业、年级和语种选择');
      return;
    }
    if (_classId == null && major.classes.isNotEmpty) {
      _classId = major.classes.first.id;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await controller.selectTimetableProfile(
        collegeId: _collegeId!,
        majorId: _majorId!,
        grade: _grade!,
        language: _language!,
        classId: _classId!,
      );
      if (!mounted) return;
      if (!widget.onboarding) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString().replaceFirst('Bad state: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalog = controller.catalog;
    final scheme = Theme.of(context).colorScheme;
    final major = _major;
    final college = _college;
    return Scaffold(
      appBar: widget.onboarding
          ? null
          : AppBar(
              title: const Text('课表设置'),
              actions: [
                TextButton(
                  onPressed: _saving ? null : _submit,
                  child: const Text('保存'),
                ),
                const SizedBox(width: 6),
              ],
            ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          children: [
            PageHeader(
              kicker: 'TIMETABLE',
              title: widget.onboarding ? '选择你的课表' : '修改我的课表',
              subtitle: '按学院、专业、年级、语种依次选择；进入课表后只在左上角切换上/下学期。',
            ),
            const SizedBox(height: 16),
            if (catalog.colleges.isEmpty)
              const SectionCard(
                child: Text('暂时没有学院/专业配置，请稍后重试。'),
              ),
            SectionCard(
              kicker: '01 COLLEGE',
              title: '学院',
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final item in catalog.colleges)
                    ChoiceChip(
                      label: Text(item.name),
                      selected: _collegeId == item.id,
                      onSelected: (_) => _selectCollege(item.id),
                    ),
                ],
              ),
            ),
            if (college != null) ...[
              const SizedBox(height: 12),
              SectionCard(
                kicker: '02 MAJOR',
                title: '专业',
                subtitle: college.name,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in college.majors)
                      ChoiceChip(
                        label: Text(item.name),
                        selected: _majorId == item.id,
                        onSelected: (_) => _selectMajor(item.id),
                      ),
                  ],
                ),
              ),
            ],
            if (major != null) ...[
              const SizedBox(height: 12),
              SectionCard(
                kicker: '03 GRADE',
                title: '年级',
                subtitle: '当前只提供已导入数据的年级',
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final item in major.grades)
                      ChoiceChip(
                        label: Text('$item级'),
                        selected: _grade == item,
                        onSelected: (_) => setState(() {
                          _grade = item;
                          _language = null;
                          _classId = null;
                          _error = null;
                        }),
                      ),
                  ],
                ),
              ),
              if (_grade != null) ...[
                const SizedBox(height: 12),
                SectionCard(
                  kicker: '04 LANGUAGE',
                  title: '语种',
                  subtitle: '英语 / 日语',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in major.languages)
                        ChoiceChip(
                          label: Text(item.name),
                          selected: _language == item.id,
                          onSelected: (_) => setState(() {
                            _language = item.id;
                            _classId = major.classes.length == 1
                                ? major.classes.first.id
                                : null;
                            _error = null;
                          }),
                        ),
                    ],
                  ),
                ),
              ],
              if (major.classes.length > 1 && _language != null) ...[
                const SizedBox(height: 12),
                SectionCard(
                  kicker: '05 CLASS',
                  title: '班级',
                  subtitle: '${major.name}分为多个班',
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in major.classes)
                        ChoiceChip(
                          label: Text(item.name),
                          selected: _classId == item.id,
                          onSelected: (_) => setState(() {
                            _classId = item.id;
                            _error = null;
                          }),
                        ),
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 16),
            SectionCard(
              kicker: 'SUMMARY',
              title: '你的选择',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _summary(catalog, college, major),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '2027 级及以后的数据暂未提供，后续拿到新数据会在 App 内自动更新。',
                    style: TextStyle(
                      fontSize: 9.5,
                      height: 1.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: TextStyle(fontSize: 10, color: scheme.error),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _submit,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check, size: 18),
                      label: Text(
                        _saving
                            ? '正在载入…'
                            : (widget.onboarding ? '进入课表' : '保存并进入课表'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _summary(
    TimetableCatalog catalog,
    CollegeChoice? college,
    MajorChoice? major,
  ) {
    final parts = <String>[];
    if (college != null) parts.add(college.name);
    if (major != null) {
      parts.add(major.name);
      if (major.classes.length > 1) {
        final item = major.classes.where((e) => e.id == _classId).firstOrNull;
        if (item != null) parts.add(item.name);
      }
    }
    if (_grade != null) parts.add('$_grade级');
    if (major != null) {
      final item = major.languages.where((e) => e.id == _language).firstOrNull;
      if (item != null) parts.add(item.name);
    }
    return parts.isEmpty ? '请依次选择学院、专业、年级和语种' : parts.join(' · ');
  }
}
