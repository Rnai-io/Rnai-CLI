// lib/services/api_service.dart
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// สถานะการเชื่อมต่อเซิร์ฟเวอร์
enum ServerState { online, needsCode, offline }

class ApiService {
  static const String _keyBaseUrl = 'rnai_scholar_base_url';
  static const String _keyAccessCode = 'rnai_scholar_access_code';

  /// ลิงก์สาธารณะผ่าน Tailscale Funnel — ใช้ได้ทั้งในบ้านและนอกบ้าน ไม่ต้องลง Tailscale
  static const String publicUrl = 'https://thailife.tail45d319.ts.net/scholar';

  /// ในวงแลนบ้าน (Proxmox VM 100 · ubuntu-lab)
  static const String lanUrl = 'http://192.168.1.221:8767';

  static String get defaultUrl => publicUrl;

  String _baseUrl = defaultUrl;
  String _accessCode = '';
  ServerState _state = ServerState.offline;

  String get baseUrl => _baseUrl;
  String get accessCode => _accessCode;
  ServerState get state => _state;
  bool get isOnline => _state == ServerState.online;
  bool get needsCode => _state == ServerState.needsCode;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _baseUrl = prefs.getString(_keyBaseUrl) ?? defaultUrl;
    _accessCode = prefs.getString(_keyAccessCode) ?? '';
    await checkStatus();
  }

  Future<void> setBaseUrl(String url) async {
    _baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyBaseUrl, _baseUrl);
  }

  Future<void> setAccessCode(String code) async {
    _accessCode = code.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAccessCode, _accessCode);
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'application/json',
        if (_accessCode.isNotEmpty) 'X-Access-Code': _accessCode,
      };

  /// ตรวจว่าเซิร์ฟเวอร์ตอบ และรหัสเข้าใช้ถูกต้องหรือไม่
  Future<ServerState> checkStatus() async {
    try {
      final uri = Uri.parse('$_baseUrl/api/scholar/status');
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) {
        _state = ServerState.offline;
      } else {
        final d = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final required = d['auth_required'] == true;
        final authorized = d['authorized'] != false;
        _state = (required && !authorized) ? ServerState.needsCode : ServerState.online;
      }
    } catch (_) {
      _state = ServerState.offline;
    }
    return _state;
  }

  /// ส่งข้อความคุยกับผู้ช่วยสืบค้น (Rnai Scholar Assistant)
  /// คืน {'reply': ...} เมื่อสำเร็จ หรือ {'error': ..., 'kind': 'auth'|'rate'|'server'|'timeout'|'network'}
  Future<Map<String, dynamic>> sendScholarChat(
    String message, {
    String sessionId = 'mobile-default',
    List<Map<String, String>> history = const [],
  }) async {
    final uri = Uri.parse('$_baseUrl/api/scholar/chat');
    final body = jsonEncode({'message': message, 'history': history});

    try {
      final res = await http
          .post(uri, headers: {..._headers, 'X-Session-ID': sessionId}, body: body)
          .timeout(const Duration(seconds: 300)); // CPU ตอบช้า รอได้ถึง 5 นาที

      if (res.statusCode == 200) {
        _state = ServerState.online;
        return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      }
      if (res.statusCode == 401) {
        _state = ServerState.needsCode;
        return {'error': 'ต้องใส่รหัสเข้าใช้', 'kind': 'auth'};
      }
      if (res.statusCode == 429) {
        return {'error': 'ถามถี่เกินไป กรุณารอสักครู่แล้วลองใหม่', 'kind': 'rate'};
      }
      return {'error': 'เซิร์ฟเวอร์ส่งสถานะ ${res.statusCode}', 'kind': 'server'};
    } on TimeoutException {
      // เซิร์ฟเวอร์ยังออนไลน์ แค่ตอบช้าเกินเวลา — ไม่ใช่ออฟไลน์
      return {'error': 'เซิร์ฟเวอร์ใช้เวลานานเกินไป', 'kind': 'timeout'};
    } catch (e) {
      _state = ServerState.offline;
      return {'error': 'เชื่อมต่อเซิร์ฟเวอร์ไม่ได้ ($e)', 'kind': 'network'};
    }
  }

  /// ดึงรายการประวัติบทสนทนา
  Future<List<dynamic>> getSessions() async {
    final uri = Uri.parse('$_baseUrl/api/scholar/sessions');
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 5));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
      }
    } catch (_) {}
    return [];
  }
}
