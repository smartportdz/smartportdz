import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:port_management_system/core/localization/l10n.dart';

import '../../../shared/responsive/responsive.dart';

class ManagerLayout extends StatelessWidget {
  final Widget child; // نمرر الصفحة القادمة من الراوتر هنا
  const ManagerLayout({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    // تحديد نوع الشاشة
    final bool isDesktop = Responsive.isDesktop(context);
    final theme = Theme.of(context);

    return Scaffold(
      // يظهر الـ Drawer فقط في الشاشات الصغيرة والمتوسطة
      drawer: !isDesktop
          ? Drawer(child: _buildSidebar(context))
          : null,

      // شريط علوي يظهر فقط في الموبايل والتابلت لفتح الـ Drawer
      appBar: !isDesktop
          ? AppBar(
        title: Text(context.tr("agent_transit")),
        backgroundColor: theme.primaryColor,
      )
          : null,

      body: Row(
        children: [
          /// Sidebar يظهر فقط في الشاشات الكبيرة (Desktop)
          if (isDesktop)
            Container(
              width: 240,
              color: theme.cardColor, // استخدام لون الثيم للمجلد
              child: _buildSidebar(context),
            ),

          /// محتوى الصفحة الديناميكي
          Expanded(
            child: Container(
              color: theme.scaffoldBackgroundColor, // خلفية متغيرة حسب الثيم
              child: child,
            ),
          ),
        ],
      ),
    );
  }

// فصل الـ Sidebar في دالة مستقلة لإعادة استخدامه في Drawer و Row
  Widget _buildSidebar(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      children: [
        const SizedBox(height: 30),
        // لوجو أو عنوان التطبيق
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            context.tr("agent_transit"),
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.primary,
            ),
          ),
        ),
        const SizedBox(height: 40),

        _item(context, context.tr("main_dashboard"), Icons.dashboard, "/manager/dashboard"),
        _item(context, context.tr("trackingscreen"), Icons.dashboard, "/manager/trackingscreen"),
        _item(context, context.tr("appointmentsscreen"), Icons.dashboard, "/manager/appointmentsscreen"),



        const Spacer(),


        _item(context, context.tr("settings"), Icons.settings, "/manager/settings"),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _item(BuildContext context, String title, IconData icon, String route) {
    final theme = Theme.of(context);
    final location = GoRouterState.of(context).matchedLocation;
    final isSelected = location == route;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: ListTile(
        selected: isSelected,
        // تصميم العنصر المختار بناءً على ألوان الـ Theme
        selectedTileColor: theme.colorScheme.primaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        leading: Icon(
            icon,
            color: isSelected ? theme.colorScheme.primary : theme.iconTheme.color
        ),
        title: Text(
          title,
          style: TextStyle(
            color: isSelected ? theme.colorScheme.primary : theme.textTheme.bodyMedium?.color,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        onTap: () {
          // إذا كنا في الموبايل، نغلق الـ Drawer أولاً
          if (!Responsive.isDesktop(context)) {
            Navigator.pop(context);
          }
          context.go(route);
        },
      ),
    );
  }
}
