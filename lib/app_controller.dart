import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';

import 'app_meta.dart';
import 'calendar_export.dart';
import 'generic_html_parser.dart';
import 'imported_schedule_service.dart';
import 'imported_source.dart';
import 'manual_course.dart';
import 'models.dart';
import 'parser.dart';
import 'schedule_overlays.dart';
import 'storage.dart';
import 'sync_service.dart';
import 'timetable_catalog.dart';
import 'timetable_release_service.dart';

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

  TimetableCatalog _catalog = const TimetableCatalog(
    schoolId: 'gxtu',
    schoolName: '广西工业学院',
    grades: [],
    terms: [
      TimetableTerm(id: 1, name: '上学期'),
      TimetableTerm(id: 2, name: '下学期'),
    ],
    colleges: [],
  );
  final Map<String, Schedule> _bundledSchedules = {};
  TimetableVariant? _selection;
  StoredTimetableVersion? _activeRemoteVersion;
  String? _activeRevision;
  bool _usingRemoteForSelection = false;
  List<StoredTimetableVersion> _currentVersions = [];
  DateTime? _timetableCheckedAt;
  String? _timetableNotice;
  bool _updatingTimetable = false;
  bool _usingPreset = false;
  int semesterRevision = 0;

  Timer? _desktopTimer;
  bool _syncing = false;

  AppStorage get storage => _storage!;

  Future<void> initialize() async {
    _storage = await AppStorage.create();
    settings = _storage!.settings;
    lastSync = settings.lastSync;
    _timetableCheckedAt = _storage!.timetableCheckedAt;
    compactMode = _storage!.compactWidget;
    credentialsSaved = (await _storage!.readCredentials()) != null;
    _manualCourses = _storage!.loadManualCourses();
    _meetingMoves = _storage!.loadMeetingMoves();
    await _loadCatalogAndBundled();
    _loadStoredSelection();

    final imported = _storage!.loadImportedSource();
    if (_storage!.sourceMode == 'imported' && imported != null) {
      _usingPreset = false;
      _baseSchedule = ImportedScheduleService.parse(imported);
      schedule = _baseSchedule == null ? null : _withManual(_baseSchedule!);
    } else if (_selection != null) {
      _usingPreset = true;
      _loadSelectionSchedule();
    } else {
      _usingPreset = false;
      _baseSchedule = _storage!.loadSchedule();
      schedule = _baseSchedule == null ? null : _withManual(_baseSchedule!);
    }
    if (schedule != null) {
      try {
        await WidgetBridge.update(schedule!, settings);
      } catch (e) {
        debugPrint('widget init update failed: $e');
      }
    }
    showLogin = false;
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

  // ---------------------------------------------------------------------
  // Timetable catalog, selection and version cache.
  // ---------------------------------------------------------------------

  TimetableCatalog get catalog => _catalog;

  TimetableVariant? get selection => _selection;

  bool get needsTimetableSelection =>
      _selection == null && schedule == null && !_usingPreset;

  bool get usingPresetSemesters => _usingPreset && _selection != null;

  bool get usingRemoteTimetable =>
      _usingPreset && _usingRemoteForSelection && _activeRevision != null;

  String? get remoteTimetableRevision =>
      usingRemoteTimetable ? _activeRevision : null;

  DateTime? get remoteTimetablePublishedAt =>
      usingRemoteTimetable ? _activeRemoteVersion?.publishedAt : null;

  DateTime? get remoteTimetableCheckedAt => _timetableCheckedAt;

  bool get remoteTimetableSuspended => false;

  String? get timetableNotice => _timetableNotice;

  String get timetableManifestUrl {
    final custom = settings.timetableManifestUrl.trim();
    if (custom.isNotEmpty) return custom;
    if (AppMeta.defaultTimetableManifestUrl.trim().isNotEmpty) {
      return AppMeta.defaultTimetableManifestUrl.trim();
    }
    return AppMeta.defaultTimetableManifestUrls.first;
  }

  /// The fixed publish address plus mirrors. A custom URL takes precedence.
  List<Uri> get timetableManifestUris {
    final custom = settings.timetableManifestUrl.trim();
    final raw = custom.isNotEmpty
        ? <String>[custom]
        : AppMeta.defaultTimetableManifestUrls;
    final minute = DateTime.now().millisecondsSinceEpoch ~/ 60000;
    final result = <Uri>[];
    for (final text in raw) {
      final uri = Uri.tryParse(text);
      if (uri == null ||
          (uri.scheme != 'https' && uri.scheme != 'http') ||
          uri.host.isEmpty) {
        continue;
      }
      result.add(
        uri.replace(
          queryParameters: {...uri.queryParameters, 't': '$minute'},
        ),
      );
    }
    return result;
  }

  bool get hasTimetableManifestUrl =>
      timetableManifestUrl.isNotEmpty && timetableManifestUris.isNotEmpty;

  bool get hasPresetSemesters =>
      _selection != null && availableTerms.length > 1;

  List<int> get availableTerms =>
      _catalog.major(_selection?.collegeId ?? '', _selection?.majorId ?? '')
          ?.terms ??
      const [1, 2];

  String termName(int id) =>
      _catalog.term(id)?.name ?? (id == 1 ? '上学期' : '下学期');

  String get currentProfileLabel {
    final selected = _selection;
    if (selected == null) return '未选择';
    final college = _catalog.college(selected.collegeId);
    final major = _catalog.major(selected.collegeId, selected.majorId);
    final language = major?.language(selected.language)?.name ?? selected.language;
    final className =
        major?.timetableClass(selected.classId)?.name ?? selected.classId;
    final parts = <String>[
      if (college != null) college.name,
      if (major != null) major.name,
      '${selected.grade}级',
      language,
      if (major != null && major.classes.length > 1) className,
    ];
    return parts.join(' · ');
  }

  String get currentSelectionLabel {
    final selected = _selection;
    if (selected == null) return '未选择';
    return '$currentProfileLabel · ${termName(selected.term)}';
  }

  String get currentPresetLabel => currentSelectionLabel;

  String? get activeTimetableRevision => _usingPreset ? _activeRevision : null;

  String? get latestRemoteRevision =>
      _currentVersions.isEmpty ? null : _currentVersions.last.revision;

  List<StoredTimetableVersion> get currentRemoteVersions =>
      List.unmodifiable(_currentVersions);

  bool get currentSelectionPinned =>
      _selection != null && (_storage?.pinnedVersion(_selection!.key) ?? false);

  bool get timetableUpdating => _updatingTimetable;

  Future<void> selectTimetableProfile({
    required String collegeId,
    required String majorId,
    required String grade,
    required String language,
    required String classId,
    int? term,
  }) async {
    final storage = _storage;
    if (storage == null) return;
    final major = _catalog.major(collegeId, majorId);
    if (major == null) throw StateError('学院/专业不存在');
    if (!major.grades.contains(grade)) throw StateError('该专业没有这个年级');
    if (major.language(language) == null) throw StateError('该专业没有这个语种');
    if (major.timetableClass(classId) == null) throw StateError('该专业没有这个班级');
    final chosenTerm = term ?? _defaultTerm(major);
    if (!major.terms.contains(chosenTerm)) throw StateError('该专业没有这个学期');
    final next = TimetableVariant(
      collegeId: collegeId,
      majorId: majorId,
      grade: grade,
      language: language,
      classId: classId,
      term: chosenTerm,
    );
    _selection = next;
    _usingPreset = true;
    await storage.setTimetableSelectionJson(jsonEncode(next.toJson()));
    await storage.clearImportedSource();
    _loadSelectionSchedule();
    error = null;
    _timetableNotice = null;
    semesterRevision++;
    notifyListeners();
    await _publishEffective();
    if (settings.autoSync) {
      unawaited(refreshPresetTimetable(silent: true));
    }
  }

  Future<void> switchTerm(int term) async {
    final storage = _storage;
    final selected = _selection;
    if (storage == null || selected == null) return;
    final major = _catalog.major(selected.collegeId, selected.majorId);
    if (major == null || !major.terms.contains(term)) return;
    final next = selected.copyWith(term: term);
    if (next == selected) return;
    _selection = next;
    _usingPreset = true;
    await storage.setTimetableSelectionJson(jsonEncode(next.toJson()));
    _loadSelectionSchedule();
    error = null;
    semesterRevision++;
    notifyListeners();
    await _publishEffective();
    if (settings.autoSync) {
      unawaited(refreshPresetTimetable(silent: true));
    }
  }

  Future<void> activateTimetableVersion(String revision) async {
    final storage = _storage;
    final selected = _selection;
    if (storage == null || selected == null) return;
    final key = selected.key;
    if (revision != 'bundled' &&
        !_currentVersions.any((v) => v.revision == revision)) {
      return;
    }
    await storage.setActiveVersion(key, revision);
    final latest = latestRemoteRevision;
    final pinned = revision == 'bundled' || revision != latest;
    await storage.setPinnedVersion(key, pinned);
    _loadSelectionSchedule();
    error = null;
    _timetableNotice = null;
    notifyListeners();
    await _publishEffective();
  }

  Future<void> restoreBundledTimetable() => activateTimetableVersion('bundled');

  Future<void> deleteTimetableVersion(String revision) async {
    final storage = _storage;
    final selected = _selection;
    if (storage == null || selected == null || revision == 'bundled') return;
    final key = selected.key;
    await storage.removeTimetableVersion(key, revision);
    if (storage.activeVersion(key) == revision) {
      await storage.setActiveVersion(key, 'bundled');
      await storage.setPinnedVersion(key, true);
    }
    _currentVersions = storage.loadTimetableVersions(key);
    _loadSelectionSchedule();
    error = null;
    _timetableNotice = null;
    notifyListeners();
    await _publishEffective();
  }

  Future<void> _loadCatalogAndBundled() async {
    _bundledSchedules.clear();
    try {
      final text = await rootBundle.loadString(
        'assets/preloaded_schedules.json',
      );
      final decoded = jsonDecode(text);
      if (decoded is! Map) return;
      final map = decoded.cast<String, dynamic>();
      final rawCatalog = map['catalog'];
      if (rawCatalog is Map) {
        _catalog = TimetableCatalog.fromJson(
          rawCatalog.cast<String, dynamic>(),
        );
      }
      final entries = map['schedules'];
      if (entries is List) {
        for (final item in entries) {
          if (item is! Map) continue;
          final scheduleMap = item.cast<String, dynamic>();
          final variantMap = scheduleMap['variant'];
          if (variantMap is! Map) continue;
          final variant = TimetableVariant.fromJson(
            variantMap.cast<String, dynamic>(),
          );
          try {
            final raw = RawScrape.fromJson(scheduleMap);
            _bundledSchedules[variant.key] = ScheduleParser.build(raw);
          } catch (e) {
            debugPrint('bundled schedule parse failed: $e');
          }
        }
      }
    } catch (e) {
      debugPrint('preset schedules unavailable: $e');
    }
    final cached = _storage?.timetableCatalogJson;
    if (cached != null && cached.isNotEmpty) {
      try {
        final decoded = jsonDecode(cached);
        if (decoded is Map) {
          final remote = TimetableCatalog.fromJson(
            decoded.cast<String, dynamic>(),
          );
          if (remote.colleges.isNotEmpty) _catalog = remote;
        }
      } catch (e) {
        debugPrint('cached timetable catalog is invalid: $e');
      }
    }
  }

  void _loadStoredSelection() {
    final storage = _storage;
    if (storage == null) return;
    final text = storage.timetableSelectionJson;
    if (text != null && text.isNotEmpty) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) {
          final stored = TimetableVariant.fromJson(
            decoded.cast<String, dynamic>(),
          );
          if (_catalog.hasVariant(stored)) {
            _selection = stored;
            return;
          }
        }
      } catch (e) {
        debugPrint('stored timetable selection is invalid: $e');
      }
      unawaited(storage.clearTimetableSelection());
    }
    // Upgrade the old 8-combo mechanical preset index.
    final legacy = storage.presetSemesterIndex;
    if (legacy >= 0) {
      final term = legacy < 4 ? 1 : 2;
      final within = legacy % 4;
      final classId = within < 2 ? '1' : '2';
      final language = within % 2 == 0 ? 'en' : 'jp';
      final variant = TimetableVariant(
        collegeId: 'mech',
        majorId: 'mechanical-engineering',
        grade: '2026',
        language: language,
        classId: classId,
        term: term,
      );
      if (_catalog.hasVariant(variant)) {
        _selection = variant;
        unawaited(storage.setTimetableSelectionJson(jsonEncode(variant.toJson())));
      }
    }
  }

  void _loadSelectionSchedule() {
    final storage = _storage;
    final selected = _selection;
    if (storage == null) return;
    if (selected == null) {
      _currentVersions = const [];
      _activeRevision = null;
      _activeRemoteVersion = null;
      _usingRemoteForSelection = false;
      _setBaseSchedule(null);
      return;
    }
    final key = selected.key;
    _currentVersions = storage.loadTimetableVersions(key);
    final active = storage.activeVersion(key);
    if (active != null && active != 'bundled') {
      for (final version in _currentVersions) {
        if (version.revision != active) continue;
        final parsed = _parseStoredVersion(version, selected);
        if (parsed != null) {
          _activeRevision = version.revision;
          _activeRemoteVersion = version;
          _usingRemoteForSelection = true;
          _setBaseSchedule(parsed);
          return;
        }
      }
    }
    if (_bundledSchedules.containsKey(key)) {
      _activeRevision = 'bundled';
      _activeRemoteVersion = null;
      _usingRemoteForSelection = false;
      _setBaseSchedule(_bundledSchedules[key]);
      return;
    }
    if (_currentVersions.isNotEmpty) {
      final version = _currentVersions.last;
      final parsed = _parseStoredVersion(version, selected);
      if (parsed != null) {
        _activeRevision = version.revision;
        _activeRemoteVersion = version;
        _usingRemoteForSelection = true;
        _setBaseSchedule(parsed);
        return;
      }
    }
    _activeRevision = null;
    _activeRemoteVersion = null;
    _usingRemoteForSelection = false;
    _setBaseSchedule(null);
  }

  Schedule? _parseStoredVersion(
    StoredTimetableVersion version,
    TimetableVariant variant,
  ) {
    try {
      final raw = parseTimetableEntryJson(version.dataJson, variant);
      return ScheduleParser.build(raw);
    } catch (e) {
      debugPrint('stored timetable version parse failed: $e');
      return null;
    }
  }

  int _defaultTerm(MajorChoice major) {
    if (major.terms.length == 1) return major.terms.first;
    final now = DateTime.now();
    final lowerStart = DateTime(2027, 2, 22);
    if (now.isBefore(lowerStart) && major.terms.contains(1)) return 1;
    if (major.terms.contains(2)) return 2;
    return major.terms.first;
  }

  Future<void> maybeRefreshRemoteTimetable() async {
    if (!_usingPreset ||
        _selection == null ||
        !settings.autoSync ||
        !hasTimetableManifestUrl) {
      return;
    }
    final last = _timetableCheckedAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(minutes: 10)) {
      return;
    }
    await refreshPresetTimetable(silent: true);
  }

  Future<void> refreshPresetTimetable({bool silent = false}) async {
    final storage = _storage;
    if (storage == null || _updatingTimetable) return;
    final selected = _selection;
    if (selected == null) {
      if (!silent) {
        error = '请先选择学院/专业后再检查课表更新';
        notifyListeners();
      }
      return;
    }
    final manifestUris = timetableManifestUris;
    if (manifestUris.isEmpty) {
      if (!silent) {
        error = '尚未配置课表更新地址，当前继续使用内置课表';
        notifyListeners();
      }
      return;
    }
    _updatingTimetable = true;
    syncing = true;
    error = null;
    _timetableNotice = null;
    notifyListeners();
    try {
      final result = await TimetableReleaseService.fetchManifest(manifestUris);
      final manifest = result.manifest;
      if (!manifest.catalog.hasVariant(selected)) {
        throw const TimetableReleaseException('最新学院/专业配置不包含当前组合，已保留当前课表');
      }
      final catalogChanged =
          jsonEncode(manifest.catalog.toJson()) !=
          jsonEncode(_catalog.toJson());
      _catalog = manifest.catalog;
      if (catalogChanged) {
        await storage.setTimetableCatalogJson(
          jsonEncode(manifest.catalog.toJson()),
        );
      }
      final entry = manifest.entryFor(selected);
      if (entry != null) {
        final key = selected.key;
        var versions = storage.loadTimetableVersions(key);
        var stored = versions
            .where((version) => version.revision == manifest.revision)
            .firstOrNull;
        if (stored == null) {
          final json = await TimetableReleaseService.fetchEntry(entry);
          try {
            final raw = parseTimetableEntryJson(json, selected);
            ScheduleParser.build(raw);
          } catch (_) {
            throw const TimetableReleaseException('下载的课表文件格式不正确，已保留当前课表');
          }
          stored = StoredTimetableVersion(
            revision: manifest.revision,
            publishedAt: manifest.publishedAt,
            sha256: entry.sha256,
            notes: manifest.notes,
            dataJson: json,
          );
          versions = [...versions, stored]
            ..sort((a, b) => a.publishedAt.compareTo(b.publishedAt));
          await storage.saveTimetableVersions(key, versions);
        }
        final pinned = storage.pinnedVersion(key);
        if (!pinned) {
          await storage.setActiveVersion(key, manifest.revision);
        }
        _currentVersions = versions;
        final previousRevision = _activeRevision;
        _loadSelectionSchedule();
        if (!pinned && previousRevision != _activeRevision) {
          semesterRevision++;
        }
        if (pinned && _activeRevision != manifest.revision) {
          _timetableNotice =
              '已下载新版本 ${manifest.revision}；当前版本已固定，可在“课表版本”里切换';
        }
        await _publishEffective();
      } else {
        _currentVersions = storage.loadTimetableVersions(selected.key);
        _timetableNotice = '该学院/专业/语言组合暂无在线课表，继续使用内置课表';
        _loadSelectionSchedule();
      }
      _timetableCheckedAt = DateTime.now();
      await storage.setTimetableCheckedAt(_timetableCheckedAt!);
    } catch (e) {
      error = _messageFor(e);
    } finally {
      _updatingTimetable = false;
      syncing = false;
      notifyListeners();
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
      _setBaseSchedule(next);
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
    _timetableCheckedAt = storage.timetableCheckedAt;
    _manualCourses = storage.loadManualCourses();
    _meetingMoves = storage.loadMeetingMoves();
    final imported = storage.loadImportedSource();
    if (storage.sourceMode == 'imported' && imported != null) {
      _usingPreset = false;
      _baseSchedule = ImportedScheduleService.parse(imported);
      schedule = _baseSchedule == null ? null : _withManual(_baseSchedule!);
    } else if (_selection != null) {
      _usingPreset = true;
      _loadSelectionSchedule();
    } else {
      _usingPreset = false;
      _baseSchedule = _loadBase(storage);
      schedule = _baseSchedule == null ? null : _withManual(_baseSchedule!);
    }
    notifyListeners();
    unawaited(maybeRefreshRemoteTimetable());
  }

  bool get usingImportedSource => _storage?.sourceMode == 'imported';

  ImportedSource? get currentImportedSource => _storage?.loadImportedSource();

  Future<void> applyImportedSource(ImportedSource source) async {
    final storage = _storage;
    if (storage == null) return;
    final host = Uri.tryParse(source.url)?.host ?? '';
    if (host.contains('hsu.edu.cn')) {
      throw const ImportException('请使用应用内的课表选择，不要从未适配网页导入。');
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
    _setBaseSchedule(parsed);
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
    if (_selection != null) {
      _usingPreset = true;
      _loadSelectionSchedule();
    } else {
      _usingPreset = false;
      _setBaseSchedule(_loadBase(storage));
    }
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

  void _setBaseSchedule(Schedule? base) {
    _baseSchedule = base;
    schedule = base == null ? null : _withManual(base);
  }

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
    await storage.clearTimetableSelection();
    await storage.clearTimetableSelectionState();
    _manualCourses = [];
    _meetingMoves = [];
    _selection = null;
    _currentVersions = const [];
    _activeRevision = null;
    _activeRemoteVersion = null;
    _usingRemoteForSelection = false;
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
