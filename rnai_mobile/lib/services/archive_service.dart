// lib/services/archive_service.dart
import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../models/scholar_record.dart';

class ArchiveService {
  static final ArchiveService _instance = ArchiveService._internal();
  factory ArchiveService() => _instance;
  ArchiveService._internal();

  List<ScholarRecord> _records = [];
  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;
  int get totalRecords => _records.length;
  int get edTechCount => _records.where((r) => r.isEdTech).length;

  Future<void> loadArchive() async {
    if (_isLoaded) return;
    try {
      final jsonStr = await rootBundle.loadString('assets/data/scholar_archive.json');
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      final list = (data['records'] as List? ?? []);
      _records = list.map((item) => ScholarRecord.fromJson(item as Map<String, dynamic>)).toList();
      _isLoaded = true;
    } catch (e) {
      // Fallback or log
      _isLoaded = false;
    }
  }

  List<ScholarRecord> search({
    String query = '',
    String advisor = '',
    String workType = 'both',
    int yearFrom = 0,
    int yearTo = 0,
    bool edTechOnly = false,
    String sortBy = 'year_desc',
  }) {
    if (!_isLoaded || _records.isEmpty) return [];

    final q = query.trim().toLowerCase();
    final advTarget = advisor.trim().toLowerCase();
    final terms = q.split(RegExp(r'[\s,/]+')).where((t) => t.length > 1).toList();

    final List<MapEntry<int, ScholarRecord>> scored = [];

    for (final r in _records) {
      if (edTechOnly && !r.isEdTech) continue;

      if (workType != 'both' && workType.isNotEmpty) {
        if (r.workType.toLowerCase() != workType.toLowerCase()) continue;
      }

      if (yearFrom > 0 && (r.yearBe == null || r.yearBe! < yearFrom)) continue;
      if (yearTo > 0 && (r.yearBe == null || r.yearBe! > yearTo)) continue;

      final recordAdvisors = r.advisor.join(' ').toLowerCase();
      if (advTarget.isNotEmpty && !recordAdvisors.contains(advTarget)) {
        continue;
      }

      int score = 0;
      final haystack = '${r.recordId} ${r.author} ${r.titleTh} ${r.titleEn} ${r.keywordsTh.join(' ')} ${r.abstractTh} ${r.program} $recordAdvisors'.toLowerCase();

      for (final t in terms) {
        if (haystack.contains(t)) score += 1;
      }

      if (q.isNotEmpty) {
        if (r.author.toLowerCase().contains(q) || r.recordId.toLowerCase() == q) {
          score += 5;
        } else if (r.titleTh.toLowerCase().contains(q)) {
          score += 3;
        } else if (haystack.contains(q)) {
          score += 1;
        }
      }

      if (advTarget.isNotEmpty) {
        if (recordAdvisors.contains(advTarget)) {
          score += 4;
        }
      }

      if (q.isEmpty && advTarget.isEmpty) {
        score = 1;
      } else if (q.isEmpty && advTarget.isNotEmpty) {
        score = score > 0 ? score : 1;
      }

      if (score > 0) {
        scored.add(MapEntry(score, r));
      }
    }

    if (sortBy == 'year_desc') {
      scored.sort((a, b) {
        // งานนักศึกษาของแขนงขึ้นก่อนงานวิจัยคณาจารย์
        final ia = a.value.workType == 'institutional' ? 1 : 0;
        final ib = b.value.workType == 'institutional' ? 1 : 0;
        if (ia != ib) return ia.compareTo(ib);
        final ya = a.value.yearBe ?? 0;
        final yb = b.value.yearBe ?? 0;
        if (ya != yb) return yb.compareTo(ya);
        return b.key.compareTo(a.key);
      });
    } else if (sortBy == 'year_asc') {
      scored.sort((a, b) {
        final ya = a.value.yearBe ?? 0;
        final yb = b.value.yearBe ?? 0;
        if (ya != yb) return ya.compareTo(yb);
        return b.key.compareTo(a.key);
      });
    } else {
      // Relevance
      scored.sort((a, b) {
        if (a.key != b.key) return b.key.compareTo(a.key);
        final ya = a.value.yearBe ?? 0;
        final yb = b.value.yearBe ?? 0;
        return yb.compareTo(ya);
      });
    }

    return scored.map((e) => e.value).toList();
  }
}
