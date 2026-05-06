// ============================================================
//  driver_screen.dart — شاشة السائق مربوطة بـ Supabase
//  ✅ ThemeProvider  — وضع فاتح / غامق
//  ✅ Responsive     — موبايل / تابلت / ديسكتوب
//  ✅ i18n           — العربية (RTL) / الفرنسية (LTR)
//  Smart Port v1.0.0
// ============================================================

import 'dart:async';
import 'dart:math' as math;
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/themeprovider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/services/location_service.dart';
import '../../../shared/responsive/responsive.dart';
import 'driver_location_patch.dart';

final supabase = Supabase.instance.client;

// ============================================================
//  COLORS — يتكيف مع الثيم
// ============================================================
class DT {
  final bool dark;
  const DT(this.dark);

  // ── خلفيات وأسطح
  Color get bg      => dark ? const Color(0xFF080F0F) : const Color(0xFFF0FDF4);
  Color get surface => dark ? const Color(0xFF0D1A1A) : const Color(0xFFFFFFFF);
  Color get card    => dark ? const Color(0xFF112020) : const Color(0xFFECFDF5);
  Color get border  => dark ? const Color(0xFF1A3030) : const Color(0xFFBBF7D0);

  // ── نصوص
  Color get textPrim => dark ? const Color(0xFFF0FDF4) : const Color(0xFF134E4A);
  Color get textSec  => dark ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF);
  Color get textMid  => dark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);

  // ── ألوان ثابتة (accent)
  static const Color emerald   = Color(0xFF10B981);
  static const Color emeraldLt = Color(0xFF34D399);
  static const Color emeraldDk = Color(0xFF059669);
  static const Color warning   = Color(0xFFF59E0B);
  static const Color danger    = Color(0xFFEF4444);
  static const Color blue      = Color(0xFF3B82F6);
}

// ============================================================
//  MODELS
// ============================================================
class DriverModel {
  final String id;
  final String name;
  final String phone;
  final double score;
  final String status;
  final int    dailyLimit;

  const DriverModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.score,
    required this.status,
    required this.dailyLimit,
  });

  factory DriverModel.fromJson(Map<String, dynamic> j) => DriverModel(
    id:         j['id']          as String,
    name:       j['name']        as String? ?? 'سائق',
    phone:      j['phone']       as String? ?? '---',
    score:      (j['score']      as num?)?.toDouble() ?? 100,
    status:     j['status']      as String? ?? 'available',
    dailyLimit: j['daily_limit'] as int?    ?? 1,
  );
}

class AppointmentModel {
  final String   id;
  final String   status;
  final String   containerNo;
  final String   containerSize;
  final String   agentCompany;
  final DateTime assignedAt;
  final DateTime confirmDeadline;
  final String   qrToken;
  final DateTime expected_entry_time;
  final String?  rejectionReason;

  const AppointmentModel({
    required this.id,
    required this.status,
    required this.containerNo,
    required this.containerSize,
    required this.agentCompany,
    required this.assignedAt,
    required this.confirmDeadline,
    required this.qrToken,
    required this.expected_entry_time,
    this.rejectionReason,
  });

  factory AppointmentModel.fromJson(Map<String, dynamic> j) => AppointmentModel(
    id:                  j['appointment_id'] as String? ?? j['id'] as String,
    status:              j['status']         as String,
    containerNo:         j['container_no']   as String? ?? '---',
    containerSize:       j['container_size'] as String? ?? '---',
    agentCompany:        j['agent_company']  as String? ?? '---',
    assignedAt:          DateTime.parse(j['assigned_at']       as String),
    confirmDeadline:     DateTime.parse(j['confirm_deadline']  as String),
    qrToken:             j['qr_token']       as String? ?? '',
    rejectionReason:     j['rejection_reason'] as String?,
    expected_entry_time: DateTime.parse(j['expected_entry_time'] as String),
  );

  bool get isPending   => status == 'pending';
  bool get isConfirmed => status == 'confirmed';
  bool get isCompleted => status == 'completed';
  bool get isExpired   =>
      DateTime.now().isAfter(confirmDeadline) && isPending;
}

// ============================================================
//  DRIVER SERVICE
// ============================================================
class DriverService {
  static Future<DriverModel?> fetchCurrentDriver() async {
    try {
      final userId = supabase.auth.currentUser?.id;
      if (userId == null) return null;
      final res = await supabase
          .from('drivers').select().eq('id', userId).maybeSingle();
      return res != null ? DriverModel.fromJson(res) : null;
    } catch (_) { return null; }
  }

  static Future<AppointmentModel?> fetchActiveAppointment(
      String driverId) async {
    try {
      // ✅ استعلام مباشر من المواعيد — لا يعتمد على وجود إشعار
      final res = await supabase
          .from('appointments')
          .select('''
            id, status, assigned_at, confirm_deadline,
            qr_token, rejection_reason, expected_entry_time,
            containers(container_no, size),
            agents(company_name)
          ''')
          .eq('driver_id', driverId)
          .inFilter('status', ['pending', 'confirmed'])
          .order('assigned_at', ascending: false)
          .limit(1)
          .maybeSingle();

      if (res == null) return null;

      final map = Map<String, dynamic>.from(res as Map);
      map['container_no']   = res['containers']?['container_no'] ?? '---';
      map['container_size'] = res['containers']?['size']         ?? '---';
      map['agent_company']  = res['agents']?['company_name']     ?? '---';
      map['appointment_id'] = res['id'];

      return AppointmentModel.fromJson(map);
    } catch (_) { return null; }
  }

  static Future<List<AppointmentModel>> fetchHistory(
      String driverId) async {
    try {
      final res = await supabase.from('appointments').select('''
          id, status, assigned_at, confirm_deadline,
          qr_token, rejection_reason, expected_entry_time,
          containers(container_no, size),
          agents(company_name)
        ''')
          .eq('driver_id', driverId)
          .inFilter('status', ['completed', 'rejected', 'no_response'])
          .order('assigned_at', ascending: false).limit(20);
      return (res as List).map((e) {
        final map = Map<String, dynamic>.from(e as Map);
        map['container_no']   = e['containers']?['container_no'] ?? '---';
        map['container_size'] = e['containers']?['size']         ?? '---';
        map['agent_company']  = e['agents']?['company_name']     ?? '---';
        map['appointment_id'] = e['id'];
        return AppointmentModel.fromJson(map);
      }).toList();
    } catch (_) { return []; }
  }

  static Future<bool> acceptAppointment(String appointmentId) async {
    try {
      await supabase.from('appointments')
          .update({'status': 'confirmed'}).eq('id', appointmentId);
      await supabase.from('notifications').update({
        'response':    'accepted',
        'response_at': DateTime.now().toIso8601String(),
        'is_read':     true,
      }).eq('appointment_id', appointmentId);
      return true;
    } catch (_) { return false; }
  }

  static Future<bool> rejectAppointment(
      String appointmentId, String reason) async {
    try {
      await supabase.from('appointments').update({
        'status':           'rejected',
        'rejection_reason': reason,
      }).eq('id', appointmentId);
      await supabase.from('notifications').update({
        'response':    'rejected',
        'response_at': DateTime.now().toIso8601String(),
        'is_read':     true,
      }).eq('appointment_id', appointmentId);
      return true;
    } catch (_) { return false; }
  }

  static Future<void> saveToken(String driverId) async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null) return;
      await supabase.from('driver_tokens').upsert({
        'driver_id':  driverId,
        'fcm_token':  token,
        'platform':   'android',
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'driver_id');
    } catch (e) {
      debugPrint('Token save error: $e');
    }
  }

  static Future<void> updateLocation(
      String driverId, double lat, double lng) async {
    try {
      await supabase.from('drivers')
          .update({'latitude': lat, 'longitude': lng}).eq('id', driverId);
    } catch (_) {}
  }

  static RealtimeChannel listenForNewAppointments(
      String driverId, void Function(AppointmentModel) onNew) {
    return supabase
        .channel('driver-appt-$driverId')
        .onPostgresChanges(
          event:  PostgresChangeEvent.insert,
          schema: 'public', table: 'notifications',
          filter: PostgresChangeFilter(
            type:   PostgresChangeFilterType.eq,
            column: 'driver_id', value: driverId),
          callback: (payload) async {
            final apptId = payload.newRecord['appointment_id'];
            if (apptId == null) return;
            final appt = await supabase
                .from('v_active2_appointments').select()
                .eq('appointment_id', apptId).maybeSingle();
            if (appt != null) onNew(AppointmentModel.fromJson(appt));
          })
        .subscribe();
  }

  static RealtimeChannel listenForAppointmentUpdates(
      String appointmentId, void Function(String) onUpdate) {
    return supabase
        .channel('appt-update-$appointmentId')
        .onPostgresChanges(
          event:  PostgresChangeEvent.update,
          schema: 'public', table: 'appointments',
          filter: PostgresChangeFilter(
            type:   PostgresChangeFilterType.eq,
            column: 'id', value: appointmentId),
          callback: (payload) {
            final status = payload.newRecord['status'] as String?;
            if (status != null) onUpdate(status);
          })
        .subscribe();
  }
}

// ============================================================
//  DRIVER SCREEN
// ============================================================
class DriverScreen extends StatefulWidget {
  const DriverScreen({super.key});
  @override
  State<DriverScreen> createState() => _DriverScreenState();
}

class _DriverScreenState extends State<DriverScreen>
    with TickerProviderStateMixin {

  DriverModel?           _driver;
  AppointmentModel?      _activeAppt;
  List<AppointmentModel> _history = [];

  bool _loadingDriver = true;
  bool _loadingAppt   = false;
  bool _submitting    = false;
  bool _hasError      = false;

  RealtimeChannel? _apptChannel;
  RealtimeChannel? _updateChannel;

  late final AnimationController _pulseCtrl;
  late final Animation<double>   _pulseAnim;
  late final AnimationController _slideCtrl;
  late final Animation<Offset>   _slideAnim;
  late final AnimationController _shakeCtrl;
  late final Animation<double>   _shakeAnim;

  final _locationService = LocationService();
  bool   _locationLoading = false;
  String _locationStatus  = 'لم يُحدَّث بعد';
  bool   _locationError   = false;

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

  // ── Helpers ───────────────────────────────────────────────
  DT get _c =>
      DT(Provider.of<ThemeProvider>(context, listen: false).isDarkMode);

  String _tr(String key) {
    final lang = Provider.of<LocaleProvider>(context, listen: false)
        .locale.languageCode;
    return AppStrings.values[lang]?[key] ?? key;
  }

  String _trFmt(String key, Map<String, String> params) {
    String s = _tr(key);
    params.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  // ── Init ──────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _initAnimations();
    _bootstrap();
  }

  void _initAnimations() {
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _pulseAnim = CurvedAnimation(
        parent: _pulseCtrl, curve: Curves.easeInOut);

    _slideCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _slideAnim = Tween<Offset>(
        begin: const Offset(0, 0.15), end: Offset.zero)
        .animate(CurvedAnimation(
            parent: _slideCtrl, curve: Curves.easeOut));

    _shakeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _shakeAnim =
        Tween<double>(begin: 0, end: 1).animate(_shakeCtrl);
  }

  Future<void> _bootstrap() async {
    setState(() => _loadingDriver = true);
    _driver = await DriverService.fetchCurrentDriver();
    if (_driver == null) {
      setState(() { _loadingDriver = false; _hasError = true; });
      return;
    }
    await DriverService.saveToken(_driver!.id);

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
    await _refreshData();
    _subscribeRealtime();
    setState(() => _loadingDriver = false);
  }

  Future<void> _refreshData() async {
    if (_driver == null) return;
    setState(() => _loadingAppt = true);

    // ✅ تحديث بيانات السائق + الموعد + السجل في نفس الوقت
    final results = await Future.wait([
      DriverService.fetchCurrentDriver(),
      DriverService.fetchActiveAppointment(_driver!.id),
      DriverService.fetchHistory(_driver!.id),
    ]);

    if (!mounted) return;
    final updatedDriver = results[0] as DriverModel?;
    final appt          = results[1] as AppointmentModel?;

    setState(() {
      if (updatedDriver != null) _driver = updatedDriver; // ← تحديث السائق
      _activeAppt  = appt;
      _history     = results[2] as List<AppointmentModel>;
      _loadingAppt = false;
    });

    if (appt != null) {
      _slideCtrl.forward(from: 0);
      _updateChannel?.unsubscribe();
      _subscribeApptUpdates(appt.id);
    }
  }

  void _subscribeRealtime() {
    _apptChannel = DriverService.listenForNewAppointments(
      _driver!.id,
      (newAppt) {
        if (!mounted) return;
        setState(() => _activeAppt = newAppt);
        _slideCtrl.forward(from: 0);
        _subscribeApptUpdates(newAppt.id);
        HapticFeedback.heavyImpact();
      },
    );
  }

  void _subscribeApptUpdates(String apptId) {
    _updateChannel?.unsubscribe();
    _updateChannel = DriverService.listenForAppointmentUpdates(
      apptId,
      (status) {
        if (!mounted) return;
        if (_activeAppt != null) {
          setState(() {
            _activeAppt = AppointmentModel(
              id:                  _activeAppt!.id,
              status:              status,
              containerNo:         _activeAppt!.containerNo,
              containerSize:       _activeAppt!.containerSize,
              agentCompany:        _activeAppt!.agentCompany,
              assignedAt:          _activeAppt!.assignedAt,
              confirmDeadline:     _activeAppt!.confirmDeadline,
              qrToken:             _activeAppt!.qrToken,
              expected_entry_time: _activeAppt!.expected_entry_time,
            );
          });
          if (['completed', 'rejected', 'cancelled', 'no_response']
              .contains(status)) {
            _refreshData();
          }
        }
      },
    );
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _slideCtrl.dispose();
    _shakeCtrl.dispose();
    _apptChannel?.unsubscribe();
    _updateChannel?.unsubscribe();
    _locationService.dispose();  // ← GPS

    super.dispose();
  }

  // ── قبول ─────────────────────────────────────────────────
  Future<void> _accept() async {
    if (_activeAppt == null || _submitting) return;
    setState(() => _submitting = true);
    HapticFeedback.mediumImpact();
    final ok = await DriverService.acceptAppointment(_activeAppt!.id);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) {
      HapticFeedback.heavyImpact();
      _showSnack(_tr('dr_accepted_snack'), DT.emerald);
      await _refreshData();
    } else {
      _showSnack(_tr('dr_accept_fail'), DT.danger);
    }
  }

  // ── رفض ──────────────────────────────────────────────────
  void _reject() {
    if (_activeAppt == null || _submitting) return;
    _showRejectDialog();
  }

  void _showRejectDialog() {
    final reasons = [
      _tr('dr_reason_geo'),
      _tr('dr_reason_truck'),
      _tr('dr_reason_personal'),
      _tr('dr_reason_other'),
    ];
    String? selected;
    final c = _c;
    final isArabic = Provider.of<LocaleProvider>(context, listen: false)
        .locale.languageCode == 'ar';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Directionality(
        textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
        child: StatefulBuilder(
          builder: (ctx, setS) => Container(
            decoration: BoxDecoration(
              color: c.card,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24))),
            padding: EdgeInsets.fromLTRB(
              24, 12, 24,
              MediaQuery.of(ctx).viewInsets.bottom + 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Container(
                  width: 40, height: 4,
                  margin: const EdgeInsets.only(bottom: 20),
                  decoration: BoxDecoration(
                    color: c.border,
                    borderRadius: BorderRadius.circular(2)))),
                Text(_tr('dr_reject_title'),
                    style: TextStyle(color: c.textPrim,
                        fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(_tr('dr_reject_warn'),
                    style: const TextStyle(
                        color: DT.danger, fontSize: 12)),
                const SizedBox(height: 16),
                ...reasons.map((r) => GestureDetector(
                  onTap: () => setS(() => selected = r),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: selected == r
                          ? DT.danger.withOpacity(0.1)
                          : c.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: selected == r
                            ? DT.danger.withOpacity(0.5)
                            : c.border)),
                    child: Row(children: [
                      Icon(
                        selected == r
                            ? Icons.radio_button_checked_rounded
                            : Icons.radio_button_off_rounded,
                        color: selected == r
                            ? DT.danger : c.textSec,
                        size: 18),
                      const SizedBox(width: 10),
                      Text(r, style: TextStyle(
                        color: selected == r
                            ? c.textPrim : c.textMid,
                        fontSize: 14)),
                    ]),
                  ),
                )),
                const SizedBox(height: 12),
                SizedBox(width: double.infinity,
                  child: ElevatedButton(
                    onPressed: selected == null
                        ? null
                        : () async {
                            Navigator.pop(context);
                            setState(() => _submitting = true);
                            final ok = await DriverService
                                .rejectAppointment(
                                    _activeAppt!.id, selected!);
                            if (!mounted) return;
                            setState(() => _submitting = false);
                            if (ok) {
                              _showSnack(_tr('dr_rejected_snack'),
                                  DT.warning);
                              await _refreshData();
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: DT.danger,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor:
                          DT.danger.withOpacity(0.3),
                      padding:
                          const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))),
                    child: Text(_tr('dr_reject_confirm'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15)),
                  )),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.w600)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark   = context.watch<ThemeProvider>().isDarkMode;
    final isArabic = context.watch<LocaleProvider>().locale.languageCode == 'ar';

    if (_loadingDriver) return _LoadingScreen(isDark: isDark);
    if (_hasError)      return _ErrorScreen(
        onRetry: _bootstrap, isDark: isDark, isArabic: isArabic);

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: DT(isDark).bg,
        body: RefreshIndicator(
          onRefresh: _refreshData,
          color: DT.emerald,
          backgroundColor: DT(isDark).card,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              _buildAppBar(),
              SliverToBoxAdapter(child: _buildScoreCard()),
              SliverToBoxAdapter(child: _buildActiveSection()),
              SliverToBoxAdapter(child: _buildHistorySection()),
              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          ),
        ),
      ),
    );
  }

  // ── AppBar ────────────────────────────────────────────────
  Widget _buildAppBar() {
    final d = _driver!;
    final c = _c;
    final isDesk = Responsive.isDesktop(context);

    final statusColor = d.status == 'available'
        ? DT.emerald
        : d.status == 'busy' ? DT.warning : DT.danger;
    final statusLabel = d.status == 'available'
        ? _tr('dr_status_available')
        : d.status == 'busy'
            ? _tr('dr_status_busy')
            : _tr('dr_status_inactive');

    return SliverAppBar(
      expandedHeight: isDesk ? 200 : 160,
      pinned: true,
      backgroundColor: c.bg,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(children: [
          // خلفية متدرجة
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  DT.emeraldDk.withOpacity(0.15),
                  c.bg,
                ])),
          ),
          // دائرة زخرفية
          Positioned(
            left: -30, top: -30,
            child: Container(
              width: 180, height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                    color: DT.emerald.withOpacity(0.06),
                    width: 1.5)))),
          // المحتوى
          Padding(
            padding: EdgeInsets.fromLTRB(
                isDesk ? 32 : 20, 56, isDesk ? 32 : 20, 16),
            child: Row(children: [
              // أفاتار
              Stack(children: [
                Container(
                  width: isDesk ? 72 : 60,
                  height: isDesk ? 72 : 60,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                        colors: [DT.emerald, DT.emeraldDk]),
                    borderRadius: BorderRadius.circular(18)),
                  child: Center(child: Text(
                    d.name.isNotEmpty ? d.name[0] : 'س',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: isDesk ? 28 : 24,
                        fontWeight: FontWeight.w800)))),
                // مؤشر الحالة
                Positioned(
                  bottom: 0, right: 0,
                  child: AnimatedBuilder(
                    animation: _pulseAnim,
                    builder: (_, __) => Container(
                      width: 16, height: 16,
                      decoration: BoxDecoration(
                        color: statusColor,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.bg, width: 2),
                        boxShadow: [BoxShadow(
                            color: statusColor.withOpacity(
                                _pulseAnim.value * 0.6),
                            blurRadius: 8)])))),
              ]),
              const SizedBox(width: 14),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Row(children: [
                    // تسمية الحالة
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                            color: statusColor.withOpacity(0.3))),
                      child: Text(statusLabel,
                          style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600))),
                    const SizedBox(width: 6),
                    // بادج Realtime
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                          color: c.border,
                          borderRadius: BorderRadius.circular(6)),
                      child: Row(children: const [
                        Icon(Icons.wifi_rounded,
                            color: DT.emerald, size: 10),
                        SizedBox(width: 3),
                        Text('Realtime',
                            style: TextStyle(
                                color: DT.emerald, fontSize: 9)),
                      ])),
                  ]),
                  const SizedBox(height: 5),
                  Text(d.name,
                      style: TextStyle(
                          color: c.textPrim,
                          fontSize: isDesk ? 24 : 20,
                          fontWeight: FontWeight.w800)),
                  Text(d.phone,
                      style: TextStyle(
                          color: c.textSec, fontSize: 12)),
                ])),
            ]),
          ),
        ]),
      ),
      actions: [
        IconButton(
          icon: Icon(Icons.refresh_rounded, color: _c.textSec),
          onPressed: _refreshData),
        IconButton(
          icon: Icon(Icons.logout_rounded, color: _c.textSec),
          onPressed: () => supabase.auth.signOut()),
      ],
    );
  }

  // ── Score Card ────────────────────────────────────────────
  Widget _buildScoreCard() {
    final d     = _driver!;
    final score = d.score;
    final c     = _c;
    final isDesk = Responsive.isDesktop(context);
    final hPad   = isDesk ? 32.0 : 20.0;

    final color = score >= 85
        ? DT.emerald : score >= 65 ? DT.warning : DT.danger;

    return Container(
      margin: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border)),
      child: Row(children: [
        // حلقة Score
        SizedBox(
          width: isDesk ? 90 : 72,
          height: isDesk ? 90 : 72,
          child: CustomPaint(
            painter: _ScoreRingPainter(
                score: score / 100, color: color),
            child: Center(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('${score.toInt()}',
                    style: TextStyle(
                        color: color,
                        fontSize: isDesk ? 24 : 20,
                        fontWeight: FontWeight.w800,
                        height: 1)),
                Text(_tr('dr_score_label'),
                    style: TextStyle(
                        color: c.textSec, fontSize: 9)),
              ])))),
        const SizedBox(width: 16),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_getScoreLabel(score),
                style: TextStyle(color: color,
                    fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            _MiniStat(
              label: _tr('dr_tasks_today'),
              value: '${_history.where((h) =>
                h.assignedAt.day == DateTime.now().day).length}'
                  ' / ${d.dailyLimit}',
              color: DT.blue, c: c),
            const SizedBox(height: 4),

            LocationCard(
              status:  _locationStatus,
              loading: _locationLoading,
              hasError: _locationError,
              onRefresh: () => _updateLocationOnce(silent: false),
            ),
            _MiniStat(
              label: _tr('dr_done_week'),
              value: '${_history.where((h) =>
                h.isCompleted &&
                h.assignedAt.isAfter(
                  DateTime.now().subtract(
                    const Duration(days: 7)))).length}',
              color: DT.emerald, c: c),
          ])),
      ]),
    );
  }

  String _getScoreLabel(double s) {
    if (s >= 90) return _tr('dr_score_excellent');
    if (s >= 75) return _tr('dr_score_very_good');
    if (s >= 60) return _tr('dr_score_good');
    return _tr('dr_score_poor');
  }

  // ── Active Appointment Section ────────────────────────────
  Widget _buildActiveSection() {
    final c    = _c;
    final hPad = Responsive.isDesktop(context) ? 32.0 : 20.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 4, height: 16,
              decoration: BoxDecoration(
                color: DT.emerald,
                borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 8),
            Text(_tr('dr_active_section'),
                style: TextStyle(color: c.textPrim,
                    fontSize: 16, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 12),
          if (_loadingAppt)
            const _ApptSkeleton()
          else if (_activeAppt == null)
            _buildNoAppt()
          else
            SlideTransition(
              position: _slideAnim,
              child: _buildApptCard(_activeAppt!)),
        ],
      ),
    );
  }

  Widget _buildNoAppt() {
    final c = _c;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 32),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border)),
      child: Column(children: [
        AnimatedBuilder(
          animation: _pulseAnim,
          builder: (_, __) => Container(
            width: 64, height: 64,
            decoration: BoxDecoration(
              color: DT.emerald.withOpacity(
                  0.05 + _pulseAnim.value * 0.05),
              shape: BoxShape.circle),
            child: Icon(Icons.access_time_rounded,
                color: DT.emerald.withOpacity(
                    0.4 + _pulseAnim.value * 0.2),
                size: 30))),
        const SizedBox(height: 14),
        Text(_tr('dr_no_appt'),
            style: TextStyle(color: c.textPrim,
                fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(_tr('dr_no_appt_hint'),
            style: TextStyle(color: c.textSec, fontSize: 12)),
      ]),
    );
  }

  Widget _buildApptCard(AppointmentModel appt) {
    final c          = _c;
    final isPending   = appt.isPending && !appt.isExpired;
    final isConfirmed = appt.isConfirmed;
    final isExpired   = appt.isExpired;

    final accentColor = isPending ? DT.warning
        : isConfirmed ? DT.emerald : DT.danger;

    final headerLabel = isPending
        ? _tr('dr_appt_pending')
        : isConfirmed
            ? _tr('dr_appt_confirmed')
            : _tr('dr_appt_expired');

    final headerIcon = isPending
        ? Icons.notifications_active_rounded
        : isConfirmed
            ? Icons.check_circle_rounded
            : Icons.timer_off_rounded;

    return Container(
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: accentColor.withOpacity(0.5), width: 1.5),
        boxShadow: [BoxShadow(
            color: accentColor.withOpacity(0.1),
            blurRadius: 20, offset: const Offset(0, 6))]),
      child: Column(children: [
        // ── رأس البطاقة ──────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            color: accentColor.withOpacity(0.07),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(20))),
          child: Row(children: [
            Icon(headerIcon, color: accentColor, size: 18),
            const SizedBox(width: 8),
            Text(headerLabel,
                style: TextStyle(
                    color: accentColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700)),
          ])),

        // ── تفاصيل الحاوية ───────────────────────────────
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(children: [
            // بطاقة الحاوية
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Container(
                  width: 44, height: 44,
                  decoration: BoxDecoration(
                    color: DT.emerald.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.inventory_2_rounded,
                      color: DT.emerald, size: 22)),
                const SizedBox(width: 12),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(appt.containerNo,
                        style: TextStyle(
                            color: c.textPrim,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'monospace')),
                    Text(
                      '${_tr('dr_container_size_pfx')} '
                      '${appt.containerSize}',
                      style: TextStyle(
                          color: c.textSec, fontSize: 12)),
                  ])),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: DT.emerald.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: DT.emerald.withOpacity(0.3))),
                  child: Text(appt.containerSize,
                      style: const TextStyle(
                          color: DT.emerald,
                          fontSize: 12,
                          fontWeight: FontWeight.w700))),
              ])),
            const SizedBox(height: 10),

            _InfoRow(icon: Icons.business_rounded,
                label: _tr('dr_agent_label'),
                value: appt.agentCompany, c: c),
            const SizedBox(height: 6),
            _InfoRow(icon: Icons.access_time_rounded,
                label: _tr('dr_assign_time'),
                value: _formatTime(appt.assignedAt), c: c),
            _InfoRow(icon: Icons.access_time_rounded,
                label: _tr('dr_entry_time'),
                value: _formatTime(appt.expected_entry_time), c: c),
            const SizedBox(height: 12),

            // ── عداد (pending فقط) ────────────────────────
            if (isPending) ...[
              _CountdownWidget(
                deadline: appt.confirmDeadline,
                onExpired: () { if (mounted) setState(() {}); },
                replyLabel:  _tr('dr_countdown_label'),
                urgentLabel: _tr('dr_countdown_urgent'),
              ),
              const SizedBox(height: 14),
              Row(children: [
                // رفض
                Expanded(child: OutlinedButton.icon(
                  onPressed: _submitting ? null : _reject,
                  icon: const Icon(Icons.close_rounded, size: 18),
                  label: Text(_tr('dr_btn_reject')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: DT.danger,
                    side: BorderSide(color: DT.danger.withOpacity(0.4)),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))))),
                const SizedBox(width: 12),
                // قبول
                Expanded(flex: 2, child: ElevatedButton.icon(
                  onPressed: _submitting ? null : _accept,
                  icon: _submitting
                      ? const SizedBox(width: 16, height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.check_rounded, size: 20),
                  label: Text(_submitting
                      ? _tr('dr_btn_accepting')
                      : _tr('dr_btn_accept')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: DT.emerald,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14)))),
              ]),
            ],

            // ✅ استبدل هذا الكونتينر (السطر 1058)
            if (isConfirmed) ...[
              const SizedBox(height: 12),
              Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
                  decoration: BoxDecoration(
                      color: DT.emerald.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: DT.emerald.withOpacity(0.2))),
                  child: Column(children: [
                    Text(_tr('dr_qr_title'),
                        style: const TextStyle(
                            color: DT.emerald,
                            fontSize: 13,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 16),

                    // ── QR نفسه ──────────────────────────
// ✅ بدّل هذا الجزء
                    Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxWidth: 280),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [BoxShadow(
                                color: Colors.black.withOpacity(0.08),
                                blurRadius: 16, offset: const Offset(0, 4))]),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final qrSize = constraints.maxWidth - 32; // يطرح الـ padding
                            return appt.qrToken.isNotEmpty
                                ? QrImageView(
                              data: appt.qrToken,
                              version: QrVersions.auto,
                              size: qrSize,   // ← حجم محسوب وليس infinity
                              backgroundColor: Colors.white,
                              errorCorrectionLevel: QrErrorCorrectLevel.H,
                            )
                                : SizedBox(
                                width: qrSize,
                                height: qrSize,
                                child: const Icon(Icons.qr_code_2_rounded,
                                    size: 80, color: Colors.black26));
                          },
                        )),

                    const SizedBox(height: 14),

                    // ── رمز التوكن نصاً ──────────────────
                    Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                            color: DT.emerald.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(8)),
                        child: Text(
                            appt.qrToken,
                            style: const TextStyle(
                                color: DT.emerald,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'monospace',
                                letterSpacing: 2),
                            textAlign: TextAlign.center)),

                    const SizedBox(height: 10),
                    Text(_tr('dr_qr_hint'),
                        style: TextStyle(color: _c.textSec, fontSize: 12)),
                  ])),
            ],
          ]),
        ),
      ]),
    );
  }

  // ── History Section ───────────────────────────────────────
  Widget _buildHistorySection() {
    if (_history.isEmpty) return const SizedBox.shrink();
    final c    = _c;
    final hPad = Responsive.isDesktop(context) ? 32.0 : 20.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 4, height: 16,
              decoration: BoxDecoration(
                color: c.textSec,
                borderRadius: BorderRadius.circular(2))),
            const SizedBox(width: 8),
            Text(_tr('dr_history_title'),
                style: TextStyle(color: c.textPrim,
                    fontSize: 16, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(_trFmt('dr_history_count',
                {'count': '${_history.length}'}),
                style: TextStyle(color: c.textSec, fontSize: 13)),
          ]),
          const SizedBox(height: 12),
          ..._history.map((h) => _HistoryItem(appt: h)),
        ],
      ),
    );
  }

  String _formatTime(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

// ============================================================
//  WIDGETS
// ============================================================

class _CountdownWidget extends StatefulWidget {
  final DateTime    deadline;
  final VoidCallback onExpired;
  final String      replyLabel;
  final String      urgentLabel;

  const _CountdownWidget({
    required this.deadline,
    required this.onExpired,
    required this.replyLabel,
    required this.urgentLabel,
  });

  @override
  State<_CountdownWidget> createState() => _CountdownWidgetState();
}

class _CountdownWidgetState extends State<_CountdownWidget>
    with SingleTickerProviderStateMixin {
  late Duration _remaining;
  late AnimationController _urgencyCtrl;
  late Animation<double>   _urgencyAnim;

  @override
  void initState() {
    super.initState();
    _urgencyCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600))
      ..repeat(reverse: true);
    _urgencyAnim = CurvedAnimation(
        parent: _urgencyCtrl, curve: Curves.easeInOut);
    _update();
    Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) { t.cancel(); return; }
      setState(_update);
      if (_remaining.inSeconds <= 0) {
        t.cancel();
        widget.onExpired();
      }
    });
  }

  void _update() {
    _remaining = widget.deadline.difference(DateTime.now());
    if (_remaining.isNegative) _remaining = Duration.zero;
  }

  @override
  void dispose() { _urgencyCtrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final secs   = _remaining.inSeconds;
    final pct    = (secs / 120).clamp(0.0, 1.0);
    final urgent = secs < 30;
    final color  = urgent ? DT.danger : DT.warning;
    final mm     = (secs ~/ 60).toString().padLeft(2, '0');
    final ss     = (secs % 60).toString().padLeft(2, '0');

    return AnimatedBuilder(
      animation: _urgencyAnim,
      builder: (_, __) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(
              urgent ? 0.05 + _urgencyAnim.value * 0.05 : 0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: color.withOpacity(
                  urgent ? 0.3 + _urgencyAnim.value * 0.3 : 0.3))),
        child: Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(urgent
                ? Icons.warning_amber_rounded
                : Icons.timer_rounded,
                color: color, size: 18),
            const SizedBox(width: 8),
            Text(urgent ? widget.urgentLabel : widget.replyLabel,
                style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 10),
          Text('$mm:$ss',
              style: TextStyle(
                  color: color,
                  fontSize: 40,
                  fontWeight: FontWeight.w900,
                  fontFamily: 'monospace',
                  letterSpacing: 4)),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              backgroundColor: color.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: 6)),
        ]),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String   label;
  final String   value;
  final DT       c;
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.c,
  });

  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, color: c.textSec, size: 14),
    const SizedBox(width: 6),
    Flexible(child: Text(label,
        style: TextStyle(color: c.textSec, fontSize: 12))),
    const Spacer(),
    Text(value, style: TextStyle(
        color: c.textMid, fontSize: 12, fontWeight: FontWeight.w500)),
  ]);
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color  color;
  final DT     c;
  const _MiniStat({
    required this.label,
    required this.value,
    required this.color,
    required this.c,
  });

  @override
  Widget build(BuildContext context) => Row(children: [
    Container(width: 6, height: 6,
        decoration: BoxDecoration(
            color: color, shape: BoxShape.circle)),
    const SizedBox(width: 6),
    Text(label, style: TextStyle(color: c.textSec, fontSize: 11)),
    const Spacer(),
    Text(value, style: TextStyle(
        color: color, fontSize: 12, fontWeight: FontWeight.w700)),
  ]);
}

class _HistoryItem extends StatelessWidget {
  final AppointmentModel appt;
  const _HistoryItem({required this.appt});

  @override
  Widget build(BuildContext context) {
    final c     = DT(context.watch<ThemeProvider>().isDarkMode);
    final color = appt.isCompleted
        ? DT.emerald
        : appt.status == 'rejected' ? DT.danger : c.textSec;

    final label = appt.isCompleted
        ? context.tr('dr_hist_completed')
        : appt.status == 'rejected'
            ? context.tr('dr_hist_rejected')
            : context.tr('dr_hist_no_response');

    final icon = appt.isCompleted
        ? Icons.check_circle_outline_rounded
        : appt.status == 'rejected'
            ? Icons.cancel_outlined
            : Icons.timer_off_outlined;

    final h = appt.assignedAt.hour.toString().padLeft(2, '0');
    final m = appt.assignedAt.minute.toString().padLeft(2, '0');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border)),
      child: Row(children: [
        Icon(icon, color: color, size: 18),
        const SizedBox(width: 10),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(appt.containerNo,
                style: TextStyle(
                    color: c.textMid,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFamily: 'monospace')),
            Text(appt.agentCompany,
                style: TextStyle(color: c.textSec, fontSize: 11)),
          ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(label, style: TextStyle(
              color: color, fontSize: 11, fontWeight: FontWeight.w600)),
          Text('$h:$m',
              style: TextStyle(color: c.textSec, fontSize: 11)),
        ]),
      ]),
    );
  }
}

class _ApptSkeleton extends StatefulWidget {
  const _ApptSkeleton();
  @override
  State<_ApptSkeleton> createState() => _ApptSkeletonState();
}

class _ApptSkeletonState extends State<_ApptSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double>   _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000))
      ..repeat(reverse: true);
    _anim = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final c = DT(context.watch<ThemeProvider>().isDarkMode);
    return AnimatedBuilder(
      animation: _anim,
      builder: (_, __) => Container(
        height: 140,
        decoration: BoxDecoration(
          color: c.card.withOpacity(0.5 + _anim.value * 0.5),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: c.border)),
        child: const Center(child: CircularProgressIndicator(
            color: DT.emerald, strokeWidth: 2))));
  }
}

// ── Score Ring Painter ────────────────────────────────────────
class _ScoreRingPainter extends CustomPainter {
  final double score;
  final Color  color;
  const _ScoreRingPainter({required this.score, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 6;
    canvas.drawCircle(c, r, Paint()
      ..color = color.withOpacity(0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2, 2 * math.pi * score, false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_ScoreRingPainter o) => o.score != score;
}

// ── Loading Screen ────────────────────────────────────────────
class _LoadingScreen extends StatelessWidget {
  final bool isDark;
  const _LoadingScreen({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final c = DT(isDark);
    return Scaffold(
      backgroundColor: c.bg,
      body: Center(child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(
              color: DT.emerald, strokeWidth: 2),
          const SizedBox(height: 16),
          Text(context.tr('dr_loading'),
              style: TextStyle(color: c.textSec, fontSize: 13)),
        ])));
  }
}

// ── Error Screen ──────────────────────────────────────────────
class _ErrorScreen extends StatelessWidget {
  final VoidCallback onRetry;
  final bool         isDark;
  final bool         isArabic;
  const _ErrorScreen({
    required this.onRetry,
    required this.isDark,
    required this.isArabic,
  });

  @override
  Widget build(BuildContext context) {
    final c = DT(isDark);
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: c.bg,
        body: Center(child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.cloud_off_rounded,
                  color: DT.danger, size: 52),
              const SizedBox(height: 16),
              Text(context.tr('dr_conn_error'),
                  style: TextStyle(
                      color: c.textPrim,
                      fontSize: 17,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(context.tr('dr_conn_hint'),
                  style: TextStyle(color: c.textSec, fontSize: 13)),
              const SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(context.tr('dr_retry')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: DT.emerald,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 12))),
            ],
          ),
        )),
      ),
    );
  }
}
