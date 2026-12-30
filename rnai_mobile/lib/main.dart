// lib/main.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/main_shell.dart';
import 'services/api_service.dart';
import 'services/app_prefs.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
    ),
  );

  final appPrefs = AppPrefs();
  await appPrefs.init();

  final apiService = ApiService();
  await apiService.init();

  runApp(RnaiApp(apiService: apiService, appPrefs: appPrefs));
}

class RnaiApp extends StatelessWidget {
  final ApiService apiService;
  final AppPrefs appPrefs;

  const RnaiApp({super.key, required this.apiService, required this.appPrefs});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: appPrefs,
      builder: (context, _) {
        return MaterialApp(
          title: 'STOU Helper',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: appPrefs.themeMode,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            // คุมเพดาน Dynamic Type ของ iOS ไม่ให้ฟอนต์ไทยขยายล้นกรอบเหมือนก่อน
            // แล้วคูณด้วยขนาดตัวอักษรที่ผู้ใช้เลือกในหน้าตั้งค่า (เหมือน WebApp)
            final sysFactor = mq.textScaler.scale(1.0).clamp(0.95, 1.06);
            final effective = (sysFactor * appPrefs.fontScale).clamp(0.88, 1.28);
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(effective)),
              child: child ?? const SizedBox.shrink(),
            );
          },
          home: MainShell(apiService: apiService, appPrefs: appPrefs),
        );
      },
    );
  }
}
