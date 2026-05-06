import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/themeprovider.dart';
import 'core/localization/locale_provider.dart';
import 'core/notification/notification_provider.dart';
import 'core/router/app_router.dart';
import 'features/auth/AuthProvider.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'firebase_options.dart';

// ── ⚠️ Top-Level — خارج كل شيء ──────────────────────────────
@pragma('vm:entry-point')
Future<void> _bgHandler(RemoteMessage message) async {
  await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('BG: ${message.data}');
}


void main() async {

  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  FirebaseMessaging.onBackgroundMessage(_bgHandler);


  // ✅ تهيئة Supabase
  await Supabase.initialize(
    url: 'https://tgfuqrvpyeiickfsartf.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRnZnVxcnZweWVpaWNrZnNhcnRmIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzIxMTYyOTUsImV4cCI6MjA4NzY5MjI5NX0.6aRifJ0FJPtwbI2cZw6uItnqTxOcYWcG5jDq1Bkj88A',
  );

  // ✅ إنشاء AuthProvider
  final authProvider = AuthProvider();
  await authProvider.initialize();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: authProvider), // ✅ نفس النسخة
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
        ChangeNotifierProvider(create: (_) => NotificationProvider()),

// 🔥 جديد
      ],
      child: const MyApp(),
    ),
  );
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  @override
  void initState() {
    super.initState();
  }
  @override
  Widget build(BuildContext context) {

  final auth = context.watch<AuthProvider>();
  final themeProvider = context.watch<ThemeProvider>();
  // ✅ إنشاء Router بعد تحميل auth
  final router = createRouter(auth);

  return MaterialApp.router(
  debugShowCheckedModeBanner: false,
  routerConfig: router,

  supportedLocales: const [
  Locale('ar'),
  Locale('fr'),
  ],

  localizationsDelegates: const [
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
  ],

  locale: context.watch<LocaleProvider>().locale,
  // تحديد الثيم بناءً على حالة الـ Provider
  theme: themeProvider.lightTheme,
  darkTheme: themeProvider.darkTheme,
  themeMode: themeProvider.isDarkMode ? ThemeMode.dark : ThemeMode.light,
  );
  }
}

