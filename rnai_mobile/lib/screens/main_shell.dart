// lib/screens/main_shell.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../services/app_prefs.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_dialog.dart';
import 'chat_screen.dart';
import 'catalog_screen.dart';
import 'guide_screen.dart';
import 'history_screen.dart';

class MainShell extends StatefulWidget {
  final ApiService apiService;
  final AppPrefs appPrefs;
  const MainShell({super.key, required this.apiService, required this.appPrefs});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;
  final GlobalKey<ChatScreenState> _chatKey = GlobalKey<ChatScreenState>();
  final GlobalKey<HistoryScreenState> _historyKey = GlobalKey<HistoryScreenState>();

  static const _titles = [
    'ผู้ช่วยสืบค้น · บัณฑิต เทคโนโลยีฯ มสธ.',
    'ทำเนียบงานวิจัย 872 เรื่อง',
    'คู่มือ & หลักสูตร 14 หมวด (83 เรื่อง)',
    'ประวัติแชท · โครงการ & รายการที่เก็บไว้',
  ];

  void _openSettings() {
    showDialog(
      context: context,
      builder: (_) => SettingsDialog(apiService: widget.apiService, appPrefs: widget.appPrefs),
    ).then((_) {
      setState(() {});
      _historyKey.currentState?.refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final online = widget.apiService.isOnline;
    final needsCode = widget.apiService.needsCode;

    return Scaffold(
      appBar: AppBar(
        systemOverlayStyle: SystemUiOverlayStyle.light,
        toolbarHeight: 78,
        titleSpacing: 12,
        flexibleSpace: Container(
          decoration: BoxDecoration(
            gradient: isDark ? AppColors.headerGradientDark : AppColors.headerGradient,
          ),
        ),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(3),
          child: SizedBox(
            height: 3,
            width: double.infinity,
            child: ColoredBox(color: AppColors.goldBright),
          ),
        ),
        title: Row(
          children: [
            const _StouMark(),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'STOU',
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      height: 1.1,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 1),
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'มหาวิทยาลัยสุโขทัยธรรมาธิราช',
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Align(
                      key: ValueKey(_currentIndex),
                      alignment: Alignment.centerLeft,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _titles[_currentIndex],
                          maxLines: 1,
                          style: const TextStyle(
                            fontSize: 11.2,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFFFFE9A8),
                            height: 1.2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Tooltip(
            message: online
                ? 'เชื่อมต่อเซิร์ฟเวอร์ AI แล้ว'
                : needsCode
                    ? 'ต้องใส่รหัสเข้าใช้ในหน้าตั้งค่า'
                    : 'ใช้งานแบบออฟไลน์ (คลังในเครื่อง)',
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: _openSettings,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: online
                            ? const Color(0xFF7CF0A8)
                            : needsCode
                                ? AppColors.goldBright
                                : const Color(0xFFBFC8C2),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      online ? 'ออนไลน์' : (needsCode ? 'ใส่รหัส' : 'ออฟไลน์'),
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: Colors.white, size: 22),
            tooltip: 'ตั้งค่าระบบ',
            onPressed: _openSettings,
          ),
          const SizedBox(width: 2),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          ChatScreen(key: _chatKey, apiService: widget.apiService),
          const CatalogScreen(),
          const GuideScreen(),
          HistoryScreen(
            key: _historyKey,
            apiService: widget.apiService,
            onOpenSession: (sid, msgs) {
              _chatKey.currentState?.openExternalSession(sid, msgs);
              setState(() => _currentIndex = 0);
            },
            onQuickAsk: (prompt) {
              setState(() => _currentIndex = 0);
              _chatKey.currentState?.askExternal(prompt);
            },
            onNewChat: () {
              _chatKey.currentState?.startNewChatExternal();
              setState(() => _currentIndex = 0);
            },
            onOpenSettings: _openSettings,
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          boxShadow: [
            BoxShadow(
              color: AppColors.green900.withValues(alpha: isDark ? 0.4 : 0.08),
              blurRadius: 18,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: NavigationBar(
          selectedIndex: _currentIndex,
          onDestinationSelected: (idx) {
            HapticFeedback.selectionClick();
            setState(() => _currentIndex = idx);
            if (idx == 3) {
              _historyKey.currentState?.refresh();
            }
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.chat_bubble_outline_rounded),
              selectedIcon: Icon(Icons.chat_bubble_rounded),
              label: 'ผู้ช่วย',
              tooltip: 'ผู้ช่วยสืบค้นงานวิจัยและระเบียบ',
            ),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book_rounded),
              label: 'ทำเนียบ',
              tooltip: 'ทำเนียบงานวิจัย 872 เรื่อง',
            ),
            NavigationDestination(
              icon: Icon(Icons.school_outlined),
              selectedIcon: Icon(Icons.school_rounded),
              label: 'คู่มือ',
              tooltip: 'คู่มือ & หลักสูตร 14 หมวด (83 เรื่อง)',
            ),
            NavigationDestination(
              icon: Icon(Icons.search_rounded),
              selectedIcon: Icon(Icons.history_rounded),
              label: 'ประวัติ/ค้น',
              tooltip: 'ประวัติแชท โครงการ และรายการที่เก็บไว้',
            ),
          ],
        ),
      ),
    );
  }
}

/// ตราประจำมหาวิทยาลัยสุโขทัยธรรมาธิราช พร้อมแสงสีทองวิ่งวนรอบกรอบนอก
class _StouMark extends StatefulWidget {
  const _StouMark();

  @override
  State<_StouMark> createState() => _StouMarkState();
}

class _StouMarkState extends State<_StouMark> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        return Container(
          width: 48,
          height: 48,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            gradient: SweepGradient(
              transform: GradientRotation(_ctrl.value * math.pi * 2),
              colors: const [
                Color(0xFF9E7714),
                Color(0xFFC9A227),
                Color(0xFFFFE98A),
                Color(0xFFFFFDF0),
                Color(0xFFFFE98A),
                Color(0xFF9E7714),
              ],
              stops: const [0.0, 0.58, 0.80, 0.89, 0.95, 1.0],
            ),
            boxShadow: [
              BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 8, offset: const Offset(0, 2)),
            ],
          ),
          child: child,
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(9.5),
        ),
        padding: const EdgeInsets.all(2),
        child: Image.asset('assets/stou_seal_official.png', fit: BoxFit.contain),
      ),
    );
  }
}
