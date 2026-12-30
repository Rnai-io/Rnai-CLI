// lib/screens/chat_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/guide_doc.dart';
import '../models/scholar_record.dart';
import '../services/api_service.dart';
import '../services/archive_service.dart';
import '../services/guide_service.dart';
import '../theme/app_theme.dart';
import '../widgets/markdown_table_view.dart';

class ChatScreen extends StatefulWidget {
  final ApiService apiService;
  const ChatScreen({super.key, required this.apiService});

  @override
  State<ChatScreen> createState() => ChatScreenState();
}

class _Suggestion {
  final IconData icon;
  final String label;
  final String prompt;
  const _Suggestion(this.icon, this.label, this.prompt);
}

class ChatScreenState extends State<ChatScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final ArchiveService _archive = ArchiveService();
  final GuideService _guide = GuideService();
  final SpeechToText _speech = SpeechToText();

  final List<Map<String, dynamic>> _messages = [];
  String _sessionId = ApiService.generateSessionId();
  bool _isBusy = false;
  bool _speechReady = false;
  bool _isListening = false;
  String? _speechLocaleId;
  String _speechBaseText = '';
  double _soundLevel = 0.0;
  static const _defaultStatus = 'กำลังส่งคำถาม…';
  String _status = _defaultStatus;

  static const _suggestions = [
    _Suggestion(Icons.person_search_outlined, 'งานวิจัยของ ดร.ศันสนีย์',
        'ขอตารางรายชื่อผลงานวิจัยของอาจารย์ที่ปรึกษา ศันสนีย์ สังสรรค์อนันต์ ทั้งหมด'),
    _Suggestion(Icons.route_outlined, 'ขั้นตอนทำวิทยานิพนธ์/IS',
        'ขั้นตอนการทำวิทยานิพนธ์และการศึกษาค้นคว้าอิสระของ มสธ. มีลำดับขั้นตอนอย่างไร'),
    _Suggestion(Icons.translate_rounded, 'เกณฑ์ภาษาอังกฤษ ป.โท/เอก',
        'เกณฑ์มาตรฐานความรู้ภาษาอังกฤษสำหรับปริญญาโทและปริญญาเอกของ มสธ. ต้องใช้คะแนนเท่าไหร่'),
    _Suggestion(Icons.compare_arrows_rounded, 'ป.โท แผน ก กับ แผน ข',
        'โครงสร้างหลักสูตรปริญญาโท แผน ก กับ แผน ข ต่างกันอย่างไร'),
  ];

  @override
  void initState() {
    super.initState();
    _archive.loadArchive();
    _guide.loadGuide();
  }

  @override
  void dispose() {
    _speech.stop();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleListening() async {
    if (_isBusy) return;
    HapticFeedback.lightImpact();

    if (_isListening) {
      await _stopListening();
      return;
    }

    if (!_speechReady) {
      final available = await _speech.initialize(
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' || status == 'notListening') {
            setState(() {
              _isListening = false;
              _soundLevel = 0.0;
            });
          }
        },
        onError: (err) {
          if (!mounted) return;
          setState(() {
            _isListening = false;
            _soundLevel = 0.0;
          });
          final msg = err.errorMsg.toLowerCase();
          if (msg.contains('permission') || msg.contains('denied')) {
            _showVoiceNotice('กรุณาอนุญาตสิทธิ์ "ไมโครโฟน" และ "การรู้จำเสียงพูด" ในการตั้งค่าเครื่อง');
          } else if (!msg.contains('no_match') && !msg.contains('timeout')) {
            _showVoiceNotice('ไม่สามารถรับเสียงได้ชั่วคราว กรุณาลองใหม่อีกครั้ง');
          }
        },
      );

      if (!available) {
        if (mounted) {
          _showVoiceNotice('อุปกรณ์นี้ไม่รองรับการพิมพ์ด้วยเสียง หรือยังไม่ได้เปิดสิทธิ์ไมโครโฟนในการตั้งค่า');
        }
        return;
      }

      _speechReady = true;
      try {
        final locales = await _speech.locales();
        final thai = locales.where((l) => l.localeId.toLowerCase().startsWith('th')).toList();
        if (thai.isNotEmpty) {
          _speechLocaleId = thai.first.localeId;
        } else {
          final sys = await _speech.systemLocale();
          _speechLocaleId = sys?.localeId;
        }
      } catch (_) {
        _speechLocaleId = 'th_TH';
      }
    }

    _speechBaseText = _msgCtrl.text.trim();
    setState(() {
      _isListening = true;
      _soundLevel = 0.0;
    });

    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: _speechLocaleId ?? 'th_TH',
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 4),
        partialResults: true,
        cancelOnError: false,
        listenMode: ListenMode.dictation,
      ),
      onSoundLevelChange: (level) {
        if (!mounted || !_isListening) return;
        setState(() => _soundLevel = level.clamp(0.0, 10.0));
      },
      onResult: (result) {
        if (!mounted) return;
        final spoken = result.recognizedWords.trim();
        final combined = _speechBaseText.isEmpty
            ? spoken
            : (spoken.isEmpty ? _speechBaseText : '$_speechBaseText $spoken');
        _msgCtrl.value = TextEditingValue(
          text: combined,
          selection: TextSelection.collapsed(offset: combined.length),
        );
        if (result.finalResult) {
          setState(() {
            _isListening = false;
            _soundLevel = 0.0;
          });
        }
      },
    );
  }

  Future<void> _stopListening() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) {
        setState(() {
          _isListening = false;
          _soundLevel = 0.0;
        });
      }
    }
  }

  void _showVoiceNotice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
  }

  bool get _isStreaming => _messages.isNotEmpty && _messages.last['streaming'] == true;

  Future<void> _sendMessage([String? textToSend]) async {
    if (_isListening) {
      await _stopListening();
      if (!mounted) return;
    }
    final text = (textToSend ?? _msgCtrl.text).trim();
    if (text.isEmpty || _isBusy) return;

    _msgCtrl.clear();
    FocusScope.of(context).unfocus();
    // เก็บประวัติก่อนเพิ่มข้อความใหม่ เพื่อไม่ให้ส่งคำถามซ้ำสองรอบเข้า API
    final priorHistory = _messages
        .where((m) => m['streaming'] != true)
        .map((m) => {'role': m['role'] as String, 'content': m['content'] as String})
        .toList();
    final hist = priorHistory.length > 8 ? priorHistory.sublist(priorHistory.length - 8) : priorHistory;

    setState(() {
      _messages.add({'role': 'user', 'content': text});
      _isBusy = true;
    });
    _scrollToBottom();

    Map<String, dynamic>? live; // บับเบิลคำตอบที่กำลัง stream อยู่
    Map<String, dynamic> resp = {'error': 'ไม่มีคำตอบ', 'kind': 'server'};

    await for (final ev in widget.apiService.streamScholarChat(text, sessionId: _sessionId, history: hist)) {
      if (!mounted) return;
      final type = ev['type'];
      if (type == 'status' && live == null) {
        setState(() => _status = ev['text'] as String? ?? _status);
      } else if (type == 'delta') {
        setState(() {
          if (live == null) {
            live = {'role': 'assistant', 'content': '', 'streaming': true};
            _messages.add(live!);
          }
          live!['content'] = (live!['content'] as String) + (ev['text'] as String? ?? '');
        });
        _scrollToBottom();
      } else if (type == 'reset') {
        setState(() {
          if (live != null) _messages.remove(live);
          live = null;
        });
      } else if (type == 'done') {
        resp = ev;
      } else if (type == 'error') {
        resp = ev;
      }
    }

    if (!mounted) return;
    setState(() {
      _isBusy = false;
      _status = _defaultStatus;
      if (live != null) {
        if (resp.containsKey('reply')) {
          // แทนด้วยข้อความสุดท้ายที่เซิร์ฟเวอร์กรองแล้ว
          live!['content'] = resp['reply'] ?? live!['content'];
          live!.remove('streaming');
          return;
        }
        // การเชื่อมต่อขาดกลางคำตอบ — เก็บส่วนที่ได้ไว้ แล้วบอกผู้ใช้
        _messages.remove(live);
        final partial = live!['content'] as String;
        if (partial.trim().isNotEmpty) {
          _messages.add({
            'role': 'assistant',
            'content': '$partial\n\n_(การเชื่อมต่อขาดก่อนตอบจบ — ส่งคำถามใหม่ได้)_',
          });
          return;
        }
      }
      final kind = resp['kind'];
      if (kind == 'auth') {
        _messages.add({
          'role': 'assistant',
          'content': '🔒 **ต้องใส่รหัสเข้าใช้** — แตะปุ่มตั้งค่า (มุมขวาบน) แล้วใส่รหัสที่ได้รับจากผู้ดูแลระบบ\n\n'
              'ระหว่างนี้ระบบค้นจากคลังในเครื่องให้ก่อน:\n\n${_offlineAnswer(text)}',
          'offline': true,
        });
      } else if (kind == 'timeout') {
        _messages.add({
          'role': 'assistant',
          'content': '⏳ **เซิร์ฟเวอร์ใช้เวลาประมวลผลนานเกิน 5 นาที** (เซิร์ฟเวอร์ยังออนไลน์อยู่) '
              'ลองถามให้สั้นและเจาะจงขึ้น หรือขอรายชื่อผลงานตามชื่ออาจารย์ซึ่งตอบได้ทันที\n\n'
              'ระหว่างนี้ผลจากคลังในเครื่อง:\n\n${_offlineAnswer(text, header: false)}',
          'offline': true,
        });
      } else if (kind == 'rate') {
        _messages.add({'role': 'assistant', 'content': '⏳ ${resp['error']}', 'offline': true});
      } else if (resp['kind'] == 'server') {
        // เซิร์ฟเวอร์ยังออนไลน์ แต่ตอบผิดพลาด — บอกตรง ๆ ไม่ใช่ "เชื่อมต่อไม่ได้"
        _messages.add({
          'role': 'assistant',
          'content': '**เซิร์ฟเวอร์ตอบผิดพลาด** — ${resp['error'] ?? ''}'
              '${resp['detail'] != null ? '\n\n`${resp['detail']}`' : ''}\n\n'
              'ระหว่างนี้ผลจากคลังในเครื่อง:\n\n${_offlineAnswer(text, header: false)}',
          'offline': true,
        });
      } else if (resp.containsKey('error')) {
        _messages.add({'role': 'assistant', 'content': _offlineAnswer(text), 'offline': true});
      } else {
        _messages.add({'role': 'assistant', 'content': resp['reply'] ?? '(ไม่มีคำตอบ)'});
      }
    });
    _scrollToBottom();
  }

  // ───────────── โหมดออฟไลน์: ค้นจากคลังในเครื่องแทน AI ─────────────
  // ภาษาไทยไม่มีช่องว่างระหว่างคำ จึงเทียบด้วยชุดอักษร 3 ตัวติดกัน (trigram)
  Set<String> _grams(String s) {
    final t = s.toLowerCase().replaceAll(RegExp(r'[\s\.\,\?\!\(\)\"“”:/]+'), '');
    final out = <String>{};
    for (var i = 0; i + 3 <= t.length; i++) {
      out.add(t.substring(i, i + 3));
    }
    return out;
  }

  static final _stopGrams = <String>{
    ...['งานวิจัย', 'มสธ', 'อย่างไร', 'ทั้งหมด', 'ของ', 'เรื่อง', 'มีอะไร', 'บ้าง', 'ขอตาราง', 'รายชื่อ', 'ผลงาน']
        .expand((w) => [for (var i = 0; i + 3 <= w.length; i++) w.substring(i, i + 3)]),
  };

  String _offlineAnswer(String question, {bool header = true}) {
    final q = _grams(question)..removeAll(_stopGrams);
    final buf = StringBuffer();
    if (header) {
      buf
        ..writeln('**โหมดออฟไลน์** — ยังเชื่อมต่อเซิร์ฟเวอร์ AI ไม่ได้ ระบบจึงค้นจากคลังในเครื่องแทน')
        ..writeln();
    }

    // ชื่ออาจารย์ที่ปรึกษาในคำถาม → แสดงผลงานจากช่องที่ปรึกษาโดยตรง (ตรงกว่าการเทียบอักษร)
    final allRecs = _archive.search(query: '');
    final cleanQ = question.replaceAll(RegExp(r'(รศ\.|ผศ\.|ศ\.|ดร\.|อ\.|อาจารย์)\s*'), '');
    final advisorNames = <String>{for (final r in allRecs) ...r.advisor}.where((n) {
      if (n.isEmpty) return false;
      if (cleanQ.contains(n)) return true;
      final first = n.split(' ').first;
      return first.length >= 4 && cleanQ.contains(first);
    }).toList();
    if (advisorNames.isNotEmpty && advisorNames.length <= 3) {
      for (final name in advisorNames) {
        final recs = allRecs.where((r) => r.advisor.contains(name)).toList();
        buf.writeln('### ผลงานที่มี $name เป็นอาจารย์ที่ปรึกษา (${recs.length} เรื่อง)');
        for (final r in recs) {
          final link = r.fulltextUrl.isNotEmpty ? ' — [STOUIR](${r.fulltextUrl})' : '';
          buf.writeln('- **${r.titleTh}** (${r.author}, พ.ศ. ${r.yearBe ?? '-'})$link');
        }
        buf.writeln();
      }
      return buf.toString();
    }

    if (q.isEmpty) {
      buf.writeln('กรุณาพิมพ์คำค้นที่เจาะจงขึ้น เช่น ชื่อเรื่อง ชื่ออาจารย์ที่ปรึกษา หรือหัวข้อระเบียบ');
      return buf.toString();
    }

    // คู่มือ OGS
    final docs = _guide.search('');
    final scoredDocs = <MapEntry<int, GuideDoc>>[];
    for (final d in docs) {
      final g = _grams('${d.title} ${d.category} ${d.keyPoints.join(' ')}');
      final score = q.intersection(g).length;
      if (score >= 3) scoredDocs.add(MapEntry(score, d));
    }
    scoredDocs.sort((a, b) => b.key.compareTo(a.key));

    // คลังงานวิจัย
    final recs = _archive.search(query: '');
    final scoredRecs = <MapEntry<int, ScholarRecord>>[];
    for (final r in recs) {
      final g = _grams('${r.titleTh} ${r.author} ${r.advisor.join(' ')} ${r.keywordsTh.join(' ')}');
      final score = q.intersection(g).length;
      if (score >= 4) scoredRecs.add(MapEntry(score, r));
    }
    scoredRecs.sort((a, b) => b.key.compareTo(a.key));

    if (scoredDocs.isEmpty && scoredRecs.isEmpty) {
      buf.writeln('ไม่พบรายการที่ตรงกับคำถามในคลังในเครื่อง ลองค้นเองได้ที่แท็บ **ทำเนียบ** หรือ **คู่มือ**');
      return buf.toString();
    }

    if (scoredDocs.isNotEmpty) {
      buf.writeln('### คู่มือ/ระเบียบที่เกี่ยวข้อง');
      for (final e in scoredDocs.take(3)) {
        final d = e.value;
        final link = d.downloadUrl.isNotEmpty ? ' — [เปิดเอกสาร](${d.downloadUrl})' : '';
        buf.writeln('- **${d.title}**$link');
        if (d.summary.isNotEmpty) {
          final s = d.summary.length > 140 ? '${d.summary.substring(0, 140)}…' : d.summary;
          buf.writeln('  $s');
        }
      }
      buf.writeln();
    }

    if (scoredRecs.isNotEmpty) {
      buf.writeln('### งานวิจัยในคลังที่ใกล้เคียง (${scoredRecs.length} เรื่อง)');
      for (final e in scoredRecs.take(5)) {
        final r = e.value;
        final link = r.fulltextUrl.isNotEmpty ? ' — [STOUIR](${r.fulltextUrl})' : '';
        buf.writeln('- **${r.titleTh}** (${r.author}, พ.ศ. ${r.yearBe ?? '-'})$link');
      }
      if (scoredRecs.length > 5) {
        buf.writeln();
        buf.writeln('ดูรายการทั้งหมดได้ที่แท็บ **ทำเนียบ**');
      }
    }
    return buf.toString();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _newChat() {
    _stopListening();
    setState(() {
      _messages.clear();
      _sessionId = ApiService.generateSessionId();
    });
  }

  /// ให้แท็บ "ประวัติ/ค้น" สั่งเปิดบทสนทนาเดิมขึ้นมาสานต่อในแท็บผู้ช่วยได้ทันที
  void openExternalSession(String sessionId, List<Map<String, dynamic>> messages) {
    _stopListening();
    setState(() {
      _sessionId = sessionId;
      _messages
        ..clear()
        ..addAll(messages);
    });
    _scrollToBottom();
  }

  void startNewChatExternal() => _newChat();

  void askExternal(String prompt) => _sendMessage(prompt);

  Future<void> _openHistorySheet() async {
    if (!widget.apiService.isOnline) {
      _showVoiceNotice('กรุณาเชื่อมต่อเซิร์ฟเวอร์ (ใส่รหัสเข้าใช้ในตั้งค่า) เพื่อดูประวัติแชทที่ซิงค์ไว้');
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _SessionHistorySheet(
        apiService: widget.apiService,
        currentSessionId: _sessionId,
        onSelect: (sid, messages) {
          Navigator.pop(ctx);
          setState(() {
            _sessionId = sid;
            _messages
              ..clear()
              ..addAll(messages);
          });
          _scrollToBottom();
        },
        onNewChat: () {
          Navigator.pop(ctx);
          _newChat();
        },
      ),
    );
  }

  // ───────────────────────── UI ─────────────────────────
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;

    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? _welcome(cs)
              : ListView.builder(
                  controller: _scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
                  itemCount: _messages.length + (_isBusy && !_isStreaming ? 1 : 0),
                  itemBuilder: (ctx, i) {
                    if (i == _messages.length) return _typing(cs);
                    return _bubble(theme, _messages[i]);
                  },
                ),
        ),
        if (_messages.isNotEmpty && !_isBusy) _suggestionStrip(cs),
        _composer(cs),
      ],
    );
  }

  Widget _welcome(ColorScheme cs) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: AppColors.headerGradient,
            borderRadius: BorderRadius.circular(20),
            border: const Border(bottom: BorderSide(color: AppColors.goldBright, width: 3)),
          ),
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ผู้ช่วยสืบค้นบัณฑิตศึกษา มสธ.',
                  style: TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text(
                'ค้นคลัง IS/วิทยานิพนธ์ แขนงเทคโนโลยีและสื่อสารการศึกษา 872 เรื่อง และคู่มือ & หลักสูตร 14 หมวด (83 เรื่อง)',
                style: TextStyle(color: Color(0xFFE8F3EC), fontSize: 14.5, height: 1.6),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text('เริ่มจากคำถามยอดนิยม',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cs.onSurfaceVariant)),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.45,
          children: _suggestions.map((s) => _suggestionTile(cs, s)).toList(),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Icon(Icons.verified_outlined, size: 18, color: cs.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
              child: Text('ตอบจากคลังที่เชื่อมไว้เท่านั้น ถ้าไม่พบจะแจ้งว่าไม่พบ',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _openHistorySheet,
            icon: const Icon(Icons.history_rounded, size: 18),
            label: Text(
              widget.apiService.studentId.isNotEmpty
                  ? 'ประวัติแชทของ ${widget.apiService.studentId} (ซิงค์ข้ามเครื่อง)'
                  : 'เปิดประวัติแชทที่บันทึกไว้',
            ),
          ),
        ),
      ],
    );
  }

  Widget _suggestionTile(ColorScheme cs, _Suggestion s) {
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _sendMessage(s.prompt),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: AppColors.goldBright.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(s.icon, size: 20, color: cs.secondary),
              ),
              const Spacer(),
              Text(s.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, height: 1.35)),
            ],
          ),
        ),
      ),
    );
  }

  /// กัน iOS CoreText สลับไปใช้ฟอนต์ AppleColorEmoji กลางข้อความไทย (แก้ไว้ใน 74425e3 แล้วหายไปตอนเขียนหน้านี้ใหม่)
  static final _emoji = RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}]\s?', unicode: true);
  String _cleanMarkdownContent(String text) => text.isEmpty ? text : text.replaceAll(_emoji, '');

  Widget _bubble(ThemeData theme, Map<String, dynamic> m) {
    final cs = theme.colorScheme;
    final isUser = m['role'] == 'user';
    final isOffline = m['offline'] == true;
    final maxW = MediaQuery.of(context).size.width * (isUser ? 0.8 : 0.92);

    if (isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12, left: 40),
          constraints: BoxConstraints(maxWidth: maxW),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
          decoration: BoxDecoration(
            color: cs.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(4),
            ),
          ),
          child: SelectableText(
            m['content'] ?? '',
            style: TextStyle(fontSize: 14.5, height: 1.5, color: cs.onPrimary),
          ),
        ),
      );
    }

    final body = TextStyle(
        fontSize: 14, height: 1.6, color: cs.onSurface, fontFamilyFallback: AppTheme.thaiFontFallbacks);
    final cleanedContent = _cleanMarkdownContent(m['content'] ?? '');
    final segments = splitMarkdownWithTables(cleanedContent);
    final mdStyle = MarkdownStyleSheet.fromTheme(theme).copyWith(
      p: body,
      listBullet: body,
      // เลขข้อสองหลัก ("18.") ต้องมีที่พอ — ค่าเดิม 24 ทำให้เลขถูกตัดขึ้นบรรทัดใหม่
      listIndent: 32,
      strong: body.copyWith(fontWeight: FontWeight.w700),
      h1: body.copyWith(fontSize: 16.5, fontWeight: FontWeight.w800, color: cs.primary),
      h2: body.copyWith(fontSize: 15.5, fontWeight: FontWeight.w800, color: cs.primary),
      h3: body.copyWith(fontSize: 14.8, fontWeight: FontWeight.w800, color: cs.primary, height: 1.5),
      a: TextStyle(color: cs.primary, fontWeight: FontWeight.w700, decoration: TextDecoration.underline),
      tableBody: TextStyle(fontSize: 13, color: cs.onSurface),
      tableHead: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: cs.primary),
      blockSpacing: 8,
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        constraints: BoxConstraints(maxWidth: maxW),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(4),
            topRight: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(18),
          ),
          border: Border.all(color: isOffline ? AppColors.goldBright.withValues(alpha: 0.6) : cs.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(isOffline ? Icons.cloud_off_rounded : Icons.auto_awesome_rounded,
                    size: 15, color: isOffline ? AppColors.goldBright : cs.primary),
                const SizedBox(width: 5),
                Text(isOffline ? 'ผู้ช่วยสืบค้น · ออฟไลน์' : 'ผู้ช่วยสืบค้น',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isOffline ? cs.secondary : cs.primary)),
              ],
            ),
            const SizedBox(height: 6),
            ...segments.map((seg) {
              if (seg.table != null) {
                return StouMarkdownTableView(table: seg.table!);
              }
              return MarkdownBody(
                data: seg.markdown ?? '',
                selectable: true,
                styleSheet: mdStyle,
                onTapLink: (text, href, title) {
                  if (href != null && href.isNotEmpty) {
                    launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
                  }
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  Widget _typing(ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, left: 4),
      child: Row(
        children: [
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2.2, color: cs.primary)),
          const SizedBox(width: 10),
          Text(_status, style: TextStyle(fontSize: 14, color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }

  // ชิปคำถามแนะนำ (แสดงหลังเริ่มสนทนา) + ปุ่มสนทนาใหม่
  Widget _suggestionStrip(ColorScheme cs) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          ActionChip(
            avatar: const Icon(Icons.add_comment_outlined, size: 18),
            label: const Text('สนทนาใหม่'),
            onPressed: _newChat,
          ),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: ActionChip(
              avatar: Icon(Icons.history_rounded, size: 18, color: cs.primary),
              label: const Text('ประวัติแชท'),
              onPressed: _openHistorySheet,
            ),
          ),
          ..._suggestions.map((s) => Padding(
                padding: const EdgeInsets.only(left: 8),
                child: ActionChip(
                  avatar: Icon(s.icon, size: 18, color: cs.secondary),
                  label: Text(s.label),
                  onPressed: () => _sendMessage(s.prompt),
                ),
              )),
        ],
      ),
    );
  }

  Widget _composer(ColorScheme cs) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border(top: BorderSide(color: cs.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_isListening)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFD93025).withValues(alpha: isDark ? 0.22 : 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFD93025).withValues(alpha: 0.45)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD93025),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFD93025).withValues(alpha: 0.5),
                          blurRadius: 4 + _soundLevel,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'กำลังฟังเสียงพูด (ไทย/อังกฤษ)… พูดคำถามได้เลย',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB3261E),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _stopListening,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFB3261E),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('หยุด', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _msgCtrl,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  style: const TextStyle(fontSize: 15.5),
                  decoration: InputDecoration(
                    hintText: _isListening ? 'กำลังรับเสียงพูด…' : 'ถามเรื่องงานวิจัยหรือระเบียบ…',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(26)),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide(
                        color: _isListening ? const Color(0xFFD93025) : cs.outlineVariant,
                        width: _isListening ? 1.8 : 1.0,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(26),
                      borderSide: BorderSide(
                        color: _isListening ? const Color(0xFFD93025) : AppColors.goldBright,
                        width: 2,
                      ),
                    ),
                  ),
                  onSubmitted: (_) => _sendMessage(),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 48,
                height: 48,
                child: IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: _isListening
                        ? const Color(0xFFD93025)
                        : cs.primary.withValues(alpha: isDark ? 0.25 : 0.12),
                    foregroundColor: _isListening ? Colors.white : cs.primary,
                    side: BorderSide(
                      color: _isListening
                          ? const Color(0xFFD93025)
                          : cs.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  tooltip: _isListening ? 'หยุดฟังเสียง' : 'พูดคำถามด้วยไมโครโฟน',
                  icon: Icon(_isListening ? Icons.stop_rounded : Icons.mic_rounded, size: 22),
                  onPressed: _isBusy ? null : _toggleListening,
                ),
              ),
              const SizedBox(width: 6),
              SizedBox(
                width: 50,
                height: 50,
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.goldBright,
                    foregroundColor: AppColors.onGold,
                    disabledBackgroundColor: cs.outlineVariant,
                  ),
                  tooltip: 'ส่ง',
                  icon: const Icon(Icons.send_rounded, size: 22),
                  onPressed: _isBusy ? null : () => _sendMessage(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// หน้าต่างแสดงประวัติบทสนทนาของนักศึกษา (ซิงค์ข้ามเครื่อง iPhone ↔ WebApp)
class _SessionHistorySheet extends StatefulWidget {
  final ApiService apiService;
  final String currentSessionId;
  final void Function(String sessionId, List<Map<String, dynamic>> messages) onSelect;
  final VoidCallback onNewChat;

  const _SessionHistorySheet({
    required this.apiService,
    required this.currentSessionId,
    required this.onSelect,
    required this.onNewChat,
  });

  @override
  State<_SessionHistorySheet> createState() => _SessionHistorySheetState();
}

class _SessionHistorySheetState extends State<_SessionHistorySheet> {
  List<Map<String, dynamic>> _sessions = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await widget.apiService.getSessions();
    if (mounted) {
      setState(() {
        _sessions = list;
        _loading = false;
      });
    }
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
    widget.onSelect(sid, rawMsgs);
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
    final stu = widget.apiService.studentId;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.65,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, color: cs.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ประวัติการสนทนา',
                            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        Text(
                          stu.isNotEmpty
                              ? 'รหัสผู้ใช้: $stu (ซิงค์กับ WebApp)'
                              : 'โหมดผู้เยี่ยมชม (เฉพาะเครื่องนี้ · ตั้งรหัส น.ศ. ในตั้งค่าเพื่อซิงค์)',
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: widget.onNewChat,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('ใหม่'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _sessions.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'ยังไม่มีประวัติการสนทนาในบัญชีนี้\nเริ่มถามคำถามได้เลย ประวัติจะบันทึกแยกเฉพาะของท่าน',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: cs.onSurfaceVariant, height: 1.5),
                            ),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _sessions.length,
                          separatorBuilder: (_, _) => const Divider(height: 1, indent: 16),
                          itemBuilder: (_, i) {
                            final s = _sessions[i];
                            final sid = s['id']?.toString() ?? '';
                            final title = (s['title']?.toString() ?? '').trim();
                            final count = s['count'] ?? 0;
                            final isCurrent = sid == widget.currentSessionId;
                            return ListTile(
                              selected: isCurrent,
                              leading: CircleAvatar(
                                backgroundColor: isCurrent
                                    ? cs.primary
                                    : cs.primary.withValues(alpha: 0.12),
                                foregroundColor: isCurrent ? Colors.white : cs.primary,
                                child: Icon(
                                  sid.startsWith('mob-')
                                      ? Icons.smartphone_rounded
                                      : Icons.language_rounded,
                                  size: 18,
                                ),
                              ),
                              title: Text(
                                title.isNotEmpty ? title : 'บทสนทนา',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '$count ข้อความ · ${_formatDate(s['updated'])}',
                                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                              trailing: IconButton(
                                icon: Icon(Icons.delete_outline_rounded, size: 20, color: cs.error),
                                tooltip: 'ลบประวัติ',
                                onPressed: () => _deleteSession(sid),
                              ),
                              onTap: () => _openSession(sid),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
