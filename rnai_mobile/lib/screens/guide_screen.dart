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

  void _clearFilters() {
    _queryCtrl.clear();
    _selectedCategory = '';
    _doSearch();
  }

  Future<void> _openUrl(String url) async {
    if (url.isEmpty) return;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  int _countIn(String cat) => _guide.search('', category: cat).length;

  int get _curriculumCount {
    for (final c in _guide.categories) {
      if (c.contains('หลักสูตร')) return _countIn(c);
    }
    return 0;
  }

  // เลือกหมวดจากรายการแนวตั้ง — เห็นครบทุกหมวด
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
            title: Text(
              label,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                height: 1.38,
              ),
            ),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text('$count', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'เลือกหมวดหมู่ (${cats.length} หมวดหมู่)',
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              tile('', 'ทุกหมวดหมู่ (${cats.length} หมวดหมู่ ${_guide.totalDocs} เรื่อง)', _guide.totalDocs),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cats = _guide.categories;
    final hasFilter = _selectedCategory.isNotEmpty || _queryCtrl.text.trim().isNotEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        // 1. การ์ดสถิติ 4 ช่อง (เหมือน WebApp)
        Row(
          children: [
            Expanded(
              child: _statCard(
                cs: cs,
                isDark: isDark,
                value: '${cats.length}',
                label: 'หมวดหมู่หลักสูตรและบริการบัณฑิตฯ',
                accentColor: cs.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _statCard(
                cs: cs,
                isDark: isDark,
                value: '${_guide.totalDocs}',
                label: 'เอกสาร หลักสูตร ระเบียบ และ PDF',
                accentColor: cs.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _statCard(
                cs: cs,
                isDark: isDark,
                value: '$_curriculumCount',
                label: 'เอกสารหลักสูตร ศษ.ม./ปร.ด. เทคโนโลยีฯ',
                accentColor: AppColors.gold,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _statCard(
                cs: cs,
                isDark: isDark,
                value: '2569',
                label: 'อัปเดตลิงก์ทางการ มสธ. ล่าสุด',
                accentColor: cs.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // 2. แผงค้นหา + ตัวกรองหมวดหมู่ + ชิปหมวดลัด (เหมือน WebApp)
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StouSearchField(
                controller: _queryCtrl,
                hint: 'ค้นหาหลักสูตร, 27702, iThesis, STOU-EPT…',
                onChanged: (_) => _doSearch(),
                onClear: () {
                  _queryCtrl.clear();
                  _doSearch();
                },
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Material(
                      color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.35) : const Color(0xFFFAFBF8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(color: cs.outlineVariant),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: _pickCategory,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _selectedCategory.isEmpty
                                      ? 'ทุกหมวดหมู่ (${cats.length} หมวดหมู่ ${_guide.totalDocs} เรื่อง)'
                                      : _selectedCategory,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(Icons.unfold_more_rounded, size: 19, color: cs.onSurfaceVariant),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: hasFilter ? _clearFilters : null,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 42),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Text('ล้างตัวกรอง', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: cats.length + 1,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final isAll = idx == 0;
                    final cat = isAll ? '' : cats[idx - 1];
                    final selected = _selectedCategory == cat;
                    final count = isAll ? _guide.totalDocs : _countIn(cat);
                    return ChoiceChip(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isAll ? 'ทั้งหมด' : cat,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: selected
                                  ? Colors.black.withValues(alpha: 0.12)
                                  : cs.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: selected ? AppColors.onGold : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      selected: selected,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
                      onSelected: (_) {
                        _selectedCategory = cat;
                        _doSearch();
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 3. แถบสรุปจำนวนผลลัพธ์
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              children: [
                const TextSpan(text: 'แสดงผล: '),
                TextSpan(
                  text: '${_results.length}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: cs.primary),
                ),
                const TextSpan(text: ' เรื่อง จาก '),
                TextSpan(
                  text: _selectedCategory.isEmpty ? 'ทุกหมวดหมู่' : _selectedCategory,
                  style: TextStyle(fontWeight: FontWeight.w700, color: cs.onSurface),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),

        // 4. รายการการ์ดเอกสารคู่มือ
        if (_results.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: Text(
                'ไม่พบหัวข้อที่ตรงกับคำค้น',
                style: TextStyle(fontSize: 14.5, color: cs.onSurfaceVariant),
              ),
            ),
          )
        else
          ..._results.map((doc) => _docCard(cs, isDark, doc)),
      ],
    );
  }

  Widget _statCard({
    required ColorScheme cs,
    required bool isDark,
    required String value,
    required String label,
    required Color accentColor,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: AppColors.green900.withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 3, color: AppColors.goldBright),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: accentColor,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: cs.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _docCard(ColorScheme cs, bool isDark, GuideDoc doc) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          iconColor: AppColors.goldBright,
          collapsedIconColor: cs.onSurfaceVariant,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isDark ? cs.primary.withValues(alpha: 0.18) : AppColors.greenTint,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      doc.category,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: cs.primary,
                      ),
                    ),
                  ),
                  if (doc.docId.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isDark ? AppColors.goldBright.withValues(alpha: 0.18) : AppColors.tint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        doc.docId,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: isDark ? AppColors.goldDark : AppColors.accent,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                doc.title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                  height: 1.4,
                ),
              ),
              if (doc.summary.isNotEmpty) ...[
                const SizedBox(height: 5),
                Text(
                  doc.summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.8,
                    color: cs.onSurfaceVariant,
                    height: 1.48,
                  ),
                ),
              ],
            ],
          ),
          children: [
            if (doc.summary.isNotEmpty) ...[
              const Divider(height: 16),
              Text(doc.summary, style: const TextStyle(fontSize: 13.8, height: 1.6)),
            ],
            if (doc.keyPoints.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text('สาระสำคัญ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
              const SizedBox(height: 6),
              ...doc.keyPoints.map((p) => Padding(
                    padding: const EdgeInsets.only(bottom: 5),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          margin: const EdgeInsets.only(top: 8, right: 9),
                          decoration: const BoxDecoration(color: AppColors.goldBright, shape: BoxShape.circle),
                        ),
                        Expanded(child: Text(p, style: const TextStyle(fontSize: 13.5, height: 1.55))),
                      ],
                    ),
                  )),
            ],
            if (doc.downloadUrl.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.goldBright,
                    foregroundColor: AppColors.onGold,
                  ),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('เปิดเอกสารทางการ มสธ. (PDF ↗)', style: TextStyle(fontSize: 13.5)),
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
