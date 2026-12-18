import 'models.dart';

class TimetableLanguage {
  final String id;
  final String name;
  const TimetableLanguage({required this.id, required this.name});

  factory TimetableLanguage.fromJson(Map<String, dynamic> json) =>
      TimetableLanguage(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class TimetableClass {
  final String id;
  final String name;
  const TimetableClass({required this.id, required this.name});

  factory TimetableClass.fromJson(Map<String, dynamic> json) => TimetableClass(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class TimetableTerm {
  final int id;
  final String name;
  const TimetableTerm({required this.id, required this.name});

  factory TimetableTerm.fromJson(Map<String, dynamic> json) => TimetableTerm(
    id: int.tryParse(json['id']?.toString() ?? '') ?? 0,
    name: json['name']?.toString() ?? '',
  );

  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class MajorChoice {
  final String id;
  final String name;
  final List<String> exportNames;
  final List<TimetableLanguage> languages;
  final List<TimetableClass> classes;
  final List<String> grades;
  final List<int> terms;

  const MajorChoice({
    required this.id,
    required this.name,
    this.exportNames = const [],
    required this.languages,
    required this.classes,
    required this.grades,
    required this.terms,
  });

  factory MajorChoice.fromJson(Map<String, dynamic> json) {
    final languages = (json['languages'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => TimetableLanguage.fromJson(e.cast<String, dynamic>()))
        .where((e) => e.id.isNotEmpty)
        .toList(growable: false);
    final classes = (json['classes'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => TimetableClass.fromJson(e.cast<String, dynamic>()))
        .where((e) => e.id.isNotEmpty)
        .toList(growable: false);
    final grades = (json['grades'] as List? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    final terms = (json['terms'] as List? ?? const [])
        .map((e) => int.tryParse(e.toString()))
        .whereType<int>()
        .where((e) => e > 0)
        .toList(growable: false);
    return MajorChoice(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      exportNames: (json['exportNames'] as List? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      languages: languages.isEmpty
          ? const [TimetableLanguage(id: 'en', name: '英语')]
          : languages,
      classes: classes.isEmpty
          ? const [TimetableClass(id: 'default', name: '默认')]
          : classes,
      grades: grades,
      terms: terms.isEmpty ? const [1, 2] : terms,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'exportNames': exportNames,
    'languages': languages.map((e) => e.toJson()).toList(),
    'classes': classes.map((e) => e.toJson()).toList(),
    'grades': grades,
    'terms': terms,
  };

  TimetableLanguage? language(String id) =>
      languages.where((e) => e.id == id).firstOrNull;
  TimetableClass? timetableClass(String id) =>
      classes.where((e) => e.id == id).firstOrNull;
}

class CollegeChoice {
  final String id;
  final String name;
  final String website;
  final List<MajorChoice> majors;

  const CollegeChoice({
    required this.id,
    required this.name,
    this.website = '',
    required this.majors,
  });

  factory CollegeChoice.fromJson(Map<String, dynamic> json) => CollegeChoice(
    id: json['id']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
    website: json['website']?.toString() ?? '',
    majors: (json['majors'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => MajorChoice.fromJson(e.cast<String, dynamic>()))
        .where((e) => e.id.isNotEmpty)
        .toList(growable: false),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'website': website,
    'majors': majors.map((e) => e.toJson()).toList(),
  };

  MajorChoice? major(String id) =>
      majors.where((e) => e.id == id).firstOrNull;
}

class TimetableCatalog {
  final String schoolId;
  final String schoolName;
  final String website;
  final List<String> grades;
  final List<TimetableTerm> terms;
  final List<CollegeChoice> colleges;

  const TimetableCatalog({
    required this.schoolId,
    required this.schoolName,
    this.website = '',
    required this.grades,
    required this.terms,
    required this.colleges,
  });

  factory TimetableCatalog.fromJson(Map<String, dynamic> json) {
    final school = json['school'] is Map
        ? (json['school'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    final colleges = (json['colleges'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => CollegeChoice.fromJson(e.cast<String, dynamic>()))
        .where((e) => e.id.isNotEmpty)
        .toList(growable: false);
    final terms = (json['terms'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => TimetableTerm.fromJson(e.cast<String, dynamic>()))
        .where((e) => e.id > 0)
        .toList(growable: false);
    final grades = (json['grades'] as List? ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    return TimetableCatalog(
      schoolId: school['id']?.toString() ?? '',
      schoolName: school['name']?.toString() ?? '广西工业学院',
      website: school['website']?.toString() ?? '',
      grades: grades,
      terms: terms.isEmpty
          ? const [
              TimetableTerm(id: 1, name: '上学期'),
              TimetableTerm(id: 2, name: '下学期'),
            ]
          : terms,
      colleges: colleges,
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': 2,
    'school': {
      'id': schoolId,
      'name': schoolName,
      'website': website,
    },
    'grades': grades,
    'terms': terms.map((e) => e.toJson()).toList(),
    'colleges': colleges.map((e) => e.toJson()).toList(),
  };

  CollegeChoice? college(String id) =>
      colleges.where((e) => e.id == id).firstOrNull;

  MajorChoice? major(String collegeId, String majorId) =>
      college(collegeId)?.major(majorId);

  TimetableTerm? term(int id) => terms.where((e) => e.id == id).firstOrNull;

  bool hasVariant(TimetableVariant variant) {
    final majorChoice = major(variant.collegeId, variant.majorId);
    if (majorChoice == null) return false;
    if (!majorChoice.grades.contains(variant.grade)) return false;
    if (majorChoice.language(variant.language) == null) return false;
    if (majorChoice.timetableClass(variant.classId) == null) return false;
    if (!majorChoice.terms.contains(variant.term)) return false;
    return true;
  }
}

class TimetableVariant {
  final String collegeId;
  final String majorId;
  final String grade;
  final String language;
  final String classId;
  final int term;

  const TimetableVariant({
    required this.collegeId,
    required this.majorId,
    required this.grade,
    required this.language,
    required this.classId,
    required this.term,
  });

  String get key =>
      '$collegeId.$majorId.$grade.$language.$classId.$term';

  factory TimetableVariant.fromJson(Map<String, dynamic> json) =>
      TimetableVariant(
        collegeId:
            (json['collegeId'] ?? json['college'])?.toString() ?? '',
        majorId: (json['majorId'] ?? json['major'])?.toString() ?? '',
        grade: json['grade']?.toString() ?? '',
        language: json['language']?.toString() ?? 'en',
        classId: json['classId']?.toString() ?? 'default',
        term: int.tryParse(
              json['term']?.toString() ?? json['semester']?.toString() ?? '',
            ) ??
            1,
      );

  Map<String, dynamic> toJson() => {
    'collegeId': collegeId,
    'majorId': majorId,
    'grade': grade,
    'language': language,
    'classId': classId,
    'term': term,
  };

  TimetableVariant copyWith({
    String? collegeId,
    String? majorId,
    String? grade,
    String? language,
    String? classId,
    int? term,
  }) => TimetableVariant(
    collegeId: collegeId ?? this.collegeId,
    majorId: majorId ?? this.majorId,
    grade: grade ?? this.grade,
    language: language ?? this.language,
    classId: classId ?? this.classId,
    term: term ?? this.term,
  );

  @override
  bool operator ==(Object other) =>
      other is TimetableVariant && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

class StoredTimetableVersion {
  final String revision;
  final DateTime publishedAt;
  final String sha256;
  final String notes;
  final String dataJson;

  const StoredTimetableVersion({
    required this.revision,
    required this.publishedAt,
    required this.sha256,
    this.notes = '',
    required this.dataJson,
  });

  factory StoredTimetableVersion.fromJson(Map<String, dynamic> json) =>
      StoredTimetableVersion(
        revision: json['revision']?.toString() ?? '',
        publishedAt:
            DateTime.tryParse(json['publishedAt']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        sha256: json['sha256']?.toString() ?? '',
        notes: json['notes']?.toString() ?? '',
        dataJson: json['data']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
    'revision': revision,
    'publishedAt': publishedAt.toIso8601String(),
    'sha256': sha256,
    'notes': notes,
    'data': dataJson,
  };
}
