// lib/services/guide_service.dart
import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;
import '../models/guide_doc.dart';

class GuideService {
  static final GuideService _instance = GuideService._internal();
  factory GuideService() => _instance;
  GuideService._internal();

  List<GuideDoc> _docs = [];
  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;
  int get totalDocs => _docs.length;

  Future<void> loadGuide() async {
    if (_isLoaded) return;
    try {
      final jsonStr = await rootBundle.loadString('assets/data/ogs_knowledge.json');
      final data = jsonDecode(jsonStr) as Map<String, dynamic>;
      final list = (data['documents'] as List? ?? []);
      _docs = list.map((item) => GuideDoc.fromJson(item as Map<String, dynamic>)).toList();
      _isLoaded = true;
    } catch (_) {
      _isLoaded = false;
    }
  }

  List<GuideDoc> search(String query, {String category = ''}) {
    if (!_isLoaded || _docs.isEmpty) return [];
    final q = query.trim().toLowerCase();
    return _docs.where((d) {
      if (category.isNotEmpty && d.category != category) return false;
      if (q.isEmpty) return true;
      final text = '${d.docId} ${d.title} ${d.summary} ${d.keyPoints.join(' ')} ${d.category}'.toLowerCase();
      return text.contains(q);
    }).toList();
  }

  List<String> get categories {
    final set = _docs.map((d) => d.category).where((c) => c.isNotEmpty).toSet();
    return set.toList();
  }
}
