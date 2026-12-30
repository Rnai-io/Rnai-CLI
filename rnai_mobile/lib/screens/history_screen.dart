// lib/screens/history_screen.dart
import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/stou_widgets.dart';

/// แท็บที่ 4 "ประวัติ/ค้น" ให้ตรงกับ WebApp:
/// 1) ประวัติแชทล่าสุด (ซิงค์ข้ามเครื่องตามรหัส น.ศ. + ค้นหาในประวัติ)
/// 2) โครงการวิจัย (แผน ก / แผน ข / ป.เอก + โครงการที่สร้างเอง)
/// 3) รายการที่บันทึกไว้ (Shortlist)
class HistoryScreen extends StatefulWidget {
  final ApiService apiService;
  final void Function(String sessionId, List<Map<String, dynamic>> messages) onOpenSession;
  final void Function(String prompt) onQuickAsk;
  final VoidCallback onNewChat;
  final VoidCallback onOpenSettings;

  const HistoryScreen({
    super.key,
    required this.apiService,
    required this.onOpenSession,
    required this.onQuickAsk,
    required this.onNewChat,
    required this.onOpenSettings,
  });

  @override
  State<HistoryScreen> createState() => HistoryScreenState();
}

class HistoryScreenState extends State<HistoryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  int _subTab = 0; // 0 = ประวัติแชท, 1 = โครงการวิจัย, 2 = รายการที่เก็บ
  bool _loading = false;
  List<Map<String, dynamic>> _sessions = [];
  List<Map<String, dynamic>> _shortlist = [];
  List<Map<String, dynamic>> _stdProjects = [];
  List<Map<String, dynamic>> _customProjects = [];

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (!mounted) return;
    if (!widget.apiService.isOnline) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = true);
    final results = await Future.wait([
      widget.apiService.getSessions(),
      widget.apiService.getShortlist(),
      widget.apiService.getProjects(),
    ]);
    if (!mounted) return;
    final projs = results[2] as Map<String, List<Map<String, dynamic>>>;
    setState(() {
      _sessions = results[0] as List<Map<String, dynamic>>;
      _shortlist = results[1] as List<Map<String, dynamic>>;
      _stdProjects = projs['standard'] ?? [];
      _customProjects = projs['custom'] ?? [];
      _loading = false;
    });
  }

  Future<void> _openSession(String sid) async {
    final data = await widget.apiService.loadSession(sid);
    if (!mounted || data == null) return;
    final rawMsgs = (data['messages'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map((m) => <String, dynamic>{
              'role': m['role']?.toString() ?? 'assistant',
              'content': m['content']?.toString() ?? '',
            })
        .toList();
    widget.onOpenSession(sid, rawMsgs);
  }

  Future<void> _deleteSession(String sid) async {
    final ok = await widget.apiService.deleteSession(sid);
    if (ok && mounted) {
      setState(() => _sessions.removeWhere((s) => s['id'] == sid));
    }
  }

  String _formatDate(dynamic ts) {
    if (ts is! num || ts <= 0) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch((ts * 1000).round());
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final online = widget.apiService.isOnline;
    final stu = widget.apiService.studentId;
    final q = _searchCtrl.text.trim().toLowerCase();

    return RefreshIndicator(
      onRefresh: refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
        children: [
          // การ์ดระบุตัวตน + ปุ่มสนทนาใหม่
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cs.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 18,
                      backgroundColor: cs.primary.withValues(alpha: 0.12),
                      foregroundColor: cs.primary,
                      child: Icon(stu.isNotEmpty ? Icons.badge_outlined : Icons.person_outline_rounded, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            stu.isNotEmpty ? 'บัญชี: $stu' : 'โหมดผู้เยี่ยมชม (เฉพาะเครื่องนี้)',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            stu.isNotEmpty
                                ? 'ซิงค์ประวัติแชทและรายการวิจัยกับ WebApp อัตโนมัติ'
                                : 'ใส่รหัสนักศึกษาในตั้งค่า เพื่อซิงค์ประวัติข้ามเครื่อง',
                            style: TextStyle(fontSize: 11.8, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'รีเฟรชประวัติ',
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                      onPressed: refresh,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: widget.onNewChat,
                        icon: const Icon(Icons.add_comment_outlined, size: 18),
                        label: const Text('สนทนาใหม่', style: TextStyle(fontSize: 13.5)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      onPressed: widget.onOpenSettings,
                      icon: const Icon(Icons.manage_accounts_outlined, size: 18),
                      label: Text(stu.isNotEmpty ? 'เปลี่ยนรหัส' : 'ใส่รหัส น.ศ.',
                          style: const TextStyle(fontSize: 13)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // แถบสลับหมวดย่อย: ประวัติแชท / โครงการ / ที่เก็บไว้ (เหมือน Sidebar WebApp)
          SegmentedButton<int>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: 0, label: Text('ประวัติ (${_sessions.length})', style: const TextStyle(fontSize: 12.5))),
              ButtonSegment(value: 1, label: Text('โครงการ (${_stdProjects.length + _customProjects.length})', style: const TextStyle(fontSize: 12.5))),
              ButtonSegment(value: 2, label: Text('ที่เก็บ (${_shortlist.length})', style: const TextStyle(fontSize: 12.5))),
            ],
            selected: {_subTab},
            onSelectionChanged: (s) => setState(() => _subTab = s.first),
          ),
          const SizedBox(height: 10),

          if (!online) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Icon(Icons.lock_outline_rounded, size: 42, color: AppColors.goldBright),
                    const SizedBox(height: 10),
                    const Text('ยังไม่ได้เชื่อมต่อเซิร์ฟเวอร์',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(
                      'กรอกรหัสเข้าใช้ในหน้าตั้งค่าเพื่อซิงค์และดูประวัติแชท รายการอ่าน และโครงการวิจัยของท่าน',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant, height: 1.5),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: widget.onOpenSettings,
                      icon: const Icon(Icons.settings_outlined, size: 18),
                      label: const Text('เปิดหน้าตั้งค่า'),
                    ),
                  ],
                ),
              ),
            ),
          ] else if (_loading) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            ),
          ] else if (_subTab == 0) ...[
            // ค้นหาในประวัติแชท
            StouSearchField(
              controller: _searchCtrl,
              hint: 'ค้นหาชื่อบทสนทนาในประวัติ…',
              onChanged: (_) => setState(() {}),
              onClear: () {
                _searchCtrl.clear();
                setState(() {});
              },
            ),
            const SizedBox(height: 10),
            ..._buildSessionCards(cs, q),
          ] else if (_subTab == 1) ...[
            ..._buildProjectCards(cs),
          ] else ...[
            ..._buildShortlistCards(cs),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildSessionCards(ColorScheme cs, String q) {
    final filtered = q.isEmpty
        ? _sessions
        : _sessions.where((s) => (s['title']?.toString() ?? '').toLowerCase().contains(q)).toList();

    if (filtered.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              q.isEmpty
                  ? 'ยังไม่มีประวัติการสนทนา\nเริ่มถามคำถามในแท็บ "ผู้ช่วย" ได้เลย'
                  : 'ไม่พบบทสนทนาที่ตรงกับ "$q"',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: cs.onSurfaceVariant, height: 1.5),
            ),
          ),
        ),
      ];
    }

    return filtered.map((s) {
      final sid = s['id']?.toString() ?? '';
      final title = (s['title']?.toString() ?? '').trim();
      final count = s['count'] ?? 0;
      final isMobile = sid.startsWith('mob-');
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
          leading: CircleAvatar(
            backgroundColor: cs.primary.withValues(alpha: 0.12),
            foregroundColor: cs.primary,
            child: Icon(isMobile ? Icons.smartphone_rounded : Icons.language_rounded, size: 19),
          ),
          title: Text(
            title.isNotEmpty ? title : 'บทสนทนา',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, height: 1.35),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              '${isMobile ? 'แอปมือถือ' : 'WebApp'} · $count ข้อความ · ${_formatDate(s['updated'])}',
              style: TextStyle(fontSize: 11.8, color: cs.onSurfaceVariant),
            ),
          ),
          trailing: IconButton(
            icon: Icon(Icons.delete_outline_rounded, size: 20, color: cs.error),
            tooltip: 'ลบบทสนทนา',
            onPressed: () => _deleteSession(sid),
          ),
          onTap: () => _openSession(sid),
        ),
      );
    }).toList();
  }

  List<Widget> _buildProjectCards(ColorScheme cs) {
    final all = [..._customProjects, ..._stdProjects];
    if (all.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text('ไม่พบข้อมูลโครงการวิจัย', style: TextStyle(color: cs.onSurfaceVariant)),
          ),
        ),
      ];
    }
    return all.map((p) {
      final title = p['title']?.toString() ?? 'โครงการวิจัย';
      final plan = p['plan']?.toString() ?? '';
      final badge = p['badge']?.toString() ?? '';
      return Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => widget.onQuickAsk(
            'ช่วยแนะนำแนวทางการทำ $title ($plan) พร้อมโครงสร้างหลักสูตรและงานวิจัยตัวอย่างที่เกี่ยวข้องในคลัง มสธ.',
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (badge.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    margin: const EdgeInsets.only(bottom: 6),
                    decoration: BoxDecoration(
                      color: AppColors.tint,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.accent),
                    ),
                  ),
                Text(title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.35)),
                if (plan.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(plan, style: TextStyle(fontSize: 12.8, color: cs.onSurfaceVariant)),
                ],
                const SizedBox(height: 6),
                Text(
                  'แตะเพื่อเริ่มปรึกษาผู้ช่วย AI เกี่ยวกับแผนนี้ →',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.primary),
                ),
              ],
            ),
          ),
        ),
      );
    }).toList();
  }

  List<Widget> _buildShortlistCards(ColorScheme cs) {
    if (_shortlist.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Center(
            child: Text(
              'ยังไม่มีรายการวิจัยที่บันทึกไว้\nสามารถบอกผู้ช่วย AI ให้บันทึกระเบียนเข้าคลังอ่านของท่านได้',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, color: cs.onSurfaceVariant, height: 1.5),
            ),
          ),
        ),
      ];
    }
    return _shortlist.map((item) {
      final rid = item['record_id']?.toString() ?? '';
      final title = item['title_th']?.toString() ?? rid;
      final author = item['author']?.toString() ?? '';
      final year = item['year_be']?.toString() ?? '';
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          title: Text(title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          subtitle: Text('$rid · $author ${year.isNotEmpty ? "(พ.ศ. $year)" : ""}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          trailing: Icon(Icons.chevron_right_rounded, color: cs.primary),
          onTap: () => widget.onQuickAsk('ช่วยสรุปงานวิจัยรหัส $rid ให้หน่อย พร้อมกรอบแนวคิดและผลการวิจัย'),
        ),
      );
    }).toList();
  }
}
