import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'credential_vault.dart';
import 'imported_source.dart';
import 'models.dart';
import 'manual_course.dart';
import 'parser.dart';
import 'timetable_catalog.dart';

class AppStorage {
  static const _rawKey = 'raw_scrape';

  final SharedPreferences prefs;
  AppStorage(this.prefs);

  static Future<AppStorage> create() async {
    final prefs = await SharedPreferences.getInstance();
    return AppStorage(prefs);
  }

  Schedule? loadSchedule() {
    final rawText = prefs.getString(_rawKey);
    try {
      RawScrape raw;
      if (rawText != null && rawText.isNotEmpty) {
        raw = RawScrape.fromJson(
          (jsonDecode(rawText) as Map).cast<String, dynamic>(),
        );
      } else {
        return null;
      }
      return ScheduleParser.build(raw);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveRaw(RawScrape raw) async {
    await prefs.setString(_rawKey, jsonEncode(raw.toJson()));
    await prefs.setString('last_sync', raw.scrapedAt.toIso8601String());
  }

  ImportedSource? loadImportedSource() {
    final text = prefs.getString('imported_source');
    if (text == null || text.isEmpty) return null;
    try {
      return ImportedSource.fromJson(
        (jsonDecode(text) as Map).cast<String, dynamic>(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveImportedSource(ImportedSource source) async {
    await prefs.setString('imported_source', source.encode());
    await prefs.setString('source_mode', 'imported');
    await prefs.setString('last_sync', DateTime.now().toIso8601String());
  }

  String get sourceMode => prefs.getString('source_mode') ?? 'native';

  Future<void> setSourceMode(String mode) async =>
      prefs.setString('source_mode', mode);

  Future<void> clearImportedSource() async {
    await prefs.remove('imported_source');
    await prefs.remove('source_mode');
  }

  Future<void> clearCourses() async {
    await prefs.remove(_rawKey);
    await prefs.remove('imported_source');
    await prefs.remove('source_mode');
    await prefs.remove('last_sync');
    await prefs.remove('meeting_moves');
  }

  List<ManualCourseEntry> loadManualCourses() {
    final text = prefs.getString('manual_courses');
    if (text == null || text.isEmpty) return [];
    try {
      final list = jsonDecode(text);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((m) => ManualCourseEntry.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveManualCourses(List<ManualCourseEntry> courses) async {
    await prefs.setString(
      'manual_courses',
      jsonEncode(courses.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearManualCourses() async => prefs.remove('manual_courses');

  Future<void> clearMeetingMoves() async => prefs.remove('meeting_moves');

  List<MeetingMove> loadMeetingMoves() {
    final text = prefs.getString('meeting_moves');
    if (text == null || text.isEmpty) return [];
    try {
      final list = jsonDecode(text);
      if (list is! List) return [];
      return list
          .whereType<Map>()
          .map((m) => MeetingMove.fromJson(m.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMeetingMoves(List<MeetingMove> moves) async {
    await prefs.setString(
      'meeting_moves',
      jsonEncode(moves.map((e) => e.toJson()).toList()),
    );
  }

  DateTime? get lastSync {
    final text = prefs.getString('last_sync');
    return text == null ? null : DateTime.tryParse(text);
  }

  AppSettings get settings => AppSettings(
    autoSync: prefs.getBool('auto_sync') ?? true,
    refreshTime: prefs.getString('refresh_time') ?? '07:30',
    theme: prefs.getString('theme') ?? 'system',
    palette: prefs.getString('palette') ?? 'system',
    fontStyle: prefs.getString('font_style') ?? 'fangsoong',
    iconStyle: prefs.getString('icon_style') ?? 'material',
    durationMode: prefs.getString('duration_mode') ?? '45',
    strongAi: prefs.getBool('strong_ai') ?? false,
    lastSync: lastSync,
    username: prefs.getString('username') ?? '',
    timetableManifestUrl: prefs.getString('timetable_manifest_url') ?? '',
  );

  Future<AppSettings> saveSettings(AppSettings settings) async {
    await prefs.setBool('auto_sync', settings.autoSync);
    await prefs.setString('refresh_time', settings.refreshTime);
    await prefs.setString('theme', settings.theme);
    await prefs.setString('palette', settings.palette);
    await prefs.setString('font_style', settings.fontStyle);
    await prefs.setString('icon_style', settings.iconStyle);
    await prefs.setString('duration_mode', settings.durationMode);
    await prefs.setBool('strong_ai', settings.strongAi);
    await prefs.setString('username', settings.username);
    await prefs.setString(
      'timetable_manifest_url',
      settings.timetableManifestUrl,
    );
    if (settings.lastSync != null) {
      await prefs.setString('last_sync', settings.lastSync!.toIso8601String());
    }
    return settings;
  }

  Future<Credentials?> readCredentials() async {
    return CredentialVault.read();
  }

  Future<void> writeCredentials(Credentials credentials) async {
    await CredentialVault.write(credentials);
    await prefs.setString('username', credentials.username);
  }

  Future<void> clearCredentials() async {
    await CredentialVault.clear();
    await prefs.remove('username');
  }

  bool get loginDismissed => prefs.getBool('login_dismissed') ?? false;
  Future<void> setLoginDismissed(bool value) async =>
      prefs.setBool('login_dismissed', value);

  bool get compactWidget => prefs.getBool('compact_widget') ?? false;
  Future<void> setCompactWidget(bool value) async =>
      prefs.setBool('compact_widget', value);

  int get presetSemesterIndex => prefs.getInt('preset_semester_index') ?? -1;
  Future<void> setPresetSemesterIndex(int index) async =>
      prefs.setInt('preset_semester_index', index);

  String? get remoteTimetableJson {
    final text = prefs.getString('remote_timetable_json');
    return text == null || text.isEmpty ? null : text;
  }

  String? get remoteTimetableRevision =>
      prefs.getString('remote_timetable_revision');

  DateTime? get remoteTimetablePublishedAt {
    final text = prefs.getString('remote_timetable_published_at');
    return text == null ? null : DateTime.tryParse(text);
  }

  DateTime? get remoteTimetableCheckedAt {
    final text = prefs.getString('remote_timetable_checked_at');
    return text == null ? null : DateTime.tryParse(text);
  }

  bool get remoteTimetableSuspended =>
      prefs.getBool('remote_timetable_suspended') ?? false;

  Future<void> setRemoteTimetableSuspended(bool value) async =>
      prefs.setBool('remote_timetable_suspended', value);

  Future<void> saveRemoteTimetable({
    required String revision,
    required DateTime publishedAt,
    required String json,
  }) async {
    await prefs.setString('remote_timetable_json', json);
    await prefs.setString('remote_timetable_revision', revision);
    await prefs.setString(
      'remote_timetable_published_at',
      publishedAt.toIso8601String(),
    );
  }

  Future<void> setRemoteTimetableCheckedAt(DateTime checkedAt) async => prefs
      .setString('remote_timetable_checked_at', checkedAt.toIso8601String());

  Future<void> clearRemoteTimetable() async {
    await prefs.remove('remote_timetable_json');
    await prefs.remove('remote_timetable_revision');
    await prefs.remove('remote_timetable_published_at');
    await prefs.remove('remote_timetable_checked_at');
  }

  // ---------------------------------------------------------------------
  // v2 timetable catalog / per-combination version cache.
  // ---------------------------------------------------------------------

  static const _ttSelectionKey = 'tt_v2_selection';
  static const _ttCatalogKey = 'tt_v2_catalog';
  static const _ttCheckedAtKey = 'tt_v2_checked_at';
  static const _ttManifestRevisionKey = 'tt_v2_manifest_revision';
  static const _ttSuspendedKey = 'tt_v2_suspended';
  static const _ttActivePrefix = 'tt_v2_active_';
  static const _ttPinnedPrefix = 'tt_v2_pinned_';
  static const _ttVersionsPrefix = 'tt_v2_versions_';

  String? get timetableSelectionJson => prefs.getString(_ttSelectionKey);

  Future<void> setTimetableSelectionJson(String json) async =>
      prefs.setString(_ttSelectionKey, json);

  Future<void> clearTimetableSelection() async =>
      prefs.remove(_ttSelectionKey);

  String? get timetableCatalogJson => prefs.getString(_ttCatalogKey);

  Future<void> setTimetableCatalogJson(String json) async =>
      prefs.setString(_ttCatalogKey, json);

  DateTime? get timetableCheckedAt {
    final text = prefs.getString(_ttCheckedAtKey);
    return text == null ? null : DateTime.tryParse(text);
  }

  Future<void> setTimetableCheckedAt(DateTime value) async =>
      prefs.setString(_ttCheckedAtKey, value.toIso8601String());

  String? get timetableManifestRevision =>
      prefs.getString(_ttManifestRevisionKey);

  Future<void> setTimetableManifestRevision(String value) async =>
      prefs.setString(_ttManifestRevisionKey, value);

  bool get timetableSuspended => prefs.getBool(_ttSuspendedKey) ?? false;

  Future<void> setTimetableSuspended(bool value) async =>
      prefs.setBool(_ttSuspendedKey, value);

  String? activeVersion(String comboKey) =>
      prefs.getString('$_ttActivePrefix$comboKey');

  Future<void> setActiveVersion(String comboKey, String revision) async =>
      prefs.setString('$_ttActivePrefix$comboKey', revision);

  bool pinnedVersion(String comboKey) =>
      prefs.getBool('$_ttPinnedPrefix$comboKey') ?? false;

  Future<void> setPinnedVersion(String comboKey, bool value) async =>
      prefs.setBool('$_ttPinnedPrefix$comboKey', value);

  List<StoredTimetableVersion> loadTimetableVersions(String comboKey) {
    final text = prefs.getString('$_ttVersionsPrefix$comboKey');
    if (text == null || text.isEmpty) return const [];
    try {
      final list = jsonDecode(text);
      if (list is! List) return const [];
      return list
          .whereType<Map>()
          .map(
            (m) => StoredTimetableVersion.fromJson(
              m.cast<String, dynamic>(),
            ),
          )
          .where((v) => v.revision.isNotEmpty && v.dataJson.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveTimetableVersions(
    String comboKey,
    List<StoredTimetableVersion> versions,
  ) async {
    await prefs.setString(
      '$_ttVersionsPrefix$comboKey',
      jsonEncode(versions.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> removeTimetableVersion(String comboKey, String revision) async {
    final versions = loadTimetableVersions(comboKey)
        .where((v) => v.revision != revision)
        .toList();
    await saveTimetableVersions(comboKey, versions);
  }

  Future<void> clearTimetableSelectionState() async {
    await prefs.remove(_ttSelectionKey);
    await prefs.remove(_ttCheckedAtKey);
    await prefs.remove(_ttManifestRevisionKey);
  }
}
