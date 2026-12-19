class AppMeta {
  static const name = '广西工业学院课表';

  /// Version and build come from the installed package at runtime.
  ///
  /// These used to be compile-time constants, which meant the About page and
  /// the update check reported whatever was hard-coded here no matter what the
  /// user had installed: a 3.1.5 build still said 3.1.4 and kept offering
  /// itself as an update forever. [applyPackageInfo] fills them in during
  /// bootstrap; the fallbacks only cover a package_info failure.
  static String version = '1.0.1';
  static int build = 65;
  static const displayVersion = '正式版 V1.0.1';

  static void applyPackageInfo({
    required String version,
    required String buildNumber,
  }) {
    if (version.trim().isNotEmpty) AppMeta.version = version.trim();
    final parsed = int.tryParse(buildNumber.trim());
    if (parsed != null && parsed > 0) AppMeta.build = parsed;
  }

  static const owner = 'ldkfnlnflsldgsdgg';
  static const repo = 'gxtu-course-table';
  static const originalOwner = 'chengxixian';
  static const originalRepo = 'course-table';
  static const originalUrl =
      'https://github.com/$originalOwner/$originalRepo';
  static const licenseName = 'GNU General Public License v3.0';

  /// Fixed public release locations. The app reads the small manifest from
  /// here and downloads only the selected combination, so adding a new
  /// timetable release does not require rebuilding the APK.
  static const defaultTimetableManifestUrl = String.fromEnvironment(
    'TIMETABLE_MANIFEST_URL',
  );
  static const defaultTimetableManifestUrls = <String>[
    'https://raw.githubusercontent.com/ldkfnlnflsldgsdgg/gxtu-course-table/main/timetable/manifest.json',
    'https://api.github.com/repos/ldkfnlnflsldgsdgg/gxtu-course-table/contents/timetable/manifest.json?ref=main',
    'https://cdn.jsdelivr.net/gh/ldkfnlnflsldgsdgg/gxtu-course-table@main/timetable/manifest.json',
    'https://fastly.jsdelivr.net/gh/ldkfnlnflsldgsdgg/gxtu-course-table@main/timetable/manifest.json',
    'https://ghproxy.net/https://raw.githubusercontent.com/ldkfnlnflsldgsdgg/gxtu-course-table/main/timetable/manifest.json',
  ];
  static const githubUrl = 'https://github.com/$owner/$repo';
  static const flowUploadUrl = String.fromEnvironment(
    'FLOW_UPLOAD_URL',
    defaultValue: 'https://course-table-flow.pages.dev/',
  ); // 配置中转接口后，App 可一键上传导入流程
  static const aiParseUrl = 'https://course-table-flow.pages.dev/ai-parse';
  static const aiNavUrl = 'https://course-table-flow.pages.dev/ai-nav';
  static const versionApiUrl =
      'https://api.github.com/repos/$owner/$repo/releases/latest';
  static const releasesUrl = '$githubUrl/releases';

  /// Time-based cache buster. The old `?b=<build>` was a design flaw: the
  /// build number only changes *after* an update, so every check from an
  /// installed app hit the same CDN URL — and jsdelivr kept serving a stale
  /// snapshot of it (a 3.1.6 app was told 3.1.5 was the latest, forever).
  /// A minute-granularity timestamp forces a fresh fetch while keeping the
  /// cache effective within the minute.
  static String get _buster =>
      '?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}';

  static String get versionUrl =>
      'https://cdn.jsdelivr.net/gh/$owner/$repo@main/version.json$_buster';
  static String get versionUrlFallback =>
      'https://raw.githubusercontent.com/$owner/$repo/main/version.json$_buster';
  static String get versionUrlMirror =>
      'https://ghproxy.net/https://raw.githubusercontent.com/$owner/$repo/main/version.json$_buster';
  static String get versionUrlFastly =>
      'https://fastly.jsdelivr.net/gh/$owner/$repo@main/version.json$_buster';
  static String get versionUrlGcore =>
      'https://gcore.jsdelivr.net/gh/$owner/$repo@main/version.json$_buster';
}
