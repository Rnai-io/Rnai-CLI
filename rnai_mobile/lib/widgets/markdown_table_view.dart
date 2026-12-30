// lib/widgets/markdown_table_view.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme/app_theme.dart';

/// ส่วนประกอบของเนื้อหา Markdown ที่แยกส่วนข้อความปกติออกจากตาราง
class MarkdownSegment {
  final String? markdown;
  final ParsedMdTable? table;
  const MarkdownSegment.text(this.markdown) : table = null;
  const MarkdownSegment.table(this.table) : markdown = null;
}

class ParsedMdTable {
  final List<String> headers;
  final List<List<String>> rows;
  const ParsedMdTable({required this.headers, required this.rows});
}

/// แยกข้อความ Markdown ออกเป็นส่วนข้อความทั่วไปและส่วนตาราง Markdown
/// เพื่อให้ตารางแสดงผลแบบเลื่อนแนวนอนได้สวยคมชัดหรือสลับเป็นการ์ดเหมือน WebApp
List<MarkdownSegment> splitMarkdownWithTables(String input) {
  final lines = input.split('\n');
  final segments = <MarkdownSegment>[];
  final textBuf = <String>[];

  void flushText() {
    final joined = textBuf.join('\n').trim();
    if (joined.isNotEmpty) {
      segments.add(MarkdownSegment.text(joined));
    }
    textBuf.clear();
  }

  final sepRegex = RegExp(r'^\s*\|?(\s*:?-{2,}:?\s*\|)+\s*:?-{2,}:?\s*\|?\s*$');

  List<String> parseRow(String line) {
    var s = line.trim();
    if (s.startsWith('|')) s = s.substring(1);
    if (s.endsWith('|')) s = s.substring(0, s.length - 1);
    return s.split('|').map((c) => c.trim()).toList();
  }

  var i = 0;
  while (i < lines.length) {
    if (i + 1 < lines.length &&
        lines[i].contains('|') &&
        sepRegex.hasMatch(lines[i + 1])) {
      final headers = parseRow(lines[i]);
      if (headers.length >= 2) {
        flushText();
        i += 2;
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trim().isNotEmpty && lines[i].contains('|')) {
          final cells = parseRow(lines[i]);
          if (cells.isNotEmpty) {
            while (cells.length < headers.length) {
              cells.add('');
            }
            rows.add(cells.take(headers.length).toList());
          }
          i++;
        }
        segments.add(MarkdownSegment.table(ParsedMdTable(headers: headers, rows: rows)));
        continue;
      }
    }
    textBuf.add(lines[i]);
    i++;
  }
  flushText();
  return segments;
}

/// แสดงตาราง Markdown แบบเดียวกับ WebApp:
/// - สลับได้ 2 โหมด: โหมด "ตาราง" (เลื่อนซ้าย-ขวาได้ลื่น คอลัมน์ไม่บีบแนวตั้ง) และโหมด "การ์ด" (อ่านแนวตั้งง่ายบนมือถือ)
class StouMarkdownTableView extends StatefulWidget {
  final ParsedMdTable table;
  const StouMarkdownTableView({super.key, required this.table});

  @override
  State<StouMarkdownTableView> createState() => _StouMarkdownTableViewState();
}

class _StouMarkdownTableViewState extends State<StouMarkdownTableView> {
  // บนจอมือถือแคบ (< 520px) ถ้าตารางมี >= 5 คอลัมน์ ให้เริ่มด้วยโหมดการ์ดหรือตารางก็ได้
  // เริ่มต้นเป็นโหมด "ตาราง" ที่เลื่อนแนวนอนได้สวยคมชัดเหมือน WebApp พร้อมปุ่มสลับเป็น "การ์ด" ใน 1 แตะ
  bool _cardMode = false;

  static final _linkRe = RegExp(r'\[([^\]]+)\]\((https?://[^\s)]+)\)');
  static final _brRe = RegExp(r'<br\s*/?>', caseSensitive: false);
  static final _codeTagRe = RegExp(r'</?code>', caseSensitive: false);
  static final _boldRe = RegExp(r'\*\*(.*?)\*\*');

  Future<void> _openUrl(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  /// กำหนดความกว้างคอลัมน์อัจฉริยะตามชื่อหัวคอลัมน์ (ไม่บีบตัวอักษรไทยเป็นแนวตั้ง)
  double _colWidth(String header, int colIdx) {
    final h = header.toLowerCase();
    if (h.contains('ลำดับ') || h == '#' || h == 'no.' || h == 'ที่') return 54;
    if (h.contains('ปี') || h.contains('พ.ศ')) return 72;
    if (h.contains('ประเภท')) return 120;
    if (h.contains('ชื่อเรื่อง') || h.contains('หัวข้อ') || h.contains('รายการ') || h.contains('รายละเอียด')) {
      return 250;
    }
    if (h.contains('ผู้วิจัย') || h.contains('ผู้แต่ง') || h.contains('อาจารย์') || h.contains('ที่ปรึกษา')) {
      return 145;
    }
    if (h.contains('ลิงก์') || h.contains('stouir') || h.contains('url') || h.contains('เอกสาร')) {
      return 118;
    }
    return colIdx == 0 ? 70 : 140;
  }

  Widget _renderCellContent(ColorScheme cs, String raw, {bool isHeader = false}) {
    final cleaned = raw
        .replaceAll(_brRe, '\n')
        .replaceAll(_codeTagRe, '')
        .replaceAll('`', '')
        .trim();

    if (isHeader) {
      return Text(
        cleaned.replaceAll('**', ''),
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: cs.primary,
          height: 1.35,
        ),
      );
    }

    // ถ้าทั้งเซลล์เป็นลิงก์ Markdown (เช่น [เปิด STOUIR ↗](https://...)) ให้แสดงเป็นปุ่มแตะสวยๆ
    final match = _linkRe.firstMatch(cleaned);
    if (match != null && match.group(0) == cleaned) {
      final label = match.group(1) ?? 'เปิดลิงก์';
      final url = match.group(2) ?? '';
      return Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => _openUrl(url),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cs.primary.withValues(alpha: 0.3)),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: cs.primary,
              ),
            ),
          ),
        ),
      );
    }

    // รองรับหลายบรรทัด + รหัสระเบียน + ลิงก์ปนในเซลล์
    final subLines = cleaned.split('\n').where((l) => l.trim().isNotEmpty).toList();
    if (subLines.isEmpty) {
      return Text('-', style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: subLines.map((line) {
        final lm = _linkRe.firstMatch(line);
        if (lm != null) {
          final label = lm.group(1) ?? 'เปิดลิงก์';
          final url = lm.group(2) ?? '';
          return Padding(
            padding: const EdgeInsets.only(top: 3),
            child: InkWell(
              onTap: () => _openUrl(url),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: cs.primary,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          );
        }
        final isCodeLine = line.startsWith('รหัส:') || line.startsWith('STOU-') || line.startsWith('EDTECH-');
        final plain = line.replaceAllMapped(_boldRe, (m) => m.group(1) ?? '');
        return Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: isCodeLine
              ? Container(
                  margin: const EdgeInsets.only(top: 3),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.tint,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    plain,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.accent,
                    ),
                  ),
                )
              : Text(
                  plain,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: cs.onSurface,
                  ),
                ),
        );
      }).toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headers = widget.table.headers;
    final rows = widget.table.rows;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // แถบควบคุมด้านบนของตาราง (สลับ ตาราง / การ์ด เหมือน WebApp)
          Row(
            children: [
              Icon(
                _cardMode ? Icons.view_agenda_outlined : Icons.table_chart_outlined,
                size: 15,
                color: cs.primary,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _cardMode
                      ? 'มุมมองการ์ด (${rows.length} รายการ)'
                      : 'เลื่อนซ้าย–ขวาดูตาราง (${rows.length} รายการ)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: cs.onSurfaceVariant),
                ),
              ),
              InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => setState(() => _cardMode = !_cardMode),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.goldBright.withValues(alpha: isDark ? 0.25 : 0.18),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: AppColors.goldBright.withValues(alpha: 0.6)),
                  ),
                  child: Text(
                    _cardMode ? 'ดูแบบตาราง' : 'ดูแบบการ์ด',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? AppColors.goldDark : AppColors.onGold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (_cardMode) _buildCards(cs, isDark, headers, rows) else _buildScrollTable(cs, isDark, headers, rows),
        ],
      ),
    );
  }

  Widget _buildScrollTable(
    ColorScheme cs,
    bool isDark,
    List<String> headers,
    List<List<String>> rows,
  ) {
    final widths = <int, TableColumnWidth>{
      for (var c = 0; c < headers.length; c++) c: FixedColumnWidth(_colWidth(headers[c], c)),
    };
    final headBg = isDark ? cs.primary.withValues(alpha: 0.18) : AppColors.greenTint;
    final altBg = isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.18) : const Color(0xFFFAFBF8);

    return Container(
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Scrollbar(
        thumbVisibility: true,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
            columnWidths: widths,
            defaultVerticalAlignment: TableCellVerticalAlignment.top,
            border: TableBorder(
              horizontalInside: BorderSide(color: cs.outlineVariant, width: 0.8),
              verticalInside: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5), width: 0.6),
            ),
            children: [
              TableRow(
                decoration: BoxDecoration(color: headBg),
                children: [
                  for (final h in headers)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      child: _renderCellContent(cs, h, isHeader: true),
                    ),
                ],
              ),
              for (var r = 0; r < rows.length; r++)
                TableRow(
                  decoration: BoxDecoration(color: r.isOdd ? altBg : cs.surface),
                  children: [
                    for (var c = 0; c < headers.length; c++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                        child: _renderCellContent(cs, rows[r][c]),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCards(
    ColorScheme cs,
    bool isDark,
    List<String> headers,
    List<List<String>> rows,
  ) {
    return Column(
      children: [
        for (var r = 0; r < rows.length; r++)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: isDark ? cs.surfaceContainerHighest.withValues(alpha: 0.22) : const Color(0xFFFAFBF8),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < headers.length; c++)
                  if (rows[r][c].trim().isNotEmpty && rows[r][c].trim() != '-')
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 92,
                            child: Text(
                              headers[c].replaceAll('**', ''),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: cs.primary,
                                height: 1.4,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(child: _renderCellContent(cs, rows[r][c])),
                        ],
                      ),
                    ),
              ],
            ),
          ),
      ],
    );
  }
}
