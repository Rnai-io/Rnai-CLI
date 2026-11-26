// lib/models/guide_doc.dart
class GuideDoc {
  final String docId;
  final String category;
  final String title;
  final String summary;
  final String officialRef;
  final List<String> keyPoints;
  final String downloadUrl;

  GuideDoc({
    required this.docId,
    required this.category,
    required this.title,
    required this.summary,
    required this.officialRef,
    required this.keyPoints,
    required this.downloadUrl,
  });

  factory GuideDoc.fromJson(Map<String, dynamic> json) {
    List<String> points = [];
    if (json['key_points'] is List) {
      points = (json['key_points'] as List).map((e) => e.toString()).toList();
    }
    return GuideDoc(
      docId: json['doc_id']?.toString() ?? '',
      category: json['category']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      summary: json['summary']?.toString() ?? '',
      officialRef: json['official_ref']?.toString() ?? '',
      keyPoints: points,
      downloadUrl: json['download_url']?.toString() ?? '',
    );
  }
}
