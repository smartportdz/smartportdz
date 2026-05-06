import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/config/themeprovider.dart';
import '../../core/localization/l10n.dart';
import '../../core/localization/locale_provider.dart';
import '../auth/AuthProvider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr("settings"),
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 30),

            /// 🌐 قسم اللغة
            _buildSectionTitle(context.tr("language")),
            Card(
              child: ListTile(
                leading: const Icon(Icons.language, color: Colors.blue),
                title: Text(context.tr("change_language")),
                subtitle: Text(Localizations.localeOf(context).languageCode == 'ar' ? 'العربية' : 'Français'),
                trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                onTap: () {
                  // منطق تبديل اللغة عبر الـ Provider الخاص بك
                  context.read<LocaleProvider>().toggleLanguage();
                },
              ),
            ),

            const SizedBox(height: 20),

            /// 🌙 قسم المظهر (Dark Mode)
            _buildSectionTitle(context.tr("appearance")),
            Card(
              child: SwitchListTile(
                secondary: const Icon(Icons.dark_mode, color: Colors.purple),
                title: Text(context.tr("dark_mode")),
                // نتحقق من الحالة الحالية
                value: context.watch<ThemeProvider>().isDarkMode,
                onChanged: (val) {
                  // نقوم بالتبديل عند الضغط
                  context.read<ThemeProvider>().toggleTheme();
                },
              ),
            ),

            const SizedBox(height: 20),

            /// 👤 قسم الحساب
            _buildSectionTitle(context.tr("profile_info")),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.person_outline, color: Colors.green),
                    title: Text(auth.user?.fullName ?? "Admin"),
                    subtitle: Text(auth.user?.email ?? ""),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.lock_outline, color: Colors.orange),
                    title: Text(context.tr("change_password")),
                    onTap: () {
                      // فتح صفحة تغيير كلمة المرور
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 40),

            /// 🚪 زر تسجيل الخروج
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.red,
                  side: const BorderSide(color: Colors.red),
                  padding: const EdgeInsets.symmetric(vertical: 15),
                ),
                onPressed: () => auth.logout(),
                icon: const Icon(Icons.logout),
                label: Text(context.tr("logout")),
              ),
            ),
          ],
        ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10, left: 5, right: 5),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.bold,
          color: Colors.grey.shade600,
        ),
      ),
    );
  }
}