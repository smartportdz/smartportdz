// ============================================================
//  location_service.dart
//  Smart Port — خدمة GPS للسائق
// ============================================================

import 'dart:async';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// نتيجة عملية جلب الموقع
class LocationResult {
  final double? latitude;
  final double? longitude;
  final String? error;
  final bool    isSuccess;

  const LocationResult._({
    this.latitude,
    this.longitude,
    this.error,
    required this.isSuccess,
  });

  factory LocationResult.success(double lat, double lng) =>
      LocationResult._(latitude: lat, longitude: lng, isSuccess: true);

  factory LocationResult.failure(String error) =>
      LocationResult._(error: error, isSuccess: false);
}

class LocationService {
  static const _updateIntervalMinutes = 5; // تحديث كل 5 دقائق
  static const _distanceFilterMeters  = 200; // لا تُحدَّث إلا إذا تحرك >200م

  final _supabase = Supabase.instance.client;

  Timer?    _periodicTimer;
  DateTime? _lastUpdate;
  double?   _lastLat;
  double?   _lastLng;

  // ── طلب الصلاحيات وجلب الموقع ─────────────────────────
  Future<LocationResult> getCurrentLocation() async {
    // 1. تحقق من تفعيل GPS
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return LocationResult.failure('خدمة الموقع مُعطَّلة — فعّلها من الإعدادات');
    }

    // 2. تحقق من الصلاحيات
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return LocationResult.failure('تم رفض صلاحية الموقع');
      }
    }

    if (permission == LocationPermission.deniedForever) {
      return LocationResult.failure(
          'صلاحية الموقع مرفوضة دائماً — افتح الإعدادات وفعّلها يدوياً');
    }

    // 3. جلب الموقع
    try {
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );
      _lastLat = pos.latitude;
      _lastLng = pos.longitude;
      return LocationResult.success(pos.latitude, pos.longitude);
    } catch (e) {
      return LocationResult.failure('فشل جلب الموقع: $e');
    }
  }

  // ── حفظ الموقع في Supabase ─────────────────────────────
  Future<bool> saveLocationToDb(String driverId, double lat, double lng) async {
    try {
      await _supabase
          .from('drivers')
          .update({
            'latitude':   lat,
            'longitude':  lng,
            'updated_at': DateTime.now().toIso8601String(),
          })
          .eq('id', driverId);
      _lastUpdate = DateTime.now();
      return true;
    } catch (_) {
      return false;
    }
  }

  ////////////

  Future<bool> saveLocationToDbadmin(
      double lat,
      double lng,
      ) async {
    try {
      await _supabase
          .from('port_settings')
          .update({
        'port_latitude': lat,
        'port_longitude': lng,
        'updated_at': DateTime.now().toIso8601String(),
      })
          .not('id', 'is', null);

      _lastUpdate = DateTime.now();
      return true;
    } catch (e) {
      print(e);
      return false;
    }
  }

  // ── الدمج: جلب + حفظ ──────────────────────────────────
  Future<LocationResult> fetchAndSave(String driverId) async {
    final result = await getCurrentLocation();
    if (result.isSuccess) {
      await saveLocationToDb(driverId, result.latitude!, result.longitude!);
    }
    return result;
  }
  Future<LocationResult> fetchAndSaveadmin() async {
    final result = await getCurrentLocation();
    if (result.isSuccess) {
      await saveLocationToDbadmin( result.latitude!, result.longitude!);
    }
    return result;
  }

  // ── التحديث الدوري (كل 5 دقائق) ───────────────────────
  void startPeriodicUpdates(String driverId, {
    void Function(double lat, double lng)? onUpdated,
    void Function(String error)? onError,
  }) {
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(
      const Duration(minutes: _updateIntervalMinutes),
      (_) async {
        final result = await getCurrentLocation();
        if (!result.isSuccess) {
          onError?.call(result.error!);
          return;
        }

        // تحقق من المسافة — لا تُحدَّث إذا لم يتحرك كثيراً
        if (_lastLat != null && _lastLng != null) {
          final dist = Geolocator.distanceBetween(
            _lastLat!, _lastLng!,
            result.latitude!, result.longitude!,
          );
          if (dist < _distanceFilterMeters) return; // لم يتحرك كفاية
        }

        await saveLocationToDb(driverId, result.latitude!, result.longitude!);
        onUpdated?.call(result.latitude!, result.longitude!);
      },
    );
  }

  void stopPeriodicUpdates() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }

  // ── معلومات الموقع الأخير ─────────────────────────────
  DateTime? get lastUpdate => _lastUpdate;
  double?   get lastLat    => _lastLat;
  double?   get lastLng    => _lastLng;

  bool get hasLocation => _lastLat != null && _lastLng != null;

  String get lastUpdateText {
    if (_lastUpdate == null) return 'لم يُحدَّث بعد';
    final diff = DateTime.now().difference(_lastUpdate!);
    if (diff.inSeconds < 60)  return 'الآن';
    if (diff.inMinutes < 60)  return 'منذ ${diff.inMinutes} دقيقة';
    return 'منذ ${diff.inHours} ساعة';
  }

  void dispose() => stopPeriodicUpdates();
}
