// ============================================================
//  driver_appointment_screen.dart
//  الخطوة 5 — شاشة القبول/الرفض للسائق
//  تُفتح عند الضغط على الإشعار
//  Smart Port v1.0.0
// ============================================================

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

// ============================================================
//  MODEL
// ============================================================
class AppointmentDetails {
  final String id;
  final String status;
  final String containerNo;
  final String containerSize;
  final String agentCompany;
  final String driverName;
  final DateTime confirmDeadline;
  final String qrToken;

  const AppointmentDetails({
    required this.id,
    required this.status,
    required this.containerNo,
    required this.containerSize,
    required this.agentCompany,
    required this.driverName,
    required this.confirmDeadline,
    required this.qrToken,
  });

  bool get isExpired => DateTime.now().isAfter(confirmDeadline);
  bool get isPending => status == 'pending';

  factory AppointmentDetails.fromJson(Map<String, dynamic> j) =>
      AppointmentDetails(
        id:              j['appointment_id'] as String? ?? j['id'] as String,
        status:          j['status'] as String,
        containerNo:     j['container_no'] as String? ?? '---',
        containerSize:   j['container_size'] as String? ?? '---',
        agentCompany:    j['agent_company'] as String? ?? '---',
        driverName:      j['driver_name'] as String? ?? '---',
        confirmDeadline: DateTime.parse(j['confirm_deadline'] as String),
        qrToken:         j['qr_token'] as String? ?? '',
      );
}

// ============================================================
//  APPOINTMENT SERVICE
// ============================================================
class AppointmentService {

  // ── جلب تفاصيل الموعد ─────────────────────────────────────
  static Future<AppointmentDetails?> fetch(String id) async {
    try {
      final res = await supabase
          .from('appointments')
          .select('''
            id, status, confirm_deadline, qr_token,
            containers(container_no, size),
            agents(company_name),
            drivers(name)
          ''')
          .eq('id', id)
          .maybeSingle();

      if (res == null) return null;

      final map = Map<String, dynamic>.from(res);
      map['appointment_id']  = res['id'];
      map['container_no']    = res['containers']?['container_no'] ?? '---';
      map['container_size']  = res['containers']?['size'] ?? '---';
      map['agent_company']   = res['agents']?['company_name'] ?? '---';
      map['driver_name']     = res['drivers']?['name'] ?? '---';

      return AppointmentDetails.fromJson(map);
    } catch (e) {
      debugPrint('fetch appointment error: $e');
      return null;
    }
  }

  // ── قبول الموعد ───────────────────────────────────────────
  static Future<({bool ok, String? error})> accept(String id) async {
    try {
      // تحقق أن الموعد لا يزال pending وضمن المهلة
      final appt = await supabase
          .from('appointments')
          .select('status, confirm_deadline')
          .eq('id', id)
          .single();

      if (appt['status'] != 'pending') {
        return (ok: false, error: 'الموعد لم يعد في حالة انتظار');
      }

      final deadline = DateTime.parse(appt['confirm_deadline']);
      if (DateTime.now().isAfter(deadline)) {
        return (ok: false, error: 'انتهت مهلة القبول');
      }

      // تحديث الحالة
      await supabase
          .from('appointments')
          .update({'status': 'confirmed'})
          .eq('id', id);

      // تحديث الإشعار
      await supabase
          .from('notifications')
          .update({
            'response':    'accepted',
            'response_at': DateTime.now().toIso8601String(),
            'is_read':     true,
          })
          .eq('appointment_id', id);

      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  // ── رفض الموعد ───────────────────────────────────────────
  static Future<({bool ok, String? error})> reject(
      String id, String reason) async {
    try {
      await supabase
          .from('appointments')
          .update({
            'status':           'rejected',
            'rejection_reason': reason,
          })
          .eq('id', id);

      await supabase
          .from('notifications')
          .update({
            'response':    'rejected',
            'response_at': DateTime.now().toIso8601String(),
            'is_read':     true,
          })
          .eq('appointment_id', id);

      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  // ── Realtime: مراقبة تغيير حالة الموعد ─────────────────
  static RealtimeChannel listenStatus(
      String id,
      void Function(String status) onUpdate,
      ) {
    return supabase
        .channel('appt-$id')
        .onPostgresChanges(
      event: PostgresChangeEvent.update,
      schema: 'public',
      table: 'appointments',
      filter: PostgresChangeFilter(
        column: 'id',
        type: PostgresChangeFilterType.eq, // ✅ التصحيح هنا
        value: id,
      ),
      callback: (payload) {
        final s = payload.newRecord['status'] as String?;
        if (s != null) onUpdate(s);
      },
    )
        .subscribe();
  }
}

// ============================================================
//  DRIVER APPOINTMENT SCREEN
// ============================================================
class DriverAppointmentScreen extends StatefulWidget {
  final String appointmentId;

  const DriverAppointmentScreen({
    super.key,
    required this.appointmentId,
  });

  @override
  State<DriverAppointmentScreen> createState() =>
      _DriverAppointmentScreenState();
}

class _DriverAppointmentScreenState extends State<DriverAppointmentScreen>
    with TickerProviderStateMixin {

  // ── State ──────────────────────────────────────────────
  AppointmentDetails? _appt;
  bool  _loading     = true;
  bool  _submitting  = false;
  bool  _hasError    = false;
  String? _resultMsg;
  bool  _accepted    = false;

  // Realtime
  RealtimeChannel? _channel;

  // Animations
  late final AnimationController _pulseCtrl;
  late final Animation<double>   _pulseAnim;
  late final AnimationController _resultCtrl;
  late final Animation<double>   _resultAnim;

  @override
  void initState() {
    super.initState();

    _pulseCtrl = AnimationController(
      vsync: this, duration: const Duration(seconds: 1))
      ..repeat(reverse: true);
    _pulseAnim = CurvedAnimation(
      parent: _pulseCtrl, curve: Curves.easeInOut);

    _resultCtrl = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500));
    _resultAnim = CurvedAnimation(
      parent: _resultCtrl, curve: Curves.elasticOut);

    _load();
    _listenRealtime();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _resultCtrl.dispose();
    _channel?.unsubscribe();
    super.dispose();
  }

  // ── تحميل الموعد ──────────────────────────────────────
  Future<void> _load() async {
    setState(() { _loading = true; _hasError = false; });
    final appt = await AppointmentService.fetch(widget.appointmentId);
    if (!mounted) return;
    setState(() {
      _appt     = appt;
      _loading  = false;
      _hasError = appt == null;
    });
  }

  // ── Realtime: تحديث الشاشة تلقائياً ──────────────────
  void _listenRealtime() {
    _channel = AppointmentService.listenStatus(
      widget.appointmentId,
      (status) {
        if (!mounted) return;
        if (_appt != null) {
          setState(() {
            _appt = AppointmentDetails(
              id:              _appt!.id,
              status:          status,
              containerNo:     _appt!.containerNo,
              containerSize:   _appt!.containerSize,
              agentCompany:    _appt!.agentCompany,
              driverName:      _appt!.driverName,
              confirmDeadline: _appt!.confirmDeadline,
              qrToken:         _appt!.qrToken,
            );
          });
        }
      },
    );
  }

  // ── قبول ──────────────────────────────────────────────
  Future<void> _accept() async {
    if (_submitting || _appt == null) return;
    setState(() => _submitting = true);
    HapticFeedback.heavyImpact();

    final res = await AppointmentService.accept(_appt!.id);

    if (!mounted) return;
    setState(() => _submitting = false);

    if (res.ok) {
      setState(() {
        _accepted  = true;
        _resultMsg = '✅ تم القبول — توجه للميناء الآن';
      });
      _resultCtrl.forward(from: 0);
      HapticFeedback.heavyImpact();
    } else {
      _showError(res.error ?? 'فشل القبول');
    }
  }

  // ── رفض ───────────────────────────────────────────────
  void _reject() {
    if (_submitting || _appt == null) return;
    _showRejectSheet();
  }

  Future<void> _confirmReject(String reason) async {
    Navigator.pop(context); // إغلاق sheet
    setState(() => _submitting = true);

    final res = await AppointmentService.reject(_appt!.id, reason);

    if (!mounted) return;
    setState(() => _submitting = false);

    if (res.ok) {
      setState(() => _resultMsg = '❌ تم الرفض — سيُعيَّن سائق بديل');
      _resultCtrl.forward(from: 0);
    } else {
      _showError(res.error ?? 'فشل الرفض');
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: const Color(0xFFEF4444),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080F0F),
      body: SafeArea(
        child: _loading
            ? _buildLoading()
            : _hasError
                ? _buildError()
                : _resultMsg != null
                    ? _buildResult()
                    : _buildMain(),
      ),
    );
  }

  // ── Loading ────────────────────────────────────────────
  Widget _buildLoading() => const Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center,
      children: [
        CircularProgressIndicator(
          color: Color(0xFF10B981), strokeWidth: 2),
        SizedBox(height: 16),
        Text('جارٍ تحميل الموعد...',
          style: TextStyle(color: Color(0xFF6B7280), fontSize: 13)),
      ]),
  );

  // ── Error ──────────────────────────────────────────────
  Widget _buildError() => Center(
    child: Column(mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.error_outline_rounded,
          color: Color(0xFFEF4444), size: 52),
        const SizedBox(height: 16),
        const Text('لم يُعثر على الموعد',
          style: TextStyle(color: Color(0xFFF0FDF4), fontSize: 16,
            fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        const Text('ربما انتهت صلاحيته',
          style: TextStyle(color: Color(0xFF6B7280), fontSize: 13)),
        const SizedBox(height: 24),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('رجوع',
            style: TextStyle(color: Color(0xFF10B981))),
        ),
      ]),
  );

  // ── Result (بعد القبول أو الرفض) ──────────────────────
  Widget _buildResult() {
    final isAccepted = _accepted;
    final color = isAccepted
        ? const Color(0xFF10B981)
        : const Color(0xFFEF4444);

    return ScaleTransition(
      scale: _resultAnim,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // أيقونة كبيرة
              Container(
                width: 110, height: 110,
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: color.withOpacity(0.4), width: 2)),
                child: Icon(
                  isAccepted
                      ? Icons.check_circle_rounded
                      : Icons.cancel_rounded,
                  color: color, size: 60),
              ),
              const SizedBox(height: 24),
              Text(
                _resultMsg!,
                style: TextStyle(
                  color: color, fontSize: 18,
                  fontWeight: FontWeight.w800),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),

              if (isAccepted) ...[
                // QR للدخول
                const SizedBox(height: 20),
                Container(
                  width: 160, height: 160,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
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
                              return QrImageView(
                                data: _appt!.qrToken,
                                version: QrVersions.auto,
                                size: qrSize,   // ← حجم محسوب وليس infinity
                                backgroundColor: Colors.white,
                                errorCorrectionLevel: QrErrorCorrectLevel.H,
                              );
                            },
                          )),
                      Text(
                        _appt?.qrToken ?? '',
                        style: const TextStyle(
                          color: Colors.black45, fontSize: 9,
                          fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'أظهر هذا الرمز عند بوابة الميناء',
                  style: TextStyle(
                    color: Color(0xFF6B7280), fontSize: 12),
                ),
              ] else ...[
                const Text(
                  'شكراً — سيُعيَّن سائق بديل تلقائياً',
                  style: TextStyle(
                    color: Color(0xFF6B7280), fontSize: 13),
                ),
              ],

              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: color.withOpacity(0.15),
                    foregroundColor: color,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: color.withOpacity(0.3))),
                  ),
                  child: const Text('رجوع',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── الشاشة الرئيسية ────────────────────────────────────
  Widget _buildMain() {
    final appt    = _appt!;
    final expired = appt.isExpired;
    final pending = appt.isPending && !expired;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(children: [

        // ── العنوان ──────────────────────────────────────
        const SizedBox(height: 10),
        Row(children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_ios_rounded,
              color: Color(0xFF6B7280), size: 20),
            onPressed: () => Navigator.pop(context)),
          const Expanded(
            child: Text('موعد جديد',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Color(0xFFF0FDF4), fontSize: 18,
                fontWeight: FontWeight.w800))),
          const SizedBox(width: 48),
        ]),
        const SizedBox(height: 24),

        // ── بطاقة الموعد ─────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF112020),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: pending
                  ? const Color(0xFF10B981).withOpacity(0.4)
                  : const Color(0xFF1A3030),
              width: pending ? 1.5 : 1,
            ),
            boxShadow: pending ? [BoxShadow(
              color: const Color(0xFF10B981).withOpacity(0.1),
              blurRadius: 20, offset: const Offset(0, 6),
            )] : null,
          ),
          child: Column(children: [

            // Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withOpacity(0.07),
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20))),
              child: Row(children: [
                AnimatedBuilder(
                  animation: _pulseAnim,
                  builder: (_, __) => Container(
                    width: 10, height: 10,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withOpacity(
                        pending
                            ? 0.5 + _pulseAnim.value * 0.5
                            : 0.3),
                      shape: BoxShape.circle,
                      boxShadow: pending ? [BoxShadow(
                        color: const Color(0xFF10B981).withOpacity(
                          _pulseAnim.value * 0.5),
                        blurRadius: 8,
                      )] : null,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  pending
                      ? 'يحتاج ردك الآن!'
                      : expired
                          ? 'انتهت المهلة'
                          : 'تم المعالجة',
                  style: TextStyle(
                    color: pending
                        ? const Color(0xFF10B981)
                        : const Color(0xFF6B7280),
                    fontSize: 13,
                    fontWeight: FontWeight.w700),
                ),
              ]),
            ),

            // التفاصيل
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [

                // الحاوية
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1A1A),
                    borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    Container(
                      width: 50, height: 50,
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(14)),
                      child: const Icon(Icons.inventory_2_rounded,
                        color: Color(0xFF10B981), size: 24)),
                    const SizedBox(width: 14),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(appt.containerNo,
                          style: const TextStyle(
                            color: Color(0xFFF0FDF4), fontSize: 18,
                            fontWeight: FontWeight.w800,
                            fontFamily: 'monospace')),
                        const SizedBox(height: 3),
                        Text('حاوية ${appt.containerSize}',
                          style: const TextStyle(
                            color: Color(0xFF6B7280), fontSize: 12)),
                      ])),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFF10B981).withOpacity(0.3))),
                      child: Text(appt.containerSize,
                        style: const TextStyle(
                          color: Color(0xFF10B981), fontSize: 13,
                          fontWeight: FontWeight.w700))),
                  ]),
                ),
                const SizedBox(height: 12),

                // الوكيل
                _InfoTile(
                  icon:  Icons.business_rounded,
                  label: 'الوكيل',
                  value: appt.agentCompany,
                ),
                const SizedBox(height: 8),

                // وقت الموعد
                _InfoTile(
                  icon:  Icons.access_time_rounded,
                  label: 'وقت التعيين',
                  value: _fmtTime(appt.confirmDeadline
                      .subtract(const Duration(minutes: 2))),
                ),
                const SizedBox(height: 20),

                // ── عداد الدقيقتين ───────────────────────
                if (pending) ...[
                  _Countdown(
                    deadline:  appt.confirmDeadline,
                    onExpired: () {
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(height: 20),
                ],

                // ── انتهت المهلة ──────────────────────────
                if (expired && appt.isPending) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withOpacity(0.07),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withOpacity(0.3))),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.timer_off_rounded,
                          color: Color(0xFFEF4444), size: 18),
                        SizedBox(width: 8),
                        Text('انتهت مهلة الرد — تم تعيين سائق بديل',
                          style: TextStyle(
                            color: Color(0xFFEF4444), fontSize: 12,
                            fontWeight: FontWeight.w600)),
                      ]),
                  ),
                  const SizedBox(height: 16),
                ],

                // ── أزرار القبول والرفض ───────────────────
                if (pending) ...[
                  Row(children: [
                    // زر الرفض
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _submitting ? null : _reject,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: const Text('رفض'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFEF4444),
                          side: const BorderSide(
                            color: Color(0xFFEF4444), width: 0.5),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    // زر القبول
                    Expanded(
                      flex: 2,
                      child: ElevatedButton.icon(
                        onPressed: _submitting ? null : _accept,
                        icon: _submitting
                            ? const SizedBox(
                                width: 18, height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                            : const Icon(Icons.check_rounded, size: 22),
                        label: Text(
                          _submitting ? 'جارٍ...' : 'قبول الموعد',
                          style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF10B981),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                          elevation: 4,
                          shadowColor: const Color(0xFF10B981)
                              .withOpacity(0.4),
                        ),
                      ),
                    ),
                  ]),
                ],

              ]),
            ),
          ]),
        ),

        const SizedBox(height: 16),

        // ── تحذير المهلة ──────────────────────────────────
        if (pending)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withOpacity(0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFF59E0B).withOpacity(0.2))),
            child: const Row(children: [
              Icon(Icons.warning_amber_rounded,
                color: Color(0xFFF59E0B), size: 16),
              SizedBox(width: 8),
              Expanded(child: Text(
                'الرفض يؤثر على تقييمك — عدم الرد يُطبّق خصم 10 نقاط',
                style: TextStyle(
                  color: Color(0xFFF59E0B), fontSize: 11))),
            ]),
          ),
      ]),
    );
  }

  // ── Reject Sheet ───────────────────────────────────────
  void _showRejectSheet() {
    String? selected;
    final reasons = [
      'خارج النطاق الجغرافي',
      'عطل في الشاحنة',
      'ظروف شخصية',
      'انتهاء وقت العمل',
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => Container(
          decoration: const BoxDecoration(
            color: Color(0xFF112020),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(24))),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
          child: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle
              Center(child: Container(width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A3030),
                  borderRadius: BorderRadius.circular(2)))),

              const Text('سبب الرفض',
                style: TextStyle(color: Color(0xFFF0FDF4),
                  fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              const Text('سيؤثر على تقييمك',
                style: TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
              const SizedBox(height: 16),

              // الأسباب
              ...reasons.map((r) => GestureDetector(
                onTap: () => setS(() => selected = r),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: selected == r
                        ? const Color(0xFFEF4444).withOpacity(0.1)
                        : const Color(0xFF0D1A1A),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: selected == r
                          ? const Color(0xFFEF4444).withOpacity(0.5)
                          : const Color(0xFF1A3030))),
                  child: Row(children: [
                    Icon(
                      selected == r
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_off_rounded,
                      color: selected == r
                          ? const Color(0xFFEF4444)
                          : const Color(0xFF6B7280),
                      size: 18),
                    const SizedBox(width: 10),
                    Text(r, style: TextStyle(
                      color: selected == r
                          ? const Color(0xFFF0FDF4)
                          : const Color(0xFF9CA3AF),
                      fontSize: 14)),
                  ]),
                ),
              )),

              const SizedBox(height: 12),

              // زر التأكيد
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: selected == null
                      ? null
                      : () => _confirmReject(selected!),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFEF4444),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        const Color(0xFFEF4444).withOpacity(0.3),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12))),
                  child: const Text('تأكيد الرفض',
                    style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15)),
                ),
              ),
            ]),
        ),
      ),
    );
  }

  String _fmtTime(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

// ============================================================
//  WIDGETS
// ============================================================

// ── عداد الدقيقتين ──────────────────────────────────────────
class _Countdown extends StatefulWidget {
  final DateTime deadline;
  final VoidCallback onExpired;

  const _Countdown({required this.deadline, required this.onExpired});

  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown>
    with SingleTickerProviderStateMixin {

  late Duration _remaining;
  late final AnimationController _urgency;
  late final Animation<double> _urgencyAnim;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _urgency = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 500))
      ..repeat(reverse: true);
    _urgencyAnim = CurvedAnimation(
      parent: _urgency, curve: Curves.easeInOut);

    _update();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(_update);
      if (_remaining.inSeconds <= 0) {
        _timer?.cancel();
        widget.onExpired();
      }
    });
  }

  void _update() {
    _remaining = widget.deadline.difference(DateTime.now());
    if (_remaining.isNegative) _remaining = Duration.zero;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _urgency.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final secs   = _remaining.inSeconds;
    final pct    = (secs / 120).clamp(0.0, 1.0);
    final urgent = secs < 30 && secs > 0;
    final color  = urgent
        ? const Color(0xFFEF4444)
        : const Color(0xFFF59E0B);
    final mm = (secs ~/ 60).toString().padLeft(2, '0');
    final ss = (secs % 60).toString().padLeft(2, '0');

    return AnimatedBuilder(
      animation: _urgencyAnim,
      builder: (_, __) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: color.withOpacity(
            urgent ? 0.05 + _urgencyAnim.value * 0.05 : 0.07),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: color.withOpacity(
              urgent ? 0.3 + _urgencyAnim.value * 0.2 : 0.25),
            width: urgent ? 1.5 : 1,
          ),
        ),
        child: Column(children: [
          // عنوان
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(
              urgent ? Icons.warning_amber_rounded : Icons.timer_rounded,
              color: color, size: 16),
            const SizedBox(width: 6),
            Text(
              urgent ? 'انتبه! الوقت ينفد' : 'مهلة الرد',
              style: TextStyle(color: color, fontSize: 12,
                fontWeight: FontWeight.w600)),
          ]),
          const SizedBox(height: 12),

          // العداد الكبير
          Text(
            '$mm:$ss',
            style: TextStyle(
              color: color,
              fontSize: 52,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
              letterSpacing: 6,
            ),
          ),
          const SizedBox(height: 12),

          // شريط التقدم
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              backgroundColor: color.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 6),

          Text(
            secs <= 0
                ? 'انتهت المهلة'
                : 'اقبل أو ارفض قبل انتهاء الوقت',
            style: TextStyle(
              color: color.withOpacity(0.7), fontSize: 11),
          ),
        ]),
      ),
    );
  }
}

// ── Info Tile ────────────────────────────────────────────────
class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoTile({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
    decoration: BoxDecoration(
      color: const Color(0xFF0D1A1A),
      borderRadius: BorderRadius.circular(10)),
    child: Row(children: [
      Icon(icon, color: const Color(0xFF6B7280), size: 16),
      const SizedBox(width: 10),
      Text(label, style: const TextStyle(
        color: Color(0xFF6B7280), fontSize: 12)),
      const Spacer(),
      Text(value, style: const TextStyle(
        color: Color(0xFF9CA3AF), fontSize: 13,
        fontWeight: FontWeight.w500)),
    ]),
  );
}
