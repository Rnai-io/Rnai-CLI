// lib/screens/guide_screen.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/guide_doc.dart';
import '../services/guide_service.dart';
import '../theme/app_theme.dart';
import '../widgets/stou_widgets.dart';

class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  final GuideService _guide = GuideService();
  final TextEditingController _queryCtrl = TextEditingController();
  String _selectedCategory = '';
  List<GuideDoc> _results = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    await _guide.loadGuide();
    if (!mounted) return;
    _isLoading = false;
    _doSearch();
  }

  void _doSearch() {
    setState(() {
      _results = _guide.search(_queryCtrl.text, category: _selectedCategory);
    });
  }

  Future<void> _openUrl(String url) async {
    if (url.isEmpty) return;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  int _countIn(String cat) => _guide.search('', category: cat).length;

  // เลือกหมวดจากรายการแนวตั้ง — เห็นครบทุกหมวด ไม่ต้องเลื่อนแนวนอน
  void _pickCategory() {
    final cats = _guide.categories;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        Widget tile(String cat, String label, int count) {
          final selected = _selectedCategory == cat;
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            selected: selected,
            selectedTileColor: cs.primary.withValues(alpha: 0.08),
            leading: Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: selected ? AppColors.goldBright : cs.onSurfaceVariant,
            ),
            title: Text(label,
                style: TextStyle(fontSize: 15, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, height: 1.4)),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text('$count', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ),
            onTap: () {
              Navigator.pop(ctx);
              _selectedCategory = cat;
              _doSearch();
            },
          );
        }

        return DraggableScrollableSheet(
          initialChildSize: 0.75,
          maxChildSize: 0.92,
          minChildSize: 0.4,
          expand: false,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              const SheetHandle(),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('เลือกหมวดคู่มือ', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              tile('', 'ทุกหมวด (${cats.length} หมวด)', _guide.totalDocs),
              const Divider(),
              ...cats.map((c) => tile(c, c, _countIn(c))),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    final cs = Theme.of(context).colorScheme;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: StouSearchField(
            controller: _queryCtrl,
            hint: 'ค้นคู่มือ เช่น ทำเล่ม, ภาษาอังกฤษ',
            onChanged: (_) => _doSearch(),
            onClear: () {
              _queryCtrl.clear();
              _doSearch();
            },
          ),
        ),
        // ปุ่มเลือกหมวด
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Material(
            color: cs.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: cs.outlineVariant),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _pickCategory,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    const Icon(Icons.folder_open_rounded, color: AppColors.goldBright),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _selectedCategory.isEmpty
                            ? 'ทุกหมวด (${_guide.categories.length} หมวด)'
                            : _selectedCategory,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (_selectedCategory.isNotEmpty)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'แสดงทุกหมวด',
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () {
                          _selectedCategory = '';
                          _doSearch();
                        },
                      )
                    else
                      Icon(Icons.expand_more_rounded, color: cs.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        ResultBar(text: 'พบ ${_results.length} หัวข้อ'),
        const SizedBox(height: 4),
        Expanded(
          child: _results.isEmpty
              ? Center(
                  child: Text('ไม่พบหัวข้อที่ตรงกับคำค้น',
                      style: TextStyle(fontSize: 15, color: cs.onSurfaceVariant)),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                  itemCount: _results.length,
                  itemBuilder: (ctx, i) => _docCard(cs, _results[i]),
                ),
        ),
      ],
    );
  }

  Widget _docCard(ColorScheme cs, GuideDoc doc) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          iconColor: AppColors.goldBright,
          collapsedIconColor: cs.onSurfaceVariant,
          leading: CircleAvatar(
            radius: 18,
            backgroundColor: cs.primary.withValues(alpha: 0.12),
            child: Icon(Icons.description_outlined, size: 19, color: cs.primary),
          ),
          title: Text(doc.title,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5, height: 1.45)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(doc.category,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: cs.secondary, fontWeight: FontWeight.w600)),
          ),
          children: [
            if (doc.summary.isNotEmpty)
              Text(doc.summary, style: const TextStyle(fontSize: 15, height: 1.7)),
            if (doc.keyPoints.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text('สาระสำคัญ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              const SizedBox(height: 6),
              ...doc.keyPoints.map((p) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(top: 9, right: 10),
                          decoration: const BoxDecoration(color: AppColors.goldBright, shape: BoxShape.circle),
                        ),
                        Expanded(child: Text(p, style: const TextStyle(fontSize: 14.5, height: 1.6))),
                      ],
                    ),
                  )),
            ],
            if (doc.downloadUrl.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.open_in_new_rounded, size: 19),
                  label: const Text('เปิดเอกสารทางการ มสธ.'),
                  onPressed: () => _openUrl(doc.downloadUrl),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
