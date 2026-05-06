import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:lottie/lottie.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/notification/notification_provider.dart';
import '../auth/AuthProvider.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    final notif = context.read<NotificationProvider>();
    final auth = context.read<AuthProvider>();

    // 1️⃣ تهيئة الإشعارات
    await notif.initialize();

    // 2️⃣ إذا التطبيق مفتوح من إشعار
    if (notif.pending != null) {
      await _handleNotification(notif.pending!);
      notif.clearPending();
      return;
    }

    // 3️⃣ انتظار الأنيميشن
    await Future.delayed(const Duration(seconds: 2));

    // 4️⃣ توجيه حسب تسجيل الدخول
    if (auth.isLoggedIn) {
      context.go('/home');
    } else {
      context.go('/login');
    }
  }

  Future<void> _handleNotification(PendingNotification n) async {
    if (!mounted) return;

    // 🔥 Accept
    if (n.action == kAccept) {
      await _quickAccept(n.appointmentId);
      context.go('/home');
    }

    // 🔥 Reject
    else if (n.action == kReject) {
      await _quickReject(n.appointmentId);
      context.go('/home');
    }

    // 🔥 Open screen
    else {
      context.go('/appointment/${n.appointmentId}');
    }
  }

  Future<void> _quickAccept(String id) async {
    try {
      await Supabase.instance.client
          .from('appointments')
          .update({'status': 'confirmed'})
          .eq('id', id);

      debugPrint('✅ Accepted from notification: $id');
    } catch (e) {
      debugPrint('❌ Accept failed: $e');
    }
  }

  Future<void> _quickReject(String id) async {
    try {
      await Supabase.instance.client
          .from('appointments')
          .update({
        'status': 'rejected',
        'rejection_reason': 'رفض من الإشعار'
      })
          .eq('id', id);

      debugPrint('✅ Rejected from notification: $id');
    } catch (e) {
      debugPrint('❌ Reject failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Lottie.asset(
          'assets/animations/Carloading.json',
          width: 220,
          repeat: true,
        ),
      ),
    );
  }
}