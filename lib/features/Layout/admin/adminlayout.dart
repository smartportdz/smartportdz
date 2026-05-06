import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:port_management_system/core/localization/l10n.dart';
import '../../../shared/responsive/responsive.dart';

class AdminLayout extends StatelessWidget {
  final Widget child;
  const AdminLayout({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final theme = Theme.of(context); // سحب بيانات الثيم الحالي (فاتح/غامق)
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: isMobile
          ? AppBar(
        title: Text(
          context.tr("port_admin"),
          style: TextStyle(
            color: theme.appBarTheme.foregroundColor, // يتغير حسب الثيم
            fontSize: 18,
          ),
        ),
        backgroundColor: theme.appBarTheme.backgroundColor,
        iconTheme: IconThemeData(color: theme.appBarTheme.foregroundColor),
        elevation: 0,
      )
          : null,

      drawer: isMobile
          ? Drawer(
        child: _buildSidebar(context, isDrawer: true),
      )
          : null,

      body: Row(
        children: [
          if (!isMobile) _buildSidebar(context, isDrawer: false),

          Expanded(
            child: Container(
              color: theme.scaffoldBackgroundColor, // لون الخلفية الرئيسية من الثيم
              child: child,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(BuildContext context, {required bool isDrawer}) {
    final theme = Theme.of(context);

    return Container(
      width: 240,
      // نستخدم لون الـ surface للقائمة الجانبية (أبيض في الفاتح، و surfaceDark في الغامق)
      color: theme.colorScheme.surface,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 30),

            if (!isDrawer)
              Text(
                context.tr("port_admin"),
                style: TextStyle(
                  color: theme.colorScheme.onSurface, // أسود في الفاتح، أبيض في الغامق
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),

            if (!isDrawer) const SizedBox(height: 40) else const SizedBox(height: 10),

            _item(context, context.tr("main_dashboard"), Icons.dashboard, "/admin/dashboard", isDrawer),
            _item(context, context.tr("usermanagementscreen"), Icons.manage_accounts, "/admin/usermanagementscreen", isDrawer),
            _item(context, context.tr("containers_management"), Icons.inventory, "/admin/containers", isDrawer),
            _item(context, context.tr("appointmentsscreen"), Icons.inventory, "/admin/appointmentsscreen", isDrawer),
            _item(context, context.tr("registeragentscreen"), Icons.person_add, "/admin/registeragentscreen", isDrawer),
            _item(context, context.tr("registerdriverscreen2"), Icons.directions_car, "/admin/registerdriverscreen", isDrawer),
            _item(context, context.tr("registergatescreen"), Icons.safety_check_outlined, "/admin/registergatescreen", isDrawer),


            const Spacer(),
            _item(context, context.tr("settings"), Icons.settings, "/admin/settings", isDrawer),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, String title, IconData icon, String route, bool isDrawer) {
    final location = GoRouterState.of(context).matchedLocation;
    final isSelected = location == route;
    final theme = Theme.of(context);

    // لون النص والأيقونة: أبيض إذا كان العنصر محدداً، وإلا يأخذ لون الـ onSurface
    final itemColor = isSelected ? Colors.white : theme.colorScheme.onSurface;

    return InkWell(
      onTap: () {
        if (isDrawer) {
          Navigator.of(context).pop();
        }
        context.go(route);
      },
      child: Container(
        // استخدام لون الـ Emerald من الـ ThemeProvider عند التحديد
        color: isSelected ? theme.colorScheme.primary : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
        child: Row(
          children: [
            Icon(icon, color: itemColor, size: 20),
            const SizedBox(width: 15),
            Expanded(
              child: Text(
                title,
                style: TextStyle(color: itemColor, fontSize: 14),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}