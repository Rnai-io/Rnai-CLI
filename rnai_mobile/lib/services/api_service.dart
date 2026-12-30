// lib/services/api_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// สถานะการเชื่อมต่อเซิร์ฟเวอร์
enum ServerState { online, needsCode, offline }

class ApiService {
  static const String _keyBaseUrl = 'rnai_scholar_base_url';
  static const String _keyAccessCode = 'rnai_scholar_access_code';
  static const String _keyStudentId = 'rnai_scholar_student_id';
  static const String _keyDeviceId = 'rnai_scholar_device_id';

  /// ลิงก์สาธารณะผ่าน Tailscale Funnel — ใช้ได้ทั้งในบ้านและนอกบ้าน ไม่ต้องลง Tailscale
  static const String publicUrl = 'https://thailife.tail45d319.ts.net/scholar';

  /// ในวงแลนบ้าน (Proxmox VM 100 · ubuntu-lab)
  static const String lanUrl = 'http://192.168.1.221:8767';

  static String get defaultUrl => publicUrl;

  static String generateSessionId() {
    final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
    final rnd = math.Random().nextInt(0xFFFFFF).toRadixString(36).padLeft(4, '0');
    return 'mob-$ts-$rnd';
  }

  String _baseUrl = defaultUrl;
  String _accessCode = '';
  String _studentId = '';
  String _deviceId = '';
  ServerState _state = ServerState.offline;
  bool _streamSupported = true;

  String get baseUrl => _baseUrl;
  String get accessCode => _accessCode;
  String get studentId => _studentId;
  String get deviceId => _deviceId;
  ServerState get state => _state;
  bool get isOnline => _state == ServerState.online;
  bool get needsCode => _state == ServerState.needsCode;

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _baseUrl = prefs.getString(_keyBaseUrl) ?? defaultUrl;
    _accessCode = prefs.getString(_keyAccessCode) ?? '';
    _studentId = prefs.getString(_keyStudentId) ?? '';
    var dev = prefs.getString(_keyDeviceId) ?? '';
    if (dev.isEmpty) {
      final rnd = math.Random().nextInt(0x7FFFFFFF).toRadixString(36);
      final ts = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
      dev = 'ios-$ts-$rnd';
      await prefs.setString(_keyDeviceId, dev);
    }
    _deviceId = dev;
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

  Future<void> setStudentId(String id) async {
    _studentId = id.trim();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStudentId, _studentId);
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json; charset=utf-8',
        'Accept': 'application/json',
        if (_accessCode.isNotEmpty) 'X-Access-Code': _accessCode,
        if (_studentId.isNotEmpty) 'X-Student-Id': _studentId,
        if (_deviceId.isNotEmpty) 'X-Device-Id': _deviceId,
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
    final body = jsonEncode({
      'message': message,
      'history': history,
      'client': 'mobile',
      if (_studentId.isNotEmpty) 'student_id': _studentId,
      if (_deviceId.isNotEmpty) 'device_id': _deviceId,
    });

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

  /// แชทแบบ streaming — ส่งเหตุการณ์ทีละตัวทันทีที่เซิร์ฟเวอร์ส่งมา
  /// {'type': 'status'|'delta'|'reset'|'done'|'error', ...}
  /// เมื่อผิดพลาดจะส่ง {'type': 'error', 'error': ..., 'kind': 'auth'|'rate'|'server'|'timeout'|'network'}
  /// ถ้าเซิร์ฟเวอร์ยังเป็นรุ่นเก่า (ไม่มี /chat/stream) จะถอยไปใช้ sendScholarChat แล้วส่งผลเป็น done
  Stream<Map<String, dynamic>> streamScholarChat(
    String message, {
    String sessionId = 'mobile-default',
    List<Map<String, String>> history = const [],
  }) async* {
    if (!_streamSupported) {
      final r = await sendScholarChat(message, sessionId: sessionId, history: history);
      yield r.containsKey('error') ? {'type': 'error', ...r} : {'type': 'done', ...r};
      return;
    }
    final client = http.Client();
    try {
      final req = http.Request('POST', Uri.parse('$_baseUrl/api/scholar/chat/stream'))
        ..headers.addAll({..._headers, 'Accept': 'application/x-ndjson', 'X-Session-ID': sessionId})
        ..body = jsonEncode({'message': message, 'history': history});

      final http.StreamedResponse res;
      try {
        res = await client.send(req).timeout(const Duration(seconds: 30));
      } on TimeoutException {
        yield {'type': 'error', 'error': 'เซิร์ฟเวอร์ใช้เวลานานเกินไป', 'kind': 'timeout'};
        return;
      }

      if (res.statusCode == 404) {
        _streamSupported = false;
        final r = await sendScholarChat(message, sessionId: sessionId, history: history);
        yield r.containsKey('error') ? {'type': 'error', ...r} : {'type': 'done', ...r};
        return;
      }
      if (res.statusCode == 401) {
        _state = ServerState.needsCode;
        yield {'type': 'error', 'error': 'ต้องใส่รหัสเข้าใช้', 'kind': 'auth'};
        return;
      }
      if (res.statusCode == 429) {
        yield {'type': 'error', 'error': 'ถามถี่เกินไป กรุณารอสักครู่แล้วลองใหม่', 'kind': 'rate'};
        return;
      }
      if (res.statusCode != 200) {
        yield {'type': 'error', 'error': 'เซิร์ฟเวอร์ส่งสถานะ ${res.statusCode}', 'kind': 'server'};
        return;
      }

      _state = ServerState.online;
      // เซิร์ฟเวอร์ส่ง ping ทุก 10 วินาที — เงียบเกิน 90 วินาทีถือว่าการเชื่อมต่อค้าง
      final lines = res.stream
          .timeout(const Duration(seconds: 90))
          .transform(utf8.decoder)
          .transform(const LineSplitter());
      var finished = false;
      await for (final line in lines) {
        if (line.trim().isEmpty) continue;
        final ev = jsonDecode(line) as Map<String, dynamic>;
        final type = ev['type'];
        if (type == 'ping') continue;
        if (type == 'error') {
          finished = true;
          yield {...ev, 'kind': 'server'};
          break;
        }
        yield ev;
        if (type == 'done') {
          finished = true;
          break;
        }
      }
      if (!finished) {
        yield {'type': 'error', 'error': 'การเชื่อมต่อขาดก่อนตอบจบ', 'kind': 'network'};
      }
    } on TimeoutException {
      yield {'type': 'error', 'error': 'เซิร์ฟเวอร์เงียบนานเกินไป', 'kind': 'timeout'};
    } catch (e) {
      _state = ServerState.offline;
      yield {'type': 'error', 'error': 'เชื่อมต่อเซิร์ฟเวอร์ไม่ได้ ($e)', 'kind': 'network'};
    } finally {
      client.close();
    }
  }

  /// ดึงรายการประวัติบทสนทนา (เฉพาะของผู้ใช้คนนี้ ข้ามเครื่อง iPhone ↔ WebApp)
  Future<List<Map<String, dynamic>>> getSessions() async {
    final uri = Uri.parse('$_baseUrl/api/scholar/sessions');
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final raw = jsonDecode(utf8.decode(res.bodyBytes)) as List<dynamic>;
        return raw.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {}
    return [];
  }

  /// โหลดข้อความทั้งหมดในเซสชันที่เลือก
  Future<Map<String, dynamic>?> loadSession(String sessionId) async {
    final uri = Uri.parse('$_baseUrl/api/scholar/sessions/${Uri.encodeComponent(sessionId)}');
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        return jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      }
    } catch (_) {}
    return null;
  }

  /// ลบเซสชันสนทนา 1 รายการ
  Future<bool> deleteSession(String sessionId) async {
    final uri = Uri.parse('$_baseUrl/api/scholar/sessions/${Uri.encodeComponent(sessionId)}');
    try {
      final res = await http.delete(uri, headers: _headers).timeout(const Duration(seconds: 8));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// ลบข้อมูลประวัติทั้งหมดของผู้ใช้คนนี้บนเซิร์ฟเวอร์ (ตามนโยบายความเป็นส่วนตัว)
  Future<bool> deleteAllMyData() async {
    final uri = Uri.parse('$_baseUrl/api/scholar/user/data');
    try {
      final res = await http.delete(uri, headers: _headers).timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// ดึงรายการวิจัยที่บันทึกไว้ (Shortlist เฉพาะของผู้ใช้คนนี้)
  Future<List<Map<String, dynamic>>> getShortlist() async {
    final uri = Uri.parse('$_baseUrl/api/scholar/shortlist');
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final d = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        final raw = d['items'] as List<dynamic>? ?? [];
        return raw.whereType<Map<String, dynamic>>().toList();
      }
    } catch (_) {}
    return [];
  }

  /// ดึงรายการโครงการวิจัย (มาตรฐาน + โครงการของผู้ใช้คนนี้)
  Future<Map<String, List<Map<String, dynamic>>>> getProjects() async {
    final uri = Uri.parse('$_baseUrl/api/scholar/projects');
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        final d = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
        return {
          'standard': (d['standard'] as List<dynamic>? ?? []).whereType<Map<String, dynamic>>().toList(),
          'custom': (d['custom'] as List<dynamic>? ?? []).whereType<Map<String, dynamic>>().toList(),
        };
      }
    } catch (_) {}
    return {'standard': [], 'custom': []};
  }
}
