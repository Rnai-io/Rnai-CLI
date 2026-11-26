// lib/models/scholar_record.dart
class ScholarRecord {
  final String recordId;
  final String titleTh;
  final String titleEn;
  final String author;
  final List<String> advisor;
  final int? yearBe;
  final String workType;
  final String degreeLevel;
  final String program;
  final String institution;
  final String methodology;
  final String domain;
  final String fulltextUrl;
  final String abstractSnippet;
  final String abstractTh;
  final List<String> keywordsTh;

  ScholarRecord({
    required this.recordId,
    required this.titleTh,
    this.titleEn = '',
    required this.author,
    this.advisor = const [],
    this.yearBe,
    this.workType = 'is',
    this.degreeLevel = 'master',
    this.program = '',
    this.institution = '',
    this.methodology = '',
    this.domain = '',
    this.fulltextUrl = '',
    this.abstractSnippet = '',
    this.abstractTh = '',
    this.keywordsTh = const [],
  });

  factory ScholarRecord.fromJson(Map<String, dynamic> json) {
    List<String> parseList(dynamic val) {
      if (val is List) {
        return val.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
      }
      if (val is String && val.trim().isNotEmpty) {
        return [val.trim()];
      }
      return [];
    }

    final rawAdv = parseList(json['advisor']);
    final absTh = json['abstract_th']?.toString() ?? json['abstract_en']?.toString() ?? '';
    final snippet = absTh.length > 220 ? '${absTh.substring(0, 220)}…' : absTh;

    return ScholarRecord(
      recordId: json['record_id']?.toString() ?? '',
      titleTh: json['title_th']?.toString() ?? '',
      titleEn: json['title_en']?.toString() ?? '',
      author: json['author']?.toString() ?? '',
      advisor: rawAdv,
      yearBe: json['year_be'] is int ? json['year_be'] as int : int.tryParse(json['year_be']?.toString() ?? ''),
      workType: json['work_type']?.toString() ?? 'is',
      degreeLevel: json['degree_level']?.toString() ?? 'master',
      program: json['program']?.toString() ?? '',
      institution: json['institution']?.toString() ?? '',
      methodology: json['methodology']?.toString() ?? '',
      domain: json['domain']?.toString() ?? '',
      fulltextUrl: json['fulltext_url']?.toString() ?? '',
      abstractSnippet: snippet,
      abstractTh: absTh,
      keywordsTh: parseList(json['keywords_th']),
    );
  }

  String get workTypeDisplay {
    switch (workType.toLowerCase()) {
      case 'institutional':
        return 'งานวิจัยสถาบัน/คณาจารย์';
      case 'thesis':
        return 'วิทยานิพนธ์ (แผน ก)';
      case 'is':
        return 'การศึกษาค้นคว้าอิสระ (แผน ข)';
      case 'dissertation':
        return 'ดุษฎีนิพนธ์ (ป.เอก)';
      default:
        return workType;
    }
  }

  String get advisorDisplay {
    if (advisor.isEmpty) {
      if (workType.toLowerCase() == 'institutional') {
        return 'งานวิจัยสถาบัน/โครงการวิจัยของคณาจารย์';
      }
      return '-';
    }
    return advisor.join(', ');
  }

  bool get isEdTech {
    final prog = program.toLowerCase();
    final title = titleTh.toLowerCase();
    // STOUIR บันทึกงาน IS ของแขนงนี้เป็นสาขา "ศึกษาศาสตร์" แต่ระบุแขนงไว้ในช่อง Subject
    return prog.contains('เทคโนโลยีและสื่อสารการศึกษา') ||
        title.contains('เทคโนโลยีและสื่อสารการศึกษา') ||
        keywordsTh.any((k) => k.contains('เทคโนโลยีและสื่อสารการศึกษา'));
  }
}
