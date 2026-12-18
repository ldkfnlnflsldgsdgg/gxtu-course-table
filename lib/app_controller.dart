import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import 'calendar_export.dart';
import 'app_meta.dart';
import 'generic_html_parser.dart';
import 'imported_schedule_service.dart';
import 'imported_source.dart';
import 'manual_course.dart';
import 'parser.dart';
import 'schedule_overlays.dart';
import 'models.dart';
import 'storage.dart';
import 'school_registry.dart';
import 'sync_service.dart';
import 'timetable_release_service.dart';

class PresetOption {
  final int term;
  final int classId;
  final String language;
  const PresetOption({
    required this.term,
    required this.classId,
    required this.language,
  });

  String get className => '机械$classId班';
  String get classShortName => '$classId班';
  String get languageName => language == 'jp' ? '日语' : '英语';
  String get shortLabel =>
      '${term == 1 ? '上' : '下'}·$classShortName·$languageName';
  String fullLabel(String academicYear) =>
      '$academicYear ${term == 1 ? '上学期' : '下学期'} · $className · $languageName';
}

class AppController extends ChangeNotifier {
  AppStorage? _storage;
  Schedule? schedule;
  Schedule? _baseSchedule;
  List<ManualCourseEntry> _manualCourses = [];
  List<MeetingMove> _meetingMoves = [];
  AppSettings settings = const AppSettings();
  bool credentialsSaved = false;
  bool syncing = false;
  String? error;
  bool showLogin = false;
  bool loginBusy = false;
  bool compactMode = false;
  bool initialized = false;
  DateTime? lastSync;
  List<Schedule> _presetSchedules = [];
  List<PresetOption> _presetOptions = [];
  int _presetIndex = 0;
  bool _usingPreset = false;
  bool _usingRemoteTimetable = false;
  String? _remoteTimetableRevision;
  DateTime? _remoteTimetablePublishedAt;
  DateTime? _remoteTimetableCheckedAt;
  bool _remoteTimetableSuspended = false;
  bool _updatingTimetable = false;
  int semesterRevision = 0;

  Timer? _desktopTimer;
  bool _syncing = false;

  AppStorage get storage => _storage!;

  Future<void> initialize() async {
    _storage = await AppStorage.create();
    settings = _storage!.settings;
    lastSync = settings.lastSync;
    _remoteTimetableRevision = _storage!.remoteTimetableRevision;
    _remoteTimetablePublishedAt = _storage!.remoteTimetablePublishedAt;
    _remoteTimetableCheckedAt = _storage!.remoteTimetableCheckedAt;
    _remoteTimetableSuspended = _storage!.remoteTimetableSuspended;
    compactMode = _storage!.compactWidget;
    credentialsSaved = (await _storage!.readCredentials()) != null;
    await _loadPresetSchedules();
    final imported = _storage!.loadImportedSource();
    if (_storage!.sourceMode == 'imported' && imported != null) {
      schedule = ImportedScheduleService.parse(imported);
    } else {
      schedule = _storage!.loadSchedule();
    }
    _baseSchedule = schedule;
    if (schedule == null && _presetSchedules.isNotEmpty) {
      _usingPreset = true;
      final stored = _storage!.presetSemesterIndex;
      _presetIndex = stored >= 0 && stored < _presetSchedules.length
          ? stored
          : _defaultPresetIndex();
      _baseSchedule = _presetSchedules[_presetIndex];
      schedule = _baseSchedule;
    }
    _manualCourses = _storage!.loadManualCourses();
    _meetingMoves = _storage!.loadMeetingMoves();
    if (schedule != null) schedule = _withManual(schedule!);
    if (schedule != null) {
      try {
        await WidgetBridge.update(schedule!, settings);
      } catch (e) {
        debugPrint('widget init update failed: $e');
      }
    }
    showLogin = false;
    unawaited(SchoolRegistry.refresh());
    initialized = true;
    notifyListeners();
    unawaited(maybeRefreshRemoteTimetable());
    try {
      if (settings.autoSync) {
        if (Platform.isAndroid) {
          await WorkScheduler.scheduleDaily(settings);
        } else {
          _startDesktopTimer();
        }
      }
      if (credentialsSaved && settings.autoSync && _needsTodaySync) {
        unawaited(sync(silent: true));
      }
    } catch (e) {
      debugPrint('background init failed: $e');
    }
  }

  bool get _needsTodaySync {
    final last = lastSync;
    if (last == null) return true;
    final now = DateTime.now();
    return last.year != now.year ||
        last.month != now.month ||
        last.day != now.day;
  }

  Future<void> sync({bool silent = false}) async {
    if (_syncing) return;
    final storage = _storage;
    if (storage == null) return;
    if (_usingPreset) {
      await refreshPresetTimetable(silent: silent);
      return;
    }
    if (storage.sourceMode != 'imported' && !credentialsSaved) {
      showLogin = true;
      notifyListeners();
      return;
    }
    _syncing = true;
    syncing = true;
    error = null;
    notifyListeners();
    try {
      final next = storage.sourceMode == 'imported'
          ? await ImportedScheduleService.refresh(storage)
          : await SyncService.sync(storage);
      if (storage.sourceMode == 'imported') {
        await WidgetBridge.update(next, settings);
      }
      _usingPreset = false;
      _baseSchedule = next;
      schedule = _withManual(next);
      settings = storage.settings;
      lastSync = settings.lastSync;
      credentialsSaved = (await storage.readCredentials()) != null;
      await _publishEffective();
      error = null;
    } catch (e) {
      error = _messageFor(e);
      if (e is NoCredentialsException) {
        credentialsSaved = false;
        showLogin = true;
      }
      if (!silent) {
        // The UI shows the error in a snackbar / account card.
      }
    } finally {
      _syncing = false;
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> saveCredentials(String username, String password) async {
    final storage = _storage;
    if (storage == null) return;
    loginBusy = true;
    error = null;
    notifyListeners();
    try {
      await storage.writeCredentials(Credentials(username.trim(), password));
      await storage.setSourceMode('native');
      await storage.clearImportedSource();
      await storage.setLoginDismissed(false);
      credentialsSaved = true;
      showLogin = false;
      settings = storage.settings.copyWith(username: username.trim());
      loginBusy = false;
      notifyListeners();
      await sync();
    } catch (e) {
      loginBusy = false;
      error = e.toString();
      notifyListeners();
    }
  }

  Future<void> dismissLogin() async {
    showLogin = false;
    await _storage?.setLoginDismissed(true);
    notifyListeners();
  }

  void openLogin() {
    showLogin = true;
    notifyListeners();
  }

  Future<void> clearCredentials() async {
    await _storage?.clearCredentials();
    credentialsSaved = false;
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings next) async {
    settings = await _storage!.saveSettings(next);
    if (Platform.isAndroid) {
      await WorkScheduler.scheduleDaily(settings);
    } else if (settings.autoSync) {
      _startDesktopTimer();
    } else {
      _desktopTimer?.cancel();
    }
    if (schedule != null) await WidgetBridge.update(schedule!, settings);
    notifyListeners();
  }

  Future<void> setCompactMode(bool value) async {
    compactMode = value;
    await _storage?.setCompactWidget(value);
    notifyListeners();
  }

  Future<void> reloadSchedule() async {
    final storage = _storage;
    if (storage == null) return;
    settings = storage.settings;
    lastSync = settings.lastSync;
    _manualCourses = storage.loadManualCourses();
    _meetingMoves = storage.loadMeetingMoves();
    _baseSchedule = _usingPreset && _presetSchedules.isNotEmpty
        ? _presetSchedules[_presetIndex]
        : _loadBase(storage);
    schedule = _baseSchedule == null ? null : _withManual(_baseSchedule!);
    notifyListeners();
    unawaited(maybeRefreshRemoteTimetable());
  }

  bool get usingImportedSource => _storage?.sourceMode == 'imported';

  bool get usingPresetSemesters => _usingPreset && _presetSchedules.isNotEmpty;

  bool get usingRemoteTimetable => _usingRemoteTimetable;

  String? get remoteTimetableRevision => _remoteTimetableRevision;

  DateTime? get remoteTimetablePublishedAt => _remoteTimetablePublishedAt;

  DateTime? get remoteTimetableCheckedAt => _remoteTimetableCheckedAt;

  bool get remoteTimetableSuspended => _remoteTimetableSuspended;

  String get timetableManifestUrl {
    final custom = settings.timetableManifestUrl.trim();
    return custom.isNotEmpty ? custom : AppMeta.defaultTimetableManifestUrl;
  }

  bool get hasTimetableManifestUrl => timetableManifestUrl.isNotEmpty;

  bool get hasPresetSemesters => _presetSchedules.length > 1;

  List<Schedule> get presetSchedules => List.unmodifiable(_presetSchedules);

  int get presetIndex => _presetIndex;

  List<PresetOption> get presetOptions => List.unmodifiable(_presetOptions);

  PresetOption? get currentPresetOption =>
      _presetIndex >= 0 && _presetIndex < _presetOptions.length
      ? _presetOptions[_presetIndex]
      : null;

  String get currentPresetLabel {
    final option = currentPresetOption;
    final current = schedule;
    if (option == null || current == null) return current?.semester.name ?? '—';
    return option.fullLabel(current.semester.academicYear);
  }

  ImportedSource? get currentImportedSource => _storage?.loadImportedSource();

  Future<void> applyImportedSource(ImportedSource source) async {
    final storage = _storage;
    if (storage == null) return;
    final host = Uri.tryParse(source.url)?.host ?? '';
    if (host.contains('hsu.edu.cn')) {
      throw const ImportException('黄山学院请使用“已适配高校”里的黄山学院入口登录同步，不要从未适配网页导入。');
    }
    final parsed = ImportedScheduleService.parse(source);
    if (parsed == null) {
      throw ImportException(lastParseError ?? '没有识别到课表，请确认当前页面显示了完整课程表');
    }
    final missingRoom = parsed.meetings
        .where((m) => m.room.trim().isEmpty)
        .length;
    if (missingRoom > 0) {
      throw ImportException(
        '识别到 $missingRoom 个上课时段缺少教室，已拒绝导入，避免覆盖原课表。请确认页面显示完整教室后再导入。',
      );
    }
    await storage.saveImportedSource(source);
    _usingPreset = false;
    _baseSchedule = parsed;
    schedule = _withManual(parsed);
    settings = storage.settings;
    lastSync = DateTime.now();
    credentialsSaved = false;
    showLogin = false;
    error = null;
    await _publishEffective();
    notifyListeners();
  }

  Future<void> clearImportedSource() async => useNativeSource();

  Future<void> useNativeSource() async {
    final storage = _storage;
    if (storage == null) return;
    await storage.clearImportedSource();
    credentialsSaved = (await storage.readCredentials()) != null;
    _usingPreset = false;
    _baseSchedule = _loadBase(storage);
    schedule = _baseSchedule == null ? null : _withManual(_baseSchedule!);
    error = null;
    notifyListeners();
    await _publishEffective();
  }

  Future<void> moveMeeting(Meeting meeting, int day, int startPeriod) async {
    final storage = _storage;
    final base = _baseSchedule;
    if (storage == null || base == null) throw StateError('当前没有可编辑的课表');
    if (day < 1 || day > 7) throw ArgumentError('星期超出范围');
    final range = ScheduleOverlays.destination(
      base,
      startPeriod,
      meeting.periodCount,
    );
    final oldManual = _manualCourses;
    final oldMoves = _meetingMoves;
    final oldSchedule = schedule;
    final manual = meeting.id.startsWith('manual_');
    if (manual) {
      final id = meeting.id.substring('manual_'.length);
      _manualCourses = _manualCourses
          .map(
            (e) => e.id == id
                ? ManualCourseEntry(
                    id: e.id,
                    name: e.name,
                    teacher: e.teacher,
                    room: e.room,
                    day: day,
                    startPeriod: range.$1,
                    endPeriod: range.$2,
                    weeksText: e.weeksText,
                    weeks: e.weeks,
                    colorIndex: e.colorIndex,
                  )
                : e,
          )
          .toList();
    } else {
      _meetingMoves = [
        ..._meetingMoves.where((m) => m.meetingId != meeting.id),
        MeetingMove(
          meetingId: meeting.id,
          day: day,
          startPeriod: range.$1,
          endPeriod: range.$2,
        ),
      ];
    }
    // Commit effective coordinates synchronously, before the snap animation starts.
    schedule = _withManual(base);
    notifyListeners();
    try {
      if (manual) {
        await storage.saveManualCourses(_manualCourses);
      } else {
        await storage.saveMeetingMoves(_meetingMoves);
      }
    } catch (_) {
      _manualCourses = oldManual;
      _meetingMoves = oldMoves;
      schedule = oldSchedule;
      notifyListeners();
      rethrow;
    }
    unawaited(_publishEffective());
  }

  Future<void> resetMeetingMoves() async {
    final storage = _storage;
    if (storage == null) return;
    await storage.clearMeetingMoves();
    _meetingMoves = [];
    final base = _baseSchedule;
    if (base != null) schedule = _withManual(base);
    notifyListeners();
    await _publishEffective();
  }

  Future<void> addManualCourse(ManualCourseEntry entry) async {
    final storage = _storage;
    if (storage == null) return;
    _manualCourses = [..._manualCourses, entry];
    await storage.saveManualCourses(_manualCourses);
    final base = _baseSchedule;
    if (base != null) schedule = _withManual(base);
    notifyListeners();
    await _publishEffective();
  }

  Future<void> removeManualCourse(String id) async {
    final storage = _storage;
    if (storage == null) return;
    _manualCourses = _manualCourses.where((e) => e.id != id).toList();
    await storage.saveManualCourses(_manualCourses);
    final base = _baseSchedule;
    if (base != null) schedule = _withManual(base);
    notifyListeners();
    await _publishEffective();
  }

  List<ManualCourseEntry> get manualCourses =>
      List.unmodifiable(_manualCourses);

  Schedule _withManual(Schedule base) =>
      ScheduleOverlays.compose(base, _manualCourses, _meetingMoves);

  Schedule? _loadBase(AppStorage storage) {
    if (storage.sourceMode == 'imported') {
      final source = storage.loadImportedSource();
      return source == null ? null : ImportedScheduleService.parse(source);
    }
    return storage.loadSchedule();
  }

  Future<void> _publishEffective() async {
    try {
      if (schedule == null) {
        await WidgetBridge.clear();
      } else {
        await WidgetBridge.update(schedule!, settings);
      }
    } catch (e) {
      debugPrint('widget publication failed: $e');
    }
  }

  Future<void> clearAllCourses() async {
    final storage = _storage;
    if (storage == null) return;
    await storage.clearCourses();
    await storage.clearManualCourses();
    _manualCourses = [];
    _meetingMoves = [];
    _baseSchedule = null;
    schedule = null;
    _usingPreset = false;
    lastSync = null;
    settings = storage.settings.copyWith(lastSync: null);
    await WidgetBridge.clear();
    notifyListeners();
  }

  Future<int> exportAllCalendar() async {
    if (schedule == null) return 0;
    return CalendarExport.shareAll(schedule!, settings.durationMode);
  }

  Future<bool> addNextToGoogle() async {
    if (schedule == null) return false;
    return CalendarExport.addNextToGoogle(schedule!, settings.durationMode);
  }

  Future<bool> addCourseToGoogle(String courseId) async {
    if (schedule == null) return false;
    return CalendarExport.addCourseToGoogle(
      schedule!,
      courseId,
      settings.durationMode,
    );
  }

  Future<void> _loadPresetSchedules() async {
    _usingRemoteTimetable = false;
    final cached = _storage?.remoteTimetableJson;
    if (cached != null) {
      final remote = _parsePresetBundle(cached);
      if (remote != null) {
        _presetSchedules = remote.schedules;
        _presetOptions = remote.options;
        _usingRemoteTimetable = true;
        return;
      }
      debugPrint('cached remote timetable is invalid; using bundled timetable');
    }
    try {
      final text = await rootBundle.loadString(
        'assets/preloaded_schedules.json',
      );
      final bundled = _parsePresetBundle(text);
      if (bundled == null) return;
      _presetSchedules = bundled.schedules;
      _presetOptions = bundled.options;
    } catch (e) {
      debugPrint('preset schedules unavailable: $e');
    }
  }

  _PresetBundle? _parsePresetBundle(String text) {
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return null;
      final entries = decoded['schedules'] ?? decoded['semesters'];
      if (entries is! List || entries.length < 8) return null;
      final list = <Schedule>[];
      final options = <PresetOption>[];
      final variants = <String>{};
      for (final item in entries) {
        if (item is! Map) return null;
        final map = item.cast<String, dynamic>();
        try {
          final raw = RawScrape.fromJson(map);
          final built = ScheduleParser.build(raw);
          final variant = map['variant'];
          final variantMap = variant is Map ? variant : null;
          final classId =
              int.tryParse(variantMap?['classId']?.toString() ?? '') ?? 1;
          final language = variantMap?['language']?.toString() ?? 'en';
          final key = '${built.semester.term}|$classId|$language';
          if (!variants.add(key)) return null;
          list.add(built);
          options.add(
            PresetOption(
              term: built.semester.term,
              classId: classId,
              language: language,
            ),
          );
        } catch (e) {
          debugPrint('preset schedule parse failed: $e');
          return null;
        }
      }
      if (list.length < 8) return null;
      return _PresetBundle(list, options);
    } catch (e) {
      debugPrint('preset bundle parse failed: $e');
      return null;
    }
  }

  Future<void> maybeRefreshRemoteTimetable() async {
    if (!_usingPreset ||
        !settings.autoSync ||
        !hasTimetableManifestUrl ||
        _remoteTimetableSuspended) {
      return;
    }
    final last = _remoteTimetableCheckedAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 10)) {
      return;
    }
    await refreshPresetTimetable(silent: true);
  }

  Future<void> refreshPresetTimetable({bool silent = false}) async {
    final storage = _storage;
    if (storage == null || _updatingTimetable) return;
    final rawUrl = timetableManifestUrl;
    if (rawUrl.isEmpty) {
      if (!silent) {
        error = '尚未配置课表更新地址，当前继续使用内置课表';
        notifyListeners();
      }
      return;
    }
    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      error = '课表更新地址必须是完整的 http(s) 地址';
      notifyListeners();
      return;
    }
    _updatingTimetable = true;
    syncing = true;
    error = null;
    _remoteTimetableSuspended = false;
    await storage.setRemoteTimetableSuspended(false);
    notifyListeners();
    try {
      final result = await TimetableReleaseService.fetch(
        uri,
        knownRevision: _usingRemoteTimetable ? _remoteTimetableRevision : null,
        hasCache: _usingRemoteTimetable && storage.remoteTimetableJson != null,
      );
      final now = DateTime.now();
      if (result.json != null) {
        final bundle = _parsePresetBundle(result.json!);
        if (bundle == null) {
          throw const TimetableReleaseException('下载的课表文件格式不正确，已保留当前课表');
        }
        final previous =
            _presetIndex >= 0 && _presetIndex < _presetOptions.length
            ? _presetOptions[_presetIndex]
            : null;
        await storage.saveRemoteTimetable(
          revision: result.manifest.revision,
          publishedAt: result.manifest.publishedAt,
          json: result.json!,
        );
        _presetSchedules = bundle.schedules;
        _presetOptions = bundle.options;
        _usingRemoteTimetable = true;
        _remoteTimetableRevision = result.manifest.revision;
        _remoteTimetablePublishedAt = result.manifest.publishedAt;
        if (_usingPreset) {
          var nextIndex = previous == null
              ? -1
              : _presetOptions.indexWhere(
                  (option) =>
                      option.term == previous.term &&
                      option.classId == previous.classId &&
                      option.language == previous.language,
                );
          if (nextIndex < 0) nextIndex = _defaultPresetIndex();
          _presetIndex = nextIndex;
          _baseSchedule = _presetSchedules[_presetIndex];
          schedule = _withManual(_baseSchedule!);
          semesterRevision++;
          await _publishEffective();
        }
      }
      _remoteTimetableCheckedAt = now;
      await storage.setRemoteTimetableCheckedAt(now);
    } catch (e) {
      error = _messageFor(e);
    } finally {
      _updatingTimetable = false;
      syncing = false;
      notifyListeners();
    }
  }

  Future<void> restoreBundledTimetable() async {
    final storage = _storage;
    if (storage == null) return;
    await storage.clearRemoteTimetable();
    _remoteTimetableSuspended = true;
    await storage.setRemoteTimetableSuspended(true);
    _remoteTimetableRevision = null;
    _remoteTimetablePublishedAt = null;
    _remoteTimetableCheckedAt = null;
    await _loadPresetSchedules();
    if (_usingPreset && _presetSchedules.isNotEmpty) {
      _presetIndex = _presetIndex.clamp(0, _presetSchedules.length - 1);
      _baseSchedule = _presetSchedules[_presetIndex];
      schedule = _withManual(_baseSchedule!);
      semesterRevision++;
      await _publishEffective();
    }
    error = null;
    notifyListeners();
  }

  int _defaultPresetIndex() {
    final now = DateTime.now();
    for (var i = 0; i < _presetSchedules.length; i++) {
      final semester = _presetSchedules[i].semester;
      if (!now.isBefore(semester.startDate) && !now.isAfter(semester.endDate))
        return i;
    }
    for (var i = 0; i < _presetSchedules.length; i++) {
      if (now.isBefore(_presetSchedules[i].semester.startDate)) return i;
    }
    return _presetSchedules.length - 1;
  }

  Future<void> switchPresetSchedule(int index) async {
    final storage = _storage;
    if (storage == null || index < 0 || index >= _presetSchedules.length)
      return;
    if (_usingPreset && index == _presetIndex && schedule != null) return;
    _presetIndex = index;
    _usingPreset = true;
    _baseSchedule = _presetSchedules[index];
    schedule = _withManual(_baseSchedule!);
    showLogin = false;
    error = null;
    semesterRevision++;
    await storage.setPresetSemesterIndex(index);
    notifyListeners();
    await _publishEffective();
  }

  Future<void> requestPinWidget() async {
    if (!Platform.isAndroid) return;
    await HomeWidget.requestPinWidget(
      androidName: 'ScheduleWidgetProvider',
      qualifiedAndroidName: 'com.hsu.hsu_schedule.ScheduleWidgetProvider',
    );
  }

  Future<void> requestPinNextWidget() async {
    if (!Platform.isAndroid) return;
    await HomeWidget.requestPinWidget(
      androidName: 'NextClassWidgetProvider',
      qualifiedAndroidName: 'com.hsu.hsu_schedule.NextClassWidgetProvider',
    );
  }

  Future<void> requestPinTodayWidget() async {
    if (!Platform.isAndroid) return;
    await HomeWidget.requestPinWidget(
      androidName: 'TodayWidgetProvider',
      qualifiedAndroidName: 'com.hsu.hsu_schedule.TodayWidgetProvider',
    );
  }

  Future<void> requestPinWeekWidget() async {
    if (!Platform.isAndroid) return;
    await HomeWidget.requestPinWidget(
      androidName: 'WeekGridWidgetProvider',
      qualifiedAndroidName: 'com.hsu.hsu_schedule.WeekGridWidgetProvider',
    );
  }

  Future<void> requestPinTwoDayWidget() async {
    if (!Platform.isAndroid) return;
    await HomeWidget.requestPinWidget(
      androidName: 'TwoDayWidgetProvider',
      qualifiedAndroidName: 'com.hsu.hsu_schedule.TwoDayWidgetProvider',
    );
  }

  void _startDesktopTimer() {
    _desktopTimer?.cancel();
    _desktopTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!settings.autoSync || _syncing) return;
      final target = _targetToday();
      if (DateTime.now().isBefore(target)) return;
      if (!_needsTodaySync) return;
      unawaited(sync(silent: true));
    });
  }

  DateTime _targetToday() {
    final parts = settings.refreshTime.split(':');
    final hour = int.tryParse(parts.isNotEmpty ? parts[0] : '') ?? 7;
    final minute = int.tryParse(parts.length > 1 ? parts[1] : '') ?? 30;
    final now = DateTime.now();
    return DateTime(
      now.year,
      now.month,
      now.day,
      hour.clamp(0, 23),
      minute.clamp(0, 59),
    );
  }

  @override
  void dispose() {
    _desktopTimer?.cancel();
    super.dispose();
  }

  static String _messageFor(Object e) {
    final text = e.toString();
    if (text.startsWith('Exception: ')) return text.substring(11);
    return text;
  }
}

class _PresetBundle {
  final List<Schedule> schedules;
  final List<PresetOption> options;
  const _PresetBundle(this.schedules, this.options);
}
