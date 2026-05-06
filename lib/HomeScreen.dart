import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'features/auth/AuthProvider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    // ننتظر انتهاء بناء الواجهة ثم نوجه المستخدم حسب دوره
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _redirectBasedOnRole();
    });
  }

  void _redirectBasedOnRole() {
    final auth = context.read<AuthProvider>();
    final role = auth.user?.role;

    switch (role) {
      case 'admin':
        context.go('/admin/dashboard');
        break;
      case 'manager':
        context.go('/manager/dashboard');
        break;
      case 'gate':
        context.go('/gate');
        break;
      case 'drivers':
        context.go('/drivers');
        break;
      default:
        context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    // شاشة انتظار بسيطة تظهر لميللي ثانية قبل التوجيه
    return const Scaffold(
      body: Center(child: CircularProgressIndicator()),
    );
  }
}