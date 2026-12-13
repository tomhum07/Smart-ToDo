import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'core/routes/app_routes.dart';
import 'core/theme/app_theme.dart';
import 'data/services/fcm_service.dart';
import 'data/services/notification_service.dart';
import 'presentation/widgets/christmas_loading_overlay.dart';
import 'presentation/widgets/christmas_overlay.dart';
import 'providers/auth_provider.dart';
import 'providers/note_provider.dart';
import 'providers/schedule_provider.dart';
import 'providers/task_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/workspace_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Khởi tạo Firebase an toàn: không làm crash hoặc treo app khi chưa gắn google-services.json.
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 5));
  } catch (e) {
    debugPrint('Firebase chưa được cấu hình: $e');
  }

  // Khởi tạo dịch vụ thông báo cục bộ Android (có timeout chống treo trên API mới).
  try {
    await NotificationService.instance
        .initialize()
        .timeout(const Duration(seconds: 4));
  } catch (e) {
    debugPrint('Bỏ qua timeout NotificationService: $e');
  }

  // Khởi tạo Firebase Cloud Messaging (FCM) để nhận thông báo đẩy cả khi app ở nền/tắt hẳn.
  try {
    await FcmService.instance
        .initialize()
        .timeout(const Duration(seconds: 4));
  } catch (e) {
    debugPrint('Bỏ qua timeout FcmService: $e');
  }

  final themeProvider = ThemeProvider();
  try {
    await themeProvider.loadTheme().timeout(const Duration(seconds: 3));
  } catch (e) {
    debugPrint('Bỏ qua lỗi tải theme mặc định: $e');
  }

  runApp(SmartTodoApp(themeProvider: themeProvider));
}

class SmartTodoApp extends StatelessWidget {
  final ThemeProvider themeProvider;
  final bool showChristmasSplash;

  const SmartTodoApp({
    super.key,
    required this.themeProvider,
    this.showChristmasSplash = true,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<TaskProvider>(create: (_) => TaskProvider()),
        ChangeNotifierProvider<NoteProvider>(create: (_) => NoteProvider()),
        ChangeNotifierProvider<ScheduleProvider>(
          create: (_) => ScheduleProvider(),
        ),
        ChangeNotifierProvider<WorkspaceProvider>(
          create: (_) => WorkspaceProvider(),
        ),
      ],
      child: Consumer<ThemeProvider>(
        builder: (context, theme, _) {
          final platformBrightness = MediaQuery.platformBrightnessOf(context);
          final resolvedBrightness =
              theme.resolveBrightness(platformBrightness);
          final activeShadTheme =
              AppTheme.shadTheme(theme.palette, resolvedBrightness);

          return ShadApp.custom(
            theme: activeShadTheme,
            darkTheme: activeShadTheme,
            appBuilder: (context) {
              return MaterialApp(
                title: 'Smart Todo',
                debugShowCheckedModeBanner: false,
                themeMode: theme.themeMode,
                theme: AppTheme.materialTheme(theme.palette, Brightness.light),
                darkTheme:
                    AppTheme.materialTheme(theme.palette, Brightness.dark),
                initialRoute: AppRoutes.root,
                routes: AppRoutes.routes,
                onGenerateRoute: AppRoutes.onGenerateRoute,
                builder: (context, child) {
                  return ShadAppBuilder(
                    child: ChristmasLoadingOverlay(
                      enabled: showChristmasSplash &&
                          theme.christmasThemeEnabled,
                      child: ChristmasOverlay(
                        enabled: theme.christmasThemeEnabled,
                        child: child!,
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
