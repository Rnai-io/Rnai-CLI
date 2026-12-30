// lib/widgets/settings_dialog.dart
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class SettingsDialog extends StatefulWidget {
  final ApiService apiService;
  const SettingsDialog({super.key, required this.apiService});

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _codeCtrl;
  bool _testing = false;
  bool _showCode = false;
  ServerState? _result;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.apiService.baseUrl);
    _codeCtrl = TextEditingController(text: widget.apiService.accessCode);
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    setState(() {
      _testing = true;
      _result = null;
    });
    await widget.apiService.setBaseUrl(_urlCtrl.text);
    await widget.apiService.setAccessCode(_codeCtrl.text);
    final state = await widget.apiService.checkStatus();
    if (mounted) {
      setState(() {
        _testing = false;
        _result = state;
      });
    }
  }

  Future<void> _openExternalUrl(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  Widget _preset(String label, String url, IconData icon) {
    final selected = _urlCtrl.text.trim() == url;
    return ChoiceChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => setState(() => _urlCtrl.text = url),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    Widget? resultLine;
    if (_result != null) {
      final (IconData icon, Color color, String text) = switch (_result!) {
        ServerState.online => (Icons.check_circle_rounded, cs.primary, 'เชื่อมต่อสำเร็จ พร้อมใช้งาน'),
        ServerState.needsCode => (Icons.lock_rounded, AppColors.goldBright, 'เชื่อมต่อได้ แต่รหัสเข้าใช้ไม่ถูกต้อง'),
        ServerState.offline => (Icons.error_rounded, cs.error, 'เชื่อมต่อไม่สำเร็จ ตรวจที่อยู่เซิร์ฟเวอร์'),
      };
      resultLine = Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, color: color, fontSize: 14))),
        ],
      );
    }

    return AlertDialog(
      titlePadding: EdgeInsets.zero,
      title: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
        decoration: const BoxDecoration(
          gradient: AppColors.headerGradient,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          border: Border(bottom: BorderSide(color: AppColors.goldBright, width: 3)),
        ),
        child: const Row(
          children: [
            Icon(Icons.tune_rounded, color: Colors.white),
            SizedBox(width: 10),
            Text('ตั้งค่าการเชื่อมต่อ',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white)),
          ],
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 4),
            const Text('เซิร์ฟเวอร์', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _preset('สาธารณะ', ApiService.publicUrl, Icons.public_rounded),
                _preset('ในบ้าน (LAN)', ApiService.lanUrl, Icons.home_rounded),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _urlCtrl,
              keyboardType: TextInputType.url,
              autocorrect: false,
              style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.link_rounded),
                hintText: 'https://…/scholar',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            const Text('รหัสเข้าใช้', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 8),
            TextField(
              controller: _codeCtrl,
              obscureText: !_showCode,
              autocorrect: false,
              enableSuggestions: false,
              style: const TextStyle(fontSize: 16, letterSpacing: 1.2),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.key_rounded),
                hintText: 'ได้รับจากผู้ดูแลระบบ',
                suffixIcon: IconButton(
                  icon: Icon(_showCode ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                  onPressed: () => setState(() => _showCode = !_showCode),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text('ไม่มีรหัสก็ยังค้นทำเนียบและคู่มือในเครื่องได้ตามปกติ',
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
            const SizedBox(height: 16),
            if (resultLine != null) ...[resultLine, const SizedBox(height: 12)],
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _testing ? null : _saveAndTest,
                icon: _testing
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.wifi_tethering_rounded),
                label: const Text('บันทึกและทดสอบ'),
              ),
            ),
            const Divider(height: 28),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openExternalUrl('${ApiService.publicUrl}/privacy'),
                  icon: const Icon(Icons.privacy_tip_outlined, size: 16),
                  label: const Text('นโยบายความเป็นส่วนตัว', style: TextStyle(fontSize: 12.5)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openExternalUrl('${ApiService.publicUrl}/support'),
                  icon: const Icon(Icons.help_outline_rounded, size: 16),
                  label: const Text('ช่วยเหลือ / ติดต่อผู้พัฒนา', style: TextStyle(fontSize: 12.5)),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'STOU Helper v1.1.0 · คลังในเครื่อง 872 เรื่อง · คู่มือ 83 เรื่อง\nเครื่องมือเพื่อการวิจัยและสืบค้นบัณฑิตศึกษา (คำตอบจาก AI ควรตรวจสอบกับเอกสารต้นฉบับ)',
              style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant, height: 1.45),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('ปิด')),
      ],
    );
  }
}
