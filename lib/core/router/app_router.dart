import 'package:go_router/go_router.dart';
import 'package:port_management_system/features/Layout/manager/managerlayout.dart';
import '../../HomeScreen.dart';
import '../../features/Layout/admin/admin_screen.dart';
import '../../features/Layout/admin/adminlayout.dart';
import '../../features/Layout/manager/agent_appointments_screen.dart';
import '../../features/Layout/appointments/appointments_screen.dart';
import '../../features/Layout/containers/container_management_screen.dart';
import '../../features/Layout/drivers/driver_appointment_screen.dart';
import '../../features/Layout/drivers/driver_screen.dart';
import '../../features/Layout/gate_operator/gate_screen_supa.dart';
import '../../features/Layout/manager/agent_dashboard_screen.dart';
import '../../features/Layout/settings.dart';
import '../../features/Layout/splashscreen.dart';
import '../../features/Layout/tracking/agent_shipment_tracking_screen.dart';
import '../../features/Layout/user/register_screens.dart';
import '../../features/Layout/user/user_management_screen.dart';
import '../../features/auth/AuthProvider.dart';
import '../../features/auth/login_page.dart';


GoRouter createRouter(AuthProvider auth) {
  return GoRouter(
    initialLocation: '/',
    refreshListenable: auth,
    redirect: (context, state) {
      final user = auth.user;
      final role = user?.role;

      final location = state.matchedLocation;

      if (location == '/registerdriverscreen') {
        return null;
      }

      // ❌ المستخدم غير مسجل
      if (user == null) return '/login';


      // 🛑 حماية Admin routes
      if (location.startsWith('/admin') && role != 'admin') return '/';

      // 🛑 حماية Manager routes
      if (location.startsWith('/manager') && role != 'manager') return '/';

      // 🛑 حماية Gate routes
      if (location.startsWith('/gate') && role != 'gate') return '/';

      // 🛑 حماية Driver routes
      if (location.startsWith('/drivers') && role != 'drivers') return '/';

      return null; // السماح بالوصول
    },

      routes: [
        // 1. مسارات بدون Sidebar (Login, Home, Gate, Drivers)
        GoRoute(
          path: '/',
          builder: (context, state) => const SplashScreen(),
        ),        GoRoute(path: '/home', builder: (context, state) => const HomeScreen()),
        GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
        GoRoute(path: '/gate', builder: (context, state) => const GateScreen()),
        GoRoute(path: '/drivers', builder: (context, state) => const DriverScreen()),

        GoRoute(
          path: '/registerdriverscreen',
          builder: (context, state) => const RegisterDriverScreen(),
        ),
        GoRoute(
          path: '/appointment/:id',
          builder: (_, state) => DriverAppointmentScreen(
              appointmentId: state.pathParameters['id']!),
        ),
        // 2. استخدام ShellRoute للمدير (Admin)
        // هذا هو "الغلاف" الذي سيحتوي على الـ Sidebar الثابت
        ShellRoute(
          builder: (context, state, child) {
            // نمرر الـ child (وهي الصفحات الداخلية) إلى الـ Layout
            return AdminLayout(child: child);
          },
          routes: [
            GoRoute(
              path: '/admin/dashboard',
              builder: (context, state) => const AdminScreen(),
            ),
            GoRoute(
              path: '/admin/containers',
              builder: (context, state) => const ContainerManagementScreen(),
            ),
            GoRoute(
              path: '/admin/registeragentscreen',
              builder: (context, state) => const RegisterAgentScreen(),
            ),
            GoRoute(
              path: '/admin/registerdriverscreen',
              builder: (context, state) => const RegisterDriverScreen(),
            ),
            GoRoute(
              path: '/admin/registergatescreen',
              builder: (context, state) => const RegisterGateScreen(),
            ),

            GoRoute(
              path: '/admin/usermanagementscreen',
              builder: (context, state) => const UserManagementScreen(),
            ),
            GoRoute(
              path: '/admin/appointmentsscreen',
              builder: (context, state) => const AppointmentsScreen(),
            ),



            GoRoute(
              path: '/admin/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
          ],
        ),

        // 3. استخدام ShellRoute للمدير العمليات (Manager) بنفس الـ Layout
        ShellRoute(
          builder: (context, state, child) {
            return ManagerLayout(child: child);
          },
          routes: [
            GoRoute(
              path: '/manager/dashboard',
              builder: (context, state) => const AgentDashboardScreen(),
            ),
            GoRoute(
              path: '/manager/trackingscreen',
              builder: (context, state) => const AgentShipmentTrackingScreen(),
            ),
            GoRoute(
              path: '/manager/appointmentsscreen',
              builder: (context, state) => const AgentAppointmentsScreen(),
            ),

            GoRoute(
              path: '/manager/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
            // يمكنك إضافة بقية مسارات المدير هنا
          ],
        ),
      ],

  );
}
