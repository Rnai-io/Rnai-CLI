// lib/screens/main_shell.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/settings_dialog.dart';
import 'chat_screen.dart';
import 'catalog_screen.dart';
import 'guide_screen.dart';

class MainShell extends StatefulWidget {
  final ApiService apiService;
  const MainShell({super.key, required this.apiService});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  static const _titles = [
    'ผู้ช่วยสืบค้น',
    'ทำเนียบงานวิจัย 794 เรื่อง',
    'คู่มือบัณฑิตศึกษา 13 หมวด',
  ];

  void _openSettings() {
    showDialog(
      context: context,
      builder: (_) => SettingsDialog(apiService: widget.apiService),
    ).then((_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final online = widget.apiService.isOnline;
    final needsCode = widget.apiService.needsCode;

    return Scaffold(
      appBar: AppBar(
        systemOverlayStyle: SystemUiOverlayStyle.light,
        toolbarHeight: 60,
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
                    'Rnai Scholar · มสธ.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Text(
                      _titles[_currentIndex],
                      key: ValueKey(_currentIndex),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFFFFE9A8),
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
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: online
                          ? const Color(0xFF7CF0A8)
                          : needsCode
                              ? AppColors.goldBright
                              : const Color(0xFFBFC8C2),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    online ? 'ออนไลน์' : (needsCode ? 'ใส่รหัส' : 'ออฟไลน์'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.tune_rounded, color: Colors.white),
            tooltip: 'ตั้งค่าระบบ',
            onPressed: _openSettings,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: IndexedStack(
        index: _currentIndex,
        children: [
          ChatScreen(apiService: widget.apiService),
          const CatalogScreen(),
          const GuideScreen(),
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
              tooltip: 'ทำเนียบงานวิจัย 794 เรื่อง',
            ),
            NavigationDestination(
              icon: Icon(Icons.school_outlined),
              selectedIcon: Icon(Icons.school_rounded),
              label: 'คู่มือ',
              tooltip: 'คู่มือบัณฑิตศึกษา 13 หมวด (61 เรื่อง)',
            ),
          ],
        ),
      ),
    );
  }
}

/// โลโก้ย่อ: สี่เหลี่ยมมุมมนสีทอง + ตัว r สีเขียว (เข้าชุดกับ favicon เว็บ)
class _StouMark extends StatelessWidget {
  const _StouMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: const Color(0xFF082B1C),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFDAA520).withValues(alpha: 0.6), width: 1.2),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 6, offset: const Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.all(4.5),
      child: Image.asset('assets/icon-64.png', fit: BoxFit.contain),
    );
  }
}
