// ============================================================
//  driver_screen.dart — النسخة المحدَّثة مع GPS
//  التعديلات مُعلَّمة بـ // ← GPS
// ============================================================

// ─────────────────────────────────────────────
//  1. أضف هذا الـ import في أعلى الملف
// ─────────────────────────────────────────────
// import 'location_service.dart';   // ← GPS


// ─────────────────────────────────────────────
//  2. في _DriverScreenState — أضف هذه المتغيرات
// ─────────────────────────────────────────────
/*
  // ← GPS: متغيرات الموقع
  final _locationService = LocationService();
  bool   _locationLoading = false;
  String _locationStatus  = 'لم يُحدَّث بعد';
  bool   _locationError   = false;
*/


// ─────────────────────────────────────────────
//  3. في _bootstrap() — أضف بعد saveToken()
// ─────────────────────────────────────────────
/*
  // ← GPS: تحديث أولي عند فتح التطبيق
  _updateLocationOnce(silent: true);

  // ← GPS: بدء التحديث الدوري كل 5 دقائق
  _locationService.startPeriodicUpdates(
    _driver!.id,
    onUpdated: (lat, lng) {
      if (mounted) setState(() {
        _locationStatus = _locationService.lastUpdateText;
        _locationError  = false;
      });
    },
    onError: (err) {
      if (mounted) setState(() => _locationError = true);
    },
  );
*/


// ─────────────────────────────────────────────
//  4. في dispose() — أضف
// ─────────────────────────────────────────────
/*
  _locationService.dispose();  // ← GPS
*/


// ─────────────────────────────────────────────
//  5. دالة جديدة تُضاف لـ _DriverScreenState
// ─────────────────────────────────────────────
/*
  // ← GPS: تحديث الموقع (يدوي أو صامت)
  Future<void> _updateLocationOnce({bool silent = false}) async {
    if (_driver == null) return;
    if (!silent) setState(() => _locationLoading = true);

    final result = await _locationService.fetchAndSave(_driver!.id);

    if (!mounted) return;
    setState(() {
      _locationLoading = false;
      _locationError   = !result.isSuccess;
      _locationStatus  = result.isSuccess
          ? _locationService.lastUpdateText
          : result.error ?? 'خطأ';
    });

    if (!silent && !result.isSuccess) {
      _showSnack(result.error ?? 'فشل تحديث الموقع', DT.danger);
    }
    if (!silent && result.isSuccess) {
      _showSnack('تم تحديث موقعك بنجاح', DT.emerald);
    }
  }
*/


// ─────────────────────────────────────────────
//  6. ويدجت بطاقة الموقع — أضفها في _buildScoreCard
//     بعد سطر const SizedBox(height: 4),
// ─────────────────────────────────────────────
/*
  _LocationCard(
    status:  _locationStatus,
    loading: _locationLoading,
    hasError: _locationError,
    onRefresh: () => _updateLocationOnce(silent: false),
  ),
*/


// ═══════════════════════════════════════════════════════════
//  WIDGET — بطاقة الموقع (أضفها في نهاية الملف مع باقي الـ Widgets)
// ═══════════════════════════════════════════════════════════

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/config/themeprovider.dart';
import '../../../core/services/location_service.dart';

// استيراد من نفس الملف — لاستخدام DT و _c
// هذا الملف هو إضافة منفصلة فقط للتوضيح

class LocationCard extends StatelessWidget {
  final String   status;
  final bool     loading;
  final bool     hasError;
  final VoidCallback onRefresh;

  const LocationCard({
    required this.status,
    required this.loading,
    required this.hasError,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeProvider>().isDarkMode;
    final c      = DT(isDark);

    final color = hasError
        ? DT.danger
        : loading
            ? DT.warning
            : DT.emerald;

    final icon = hasError
        ? Icons.location_off_rounded
        : loading
            ? Icons.my_location_rounded
            : Icons.location_on_rounded;

    return GestureDetector(
      onTap: loading ? null : onRefresh,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.07),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Row(children: [
          // أيقونة + نبضة
          SizedBox(
            width: 24, height: 24,
            child: loading
                ? SizedBox(
                    width: 14, height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: color,
                    ),
                  )
                : Icon(icon, color: color, size: 16),
          ),
          const SizedBox(width: 8),

          // النص
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                loading ? 'جارٍ تحديث موقعك...' : 'موقعك الجغرافي',
                style: TextStyle(
                  color: c.textPrim,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                hasError
                    ? 'فشل التحديث — اضغط للمحاولة مجدداً'
                    : loading
                        ? 'يُستخدم لحساب أولوية التعيين'
                        : 'آخر تحديث: $status',
                style: TextStyle(
                  color: hasError ? DT.danger : c.textSec,
                  fontSize: 11,
                ),
              ),
            ],
          )),

          // زر تحديث يدوي
          if (!loading)
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                Icons.refresh_rounded,
                color: color,
                size: 14,
              ),
            ),
        ]),
      ),
    );
  }
}


// ═══════════════════════════════════════════════════════════
//  نسخة _DriverScreenState المُحدَّثة بالكامل
//  (النسخة الكاملة لتسهيل الدمج)
// ═══════════════════════════════════════════════════════════

// انسخ هذا الـ mixin في ملف driver_screen.dart الأصلي
// وأضفه لـ _DriverScreenState

mixin LocationMixin<T extends StatefulWidget> on State<T> {
  // يجب أن يُعرَّف في الـ State الرئيسي
  String?  get driverId;
  LocationService get locationService;

  bool   locationLoading = false;
  String locationStatus  = 'لم يُحدَّث بعد';
  bool   locationError   = false;

  // تحديث واحد
  Future<void> updateLocationOnce({bool silent = false}) async {
    if (driverId == null) return;
    if (!silent) setState(() => locationLoading = true);

    final result = await locationService.fetchAndSave(driverId!);
    if (!mounted) return;

    setState(() {
      locationLoading = false;
      locationError   = !result.isSuccess;
      locationStatus  = result.isSuccess
          ? locationService.lastUpdateText
          : (result.error ?? 'خطأ');
    });
  }

  // بدء الدوري
  void startLocationUpdates() {
    locationService.startPeriodicUpdates(
      driverId!,
      onUpdated: (_, __) {
        if (mounted) setState(() {
          locationStatus = locationService.lastUpdateText;
          locationError  = false;
        });
      },
      onError: (_) {
        if (mounted) setState(() => locationError = true);
      },
    );
  }
}


// ═══════════════════════════════════════════════════════════
//  pubspec.yaml — الحزم المطلوبة
// ═══════════════════════════════════════════════════════════
/*
dependencies:
  geolocator: ^13.0.0
*/


// ═══════════════════════════════════════════════════════════
//  الصلاحيات المطلوبة
// ═══════════════════════════════════════════════════════════

// ── Android: android/app/src/main/AndroidManifest.xml ──────
/*
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
*/

// ── iOS: ios/Runner/Info.plist ──────────────────────────────
/*
<key>NSLocationWhenInUseUsageDescription</key>
<string>يستخدم Smart Port موقعك لتحسين أولوية تعيين المواعيد</string>
*/


// ═══════════════════════════════════════════════════════════
//  DT class — نسخ من driver_screen.dart الأصلي للمرجع
// ═══════════════════════════════════════════════════════════

class DT {
  final bool dark;
  const DT(this.dark);
  Color get bg       => dark ? const Color(0xFF080F0F) : const Color(0xFFF0FDF4);
  Color get surface  => dark ? const Color(0xFF0D1A1A) : const Color(0xFFFFFFFF);
  Color get card     => dark ? const Color(0xFF112020) : const Color(0xFFECFDF5);
  Color get border   => dark ? const Color(0xFF1A3030) : const Color(0xFFBBF7D0);
  Color get textPrim => dark ? const Color(0xFFF0FDF4) : const Color(0xFF134E4A);
  Color get textSec  => dark ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF);
  Color get textMid  => dark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

  static const Color emerald   = Color(0xFF10B981);
  static const Color emeraldLt = Color(0xFF34D399);
  static const Color emeraldDk = Color(0xFF059669);
  static const Color warning   = Color(0xFFF59E0B);
  static const Color danger    = Color(0xFFEF4444);
  static const Color blue      = Color(0xFF3B82F6);
}
