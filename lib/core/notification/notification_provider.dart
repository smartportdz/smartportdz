
import 'dart:convert';
import 'dart:io';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String kAccept = 'ACCEPT';
const String kReject = 'REJECT';

class PendingNotification {
  final String  appointmentId;
  final String  containerNo;
  final String? action; // ACCEPT | REJECT | null

  const PendingNotification({
    required this.appointmentId,
    required this.containerNo,
    this.action,
  });
}

// ── TOP-LEVEL ─────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  debugPrint('BG message: ${message.data}');
}

@pragma('vm:entry-point')
void backgroundNotifHandler(NotificationResponse details) {
  debugPrint('BG action: ${details.actionId}');
}
// ─────────────────────────────────────────────────────────────

class NotificationProvider extends ChangeNotifier {

  final _fcm        = FirebaseMessaging.instance;
  final _local      = FlutterLocalNotificationsPlugin();

  PendingNotification? _pending;
  PendingNotification? get pending => _pending;

  bool _ready = false;
  Future<void> _initToken() async {
    final token = await _fcm.getToken();
    debugPrint("FCM TOKEN: $token");

    _fcm.onTokenRefresh.listen((newToken) {
      debugPrint("FCM TOKEN REFRESHED: $newToken");
    });
  }

  Future<void> initialize() async {
    if (_ready) return;
    _ready = true;

    // 1. إذن (FCM) — فقط للمنصات المدعومة
    if (Platform.isAndroid || Platform.isIOS) {
      await _fcm.requestPermission(alert: true, badge: true, sound: true);
    }

    // 2. قناة Android
    await _local
        .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(
      const AndroidNotificationChannel(
        'appointments',
        'مواعيد الميناء',
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        ledColor: Color(0xFF00D68F),
      ),
    );

    const linuxInit =
    LinuxInitializationSettings(defaultActionName: 'Open');

    // 3. إعداد local notifications
    await _local.initialize(
      settings: InitializationSettings(
        android: const AndroidInitializationSettings('@mipmap/ic_launcher'),

        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          notificationCategories: [
            DarwinNotificationCategory(
              'APPOINTMENT',
              actions: [
                DarwinNotificationAction.plain(
                  kAccept,
                  '✅ قبول',
                  options: const {
                    DarwinNotificationActionOption.foreground
                  },
                ),
                DarwinNotificationAction.plain(
                  kReject,
                  '❌ رفض',
                  options: {
                    DarwinNotificationActionOption.destructive
                  },
                ),
              ],
            ),
          ],
        ),

        linux: linuxInit,

        windows: const WindowsInitializationSettings(
          appName: 'Port Management System',
          appUserModelId: 'com.example.port_management_system',
          guid: '6f9619ff-8b86-d011-b42d-00cf4fc964ff',
        ),
      ),
      onDidReceiveNotificationResponse: _onTap,
      onDidReceiveBackgroundNotificationResponse:
      backgroundNotifHandler,
    );

    // 4. Firebase Messaging فقط على Android / iOS
    if (Platform.isAndroid || Platform.isIOS) {
      FirebaseMessaging.onMessage.listen(_showLocal);
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _handle(m));

      final init = await _fcm.getInitialMessage();
      if (init != null) _handle(init);
      await _initToken();

    }
  }

  void _onTap(NotificationResponse r) {
    if (r.payload == null) return;
    try {
      final d = jsonDecode(r.payload!) as Map<String, dynamic>;
      final id = d['appointment_id'] as String?;
      if (id != null) _set(PendingNotification(
        appointmentId: id,
        containerNo:   d['container_no'] as String? ?? '---',
        action:        r.actionId,
      ));
    } catch (_) {}
  }
  Future<void> _showLocal(RemoteMessage m) async {
    final d = m.data;
    final n = m.notification;

    // استخراج البيانات مع التأكد من تحويلها لنصوص لتجنب أخطاء الـ JSON
    final String idParam = d['appointment_id']?.toString() ?? '0';
    final String cnParam = d['container_no']?.toString() ?? 'N/A';

    // إعداد تفاصيل الإشعار لأندرويد
    final androidDetails = AndroidNotificationDetails(
      'appointments_channel', // ID القناة
      'مواعيد الميناء',       // اسم القناة
      channelDescription: 'إشعارات تحديثات مواعيد الحاويات',
      importance: Importance.max,
      priority: Priority.high,
      color: const Color(0xFF00D68F),
      // الأيقونة يجب أن تكون موجودة في android/app/src/main/res/drawable/ic_stat_name.png
      // إذا لم تملك واحدة، يمكنك استخدام '@mipmap/ic_launcher'
      icon: '@mipmap/ic_launcher',
      actions: <AndroidNotificationAction>[
        const AndroidNotificationAction(
          'accept_action', // ID فريد للزر
          '✅ قبول',
          showsUserInterface: true,
          cancelNotification: true,
        ),
        const AndroidNotificationAction(
          'reject_action',
          '❌ رفض',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ],
    );

    // إعداد تفاصيل الإشعار لـ iOS
    const iosDetails = DarwinNotificationDetails(
      categoryIdentifier: 'APPOINTMENT',
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    // استدعاء الدالة باستخدام Named Parameters حصراً
    await _local.show(
      id: m.hashCode,
      title: n?.title ?? '🚛 موعد جديد',
      body: n?.body ?? 'اضغط للرد',
      notificationDetails: NotificationDetails(
        android: androidDetails,
        iOS: iosDetails,
      ),
      payload: jsonEncode({
        'appointment_id': idParam,
        'container_no': cnParam,
        ...d, // دمج باقي البيانات
      }),
    );
  }

  void _handle(RemoteMessage m) {
    final id = m.data['appointment_id'] as String?;
    final cn = m.data['container_no']   as String?;
    if (id != null) _set(PendingNotification(
        appointmentId: id, containerNo: cn ?? '---'));
  }

  void _set(PendingNotification n) {
    _pending = n;
    notifyListeners();
  }

  void clearPending() { _pending = null; notifyListeners(); }

  Future<void> saveToken(String driverId) async {
    try {
      final t = await _fcm.getToken();
      if (t == null) return;
      await Supabase.instance.client.from('driver_tokens').upsert({
        'driver_id': driverId, 'fcm_token': t, 'platform': 'android',
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'driver_id');
      _fcm.onTokenRefresh.listen((nt) async {
        await Supabase.instance.client.from('driver_tokens').upsert({
          'driver_id': driverId, 'fcm_token': nt,
          'updated_at': DateTime.now().toIso8601String(),
        }, onConflict: 'driver_id');
      });
      debugPrint('✅ Token saved');
    } catch (e) { debugPrint('❌ Token error: $e'); }
  }

  Future<void> deleteToken() async {
    try {
      final uid = Supabase.instance.client.auth.currentUser?.id;
      if (uid == null) return;
      await _fcm.deleteToken();
      await Supabase.instance.client
          .from('driver_tokens').delete().eq('driver_id', uid);
    } catch (_) {}
  }
}
