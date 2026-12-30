// lib/screens/catalog_screen.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/scholar_record.dart';
import '../services/archive_service.dart';
import '../theme/app_theme.dart';
import '../widgets/stou_widgets.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key});

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final ArchiveService _archive = ArchiveService();
  final TextEditingController _queryCtrl = TextEditingController();

  // ตัวกรอง
  String _workType = 'both';
  int _year = 0;
  String _advisor = '';
  bool _edTechOnly = false;
  bool _compact = false; // false = การ์ด, true = รายการย่อ

  List<ScholarRecord> _results = [];
  bool _isLoading = true;

  static const _methodLabel = {
    'r_and_d': 'วิจัยและพัฒนา (R&D)',
    'survey': 'วิจัยเชิงสำรวจ',
    'experimental': 'วิจัยเชิงทดลอง',
  };

  static const _workTypes = [
    ('both', 'ทั้งหมด (872)'),
    ('is', 'IS แผน ข (428)'),
    ('thesis', 'วพ. แผน ก (1)'),
    ('institutional', 'คณาจารย์ (442)'),
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    await _archive.loadArchive();
    if (!mounted) return;
    _isLoading = false;
    _doSearch();
  }

  void _doSearch() {
    setState(() {
      _results = _archive.search(
        query: _queryCtrl.text,
        advisor: _advisor,
        workType: _workType,
        yearFrom: _year,
        yearTo: _year,
        edTechOnly: _edTechOnly,
      );
    });
  }

  int get _activeFilterCount =>
      (_year > 0 ? 1 : 0) + (_advisor.isNotEmpty ? 1 : 0) + (_edTechOnly ? 1 : 0);

  Future<void> _openUrl(String url) async {
    if (url.isEmpty) return;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('เปิดลิงก์ไม่ได้: $url')),
        );
      }
    }
  }

  // ───────────────────────── ตัวกรองเพิ่มเติม (bottom sheet) ─────────────────────────
  void _openFilterSheet() {
    int year = _year;
    bool edTech = _edTechOnly;
    final advCtrl = TextEditingController(text: _advisor);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            final cs = Theme.of(ctx).colorScheme;
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SheetHandle(),
                      const Text('ตัวกรองเพิ่มเติม',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 16),
                      const Text('อาจารย์ที่ปรึกษา',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: advCtrl,
                        style: const TextStyle(fontSize: 15.5),
                        decoration: const InputDecoration(
                          hintText: 'เช่น ศันสนีย์ สังสรรค์อนันต์',
                          prefixIcon: Icon(Icons.person_search_outlined),
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text('ปี พ.ศ.', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [0, ...List.generate(15, (i) => 2569 - i)].map((y) {
                          return ChoiceChip(
                            label: Text(y == 0 ? 'ทุกปี' : '$y'),
                            selected: year == y,
                            showCheckmark: false,
                            onSelected: (_) => setSheet(() => year = y),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: edTech,
                        activeThumbColor: AppColors.goldBright,
                        title: const Text('เฉพาะแขนงเทคโนโลยีและสื่อสารการศึกษา',
                            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                        subtitle: Text('${_archive.edTechCount} เรื่อง',
                            style: TextStyle(color: cs.onSurfaceVariant)),
                        onChanged: (v) => setSheet(() => edTech = v),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => setSheet(() {
                                year = 0;
                                edTech = false;
                                advCtrl.clear();
                              }),
                              child: const Text('ล้างทั้งหมด'),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: FilledButton(
                              onPressed: () {
                                _year = year;
                                _edTechOnly = edTech;
                                _advisor = advCtrl.text.trim();
                                Navigator.pop(ctx);
                                _doSearch();
                              },
                              child: const Text('แสดงผล'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ───────────────────────── รายละเอียดระเบียน ─────────────────────────
  void _showRecordDetail(ScholarRecord r) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        final cs = Theme.of(ctx).colorScheme;
        return DraggableScrollableSheet(
          initialChildSize: 0.8,
          maxChildSize: 0.95,
          minChildSize: 0.4,
          expand: false,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: [
              const SheetHandle(),
              Row(
                children: [
                  WorkTypeBadge(workType: r.workType),
                  const SizedBox(width: 10),
                  if (r.yearBe != null)
                    Text('พ.ศ. ${r.yearBe}',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  const Spacer(),
                  Text(r.recordId, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12.5)),
                ],
              ),
              const SizedBox(height: 14),
              Text(r.titleTh,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.5)),
              if (r.titleEn.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(r.titleEn,
                    style: TextStyle(fontSize: 14, fontStyle: FontStyle.italic, color: cs.onSurfaceVariant)),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    _metaRow(Icons.person_outline_rounded, 'ผู้วิจัย', r.author),
                    _metaRow(Icons.school_outlined, 'ที่ปรึกษา', r.advisorDisplay),
                    _metaRow(Icons.account_tree_outlined, 'สาขาวิชา', r.program.isEmpty ? '-' : r.program),
                    if (r.methodology.isNotEmpty)
                      _metaRow(Icons.science_outlined, 'วิธีวิจัย', _methodLabel[r.methodology] ?? r.methodology),
                    if (r.domain.isNotEmpty) _metaRow(Icons.category_outlined, 'ขอบข่าย', r.domain),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Text('บทคัดย่อ', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 8),
              Text(
                r.abstractTh.isNotEmpty ? r.abstractTh : '(ไม่มีบทคัดย่อในระเบียน)',
                style: const TextStyle(fontSize: 15, height: 1.75),
              ),
              const SizedBox(height: 24),
              if (r.fulltextUrl.isNotEmpty)
                FilledButton.icon(
                  icon: const Icon(Icons.open_in_new_rounded, size: 20),
                  label: const Text('เปิดฉบับเต็มในคลัง STOUIR'),
                  onPressed: () => _openUrl(r.fulltextUrl),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _metaRow(IconData icon, String label, String value) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(width: 8),
          SizedBox(
            width: 72,
            child: Text(label, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 14)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── หน้าหลัก ─────────────────────────
  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    final cs = Theme.of(context).colorScheme;

    return Column(
      children: [
        // ค้นหา + ปุ่มตัวกรอง
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: StouSearchField(
                  controller: _queryCtrl,
                  hint: 'ค้นชื่อเรื่อง ผู้วิจัย ที่ปรึกษา',
                  onChanged: (_) => _doSearch(),
                  onClear: () {
                    _queryCtrl.clear();
                    _doSearch();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Badge(
                isLabelVisible: _activeFilterCount > 0,
                backgroundColor: AppColors.goldBright,
                textColor: AppColors.onGold,
                label: Text('$_activeFilterCount'),
                child: IconButton.filledTonal(
                  iconSize: 24,
                  style: IconButton.styleFrom(minimumSize: const Size(50, 50)),
                  tooltip: 'ตัวกรองเพิ่มเติม',
                  icon: const Icon(Icons.tune_rounded),
                  onPressed: _openFilterSheet,
                ),
              ),
            ],
          ),
        ),
        // ประเภทงาน: แถบเลือกประเภทงานแบบ ChoiceChip เลื่อนแนวนอน ไม่อึดอัด ไม่ตัดข้อความ
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: _workTypes.length,
            separatorBuilder: (context, index) => const SizedBox(width: 8),
            itemBuilder: (ctx, i) {
              final t = _workTypes[i];
              final isSel = _workType == t.$1;
              return ChoiceChip(
                label: Text(t.$2),
                selected: isSel,
                showCheckmark: false,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                labelStyle: TextStyle(
                  fontSize: 13,
                  fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                ),
                onSelected: (_) {
                  setState(() {
                    _workType = t.$1;
                    _doSearch();
                  });
                },
              );
            },
          ),
        ),
        // ตัวกรองที่ใช้อยู่
        if (_activeFilterCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (_year > 0)
                  InputChip(
                    label: Text('พ.ศ. $_year'),
                    onDeleted: () {
                      _year = 0;
                      _doSearch();
                    },
                  ),
                if (_advisor.isNotEmpty)
                  InputChip(
                    label: Text('ที่ปรึกษา: $_advisor', overflow: TextOverflow.ellipsis),
                    onDeleted: () {
                      _advisor = '';
                      _doSearch();
                    },
                  ),
                if (_edTechOnly)
                  InputChip(
                    label: const Text('เฉพาะแขนงเทคโนโลยีฯ'),
                    onDeleted: () {
                      _edTechOnly = false;
                      _doSearch();
                    },
                  ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        ResultBar(
          text: 'พบ ${_results.length} เรื่อง',
          trailing: SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.view_agenda_outlined, size: 20), tooltip: 'การ์ด'),
              ButtonSegment(value: true, icon: Icon(Icons.view_list_rounded, size: 20), tooltip: 'รายการย่อ'),
            ],
            selected: {_compact},
            onSelectionChanged: (s) => setState(() => _compact = s.first),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: _results.isEmpty
              ? _emptyState(cs)
              : _compact
                  ? _buildCompactList(cs)
                  : _buildCardList(cs),
        ),
      ],
    );
  }

  Widget _emptyState(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_rounded, size: 56, color: cs.onSurfaceVariant),
            const SizedBox(height: 12),
            const Text('ไม่พบรายการที่ตรงกับเงื่อนไข',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('ลองใช้คำค้นที่สั้นลง หรือล้างตัวกรอง',
                style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant)),
          ],
        ),
      ),
    );
  }

  // มุมมองการ์ด: อ่านง่าย ข้อมูลครบ
  Widget _buildCardList(ColorScheme cs) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      itemCount: _results.length,
      itemBuilder: (ctx, i) {
        final r = _results[i];
        return Card(
          margin: const EdgeInsets.only(bottom: 10),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _showRecordDetail(r),
            child: Container(
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: AppColors.goldBright, width: 4)),
              ),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      WorkTypeBadge(workType: r.workType),
                      const SizedBox(width: 8),
                      Text('พ.ศ. ${r.yearBe ?? '-'}',
                          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: cs.secondary)),
                      const Spacer(),
                      Flexible(
                        child: Text(r.recordId,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    r.titleTh,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, height: 1.42),
                  ),
                  const SizedBox(height: 8),
                  _infoLine(cs, Icons.person_outline_rounded, r.author),
                  if (r.advisor.isNotEmpty)
                    _infoLine(cs, Icons.school_outlined, 'ที่ปรึกษา ${r.advisorDisplay}')
                  else if (r.workType.toLowerCase() == 'institutional')
                    _infoLine(cs, Icons.account_balance_outlined, 'งานวิจัยสถาบัน/คณาจารย์'),
                  Row(
                    children: [
                      Text('แตะเพื่ออ่านบทคัดย่อ',
                          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                      const Spacer(),
                      if (r.fulltextUrl.isNotEmpty)
                        TextButton.icon(
                          icon: const Icon(Icons.open_in_new_rounded, size: 17),
                          label: const Text('ฉบับเต็ม', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                          onPressed: () => _openUrl(r.fulltextUrl),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _infoLine(ColorScheme cs, IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Icon(icon, size: 17, color: cs.onSurfaceVariant),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13.2, color: cs.onSurface.withValues(alpha: 0.85))),
          ),
        ],
      ),
    );
  }

  // มุมมองรายการย่อ: เห็นได้หลายเรื่องในจอเดียว (แทนตารางที่ต้องเลื่อนแนวนอน)
  Widget _buildCompactList(ColorScheme cs) {
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: _results.length,
      separatorBuilder: (context, index) => const Divider(indent: 86),
      itemBuilder: (ctx, i) {
        final r = _results[i];
        return InkWell(
          onTap: () => _showRecordDetail(r),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 66,
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${r.yearBe ?? '-'}',
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                            color: cs.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      WorkTypeBadge(workType: r.workType, short: true),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(r.titleTh,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, height: 1.4)),
                      const SizedBox(height: 3),
                      Text(r.author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
              ],
            ),
          ),
        );
      },
    );
  }
}
