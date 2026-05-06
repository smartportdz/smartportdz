// ============================================================
//  appointments_service.dart
//  Smart Port — خدمة المواعيد (Supabase)
// ============================================================

import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppointmentsService {
  final _db = Supabase.instance.client;

  // Realtime channel
  RealtimeChannel? _channel;
  final _streamCtrl =
      StreamController<List<Map<String, dynamic>>>.broadcast();

  // ── Fetch ──────────────────────────────────────────────
  /// جلب كل مواعيد يوم معين مع JOIN على السائق، الوكيل، الحاوية
  Future<List<Map<String, dynamic>>> fetchAppointments({
    DateTime? date,
    String? status,
  }) async {
    final slotDate =
    (date ?? DateTime.now()).toIso8601String().substring(0, 10);

    var query = _db
        .from('appointments')
        .select('''
        id,
        status,
        slot_date,
        assigned_at,
        confirm_deadline,
        qr_token,
        priority_score,
        rejection_reason,
        updated_at,
        drivers (
          id,
          name,
          phone,
          score,
          status
        ),
        agents (
          id,
          company_name,
          phone
        ),
        containers (
          id,
          container_no,
          size,
          status
        )
      ''')
        .eq('slot_date', slotDate);

    if (status != null && status != 'all') {
      query = query.eq('status', status);
    }

    final raw = await query.order('assigned_at', ascending: false);

    return List<Map<String, dynamic>>.from(
      raw.map((row) => _flatten(row)),
    );
  }

  /// تسطيح البيانات المتداخلة للاستخدام المباشر في الـ UI
  Map<String, dynamic> _flatten(Map<String, dynamic> row) {
    final driver    = row['drivers']    as Map<String, dynamic>?;
    final agent     = row['agents']     as Map<String, dynamic>?;
    final container = row['containers'] as Map<String, dynamic>?;

    return {
      'id':               row['id'],
      'status':           row['status'],
      'slot_date':        row['slot_date'],
      'assigned_at':      row['assigned_at'],
      'confirm_deadline': row['confirm_deadline'],
      'qr_token':         row['qr_token'],
      'priority_score':   row['priority_score'],
      'rejection_reason': row['rejection_reason'],
      'updated_at':       row['updated_at'],
      // Driver
      'driver_id':        driver?['id'],
      'driver_name':      driver?['name'],
      'driver_phone':     driver?['phone'],
      'driver_score':     driver?['score'],
      'driver_status':    driver?['status'],
      // Agent
      'agent_id':         agent?['id'],
      'agent_company':    agent?['company_name'],
      'agent_phone':      agent?['phone'],
      // Container
      'container_id':     container?['id'],
      'container_no':     container?['container_no'],
      'container_size':   container?['size'],
      'container_status': container?['status'],
    };
  }

  // ── Realtime ───────────────────────────────────────────
  /// الاستماع لتغييرات جدول appointments بـ Supabase Realtime
  Stream<List<Map<String, dynamic>>> listenAppointments({
    DateTime? date,
  }) {
    final slotDate =
        (date ?? DateTime.now()).toIso8601String().substring(0, 10);

    _channel?.unsubscribe();

    _channel = _db
        .channel('appointments_realtime_$slotDate')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'appointments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'slot_date',
            value: slotDate,
          ),
          callback: (_) async {
            // عند أي تغيير → أعد جلب كل البيانات
            try {
              final data =
                  await fetchAppointments(date: date ?? DateTime.now());
              _streamCtrl.add(data);
            } catch (e) {
              _streamCtrl.addError(e);
            }
          },
        )
        .subscribe();

    return _streamCtrl.stream;
  }

  // ── Actions ────────────────────────────────────────────
  /// إلغاء موعد — تغيير status إلى cancelled
  Future<void> cancelAppointment(String appointmentId) async {
    await _db
        .from('appointments')
        .update({
          'status':     'cancelled',
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', appointmentId)
        .inFilter('status', ['pending', 'confirmed']);
    // trg_release_container يتفعل تلقائياً في Supabase
  }

  /// جلب إحصائيات يوم معين
  Future<Map<String, int>> fetchStats({DateTime? date}) async {
    final slotDate =
        (date ?? DateTime.now()).toIso8601String().substring(0, 10);

    final data = await _db
        .from('appointments')
        .select('status')
        .eq('slot_date', slotDate);

    final stats = <String, int>{};
    for (final row in data) {
      final s = row['status'] as String? ?? 'unknown';
      stats[s] = (stats[s] ?? 0) + 1;
    }
    return stats;
  }

  /// جلب موعد واحد بالتفصيل
  Future<Map<String, dynamic>?> fetchAppointmentById(
      String appointmentId) async {
    final data = await _db
        .from('appointments')
        .select('''
          id, status, slot_date, assigned_at, confirm_deadline,
          qr_token, priority_score, rejection_reason, updated_at,
          drivers ( id, name, phone, score, status ),
          agents  ( id, company_name, phone ),
          containers ( id, container_no, size, status )
        ''')
        .eq('id', appointmentId)
        .maybeSingle();

    return data != null ? _flatten(data) : null;
  }

  /// استخدام v_active_appointments View مباشرة (للأداء)
  Future<List<Map<String, dynamic>>> fetchActiveAppointments() async {
    return await _db
        .from('v_active_appointments')
        .select()
        .order('assigned_at', ascending: false);
  }

  /// إضافة slots يدوياً (للـ Admin)
  Future<Map<String, dynamic>> addSlotsManual(int count) async {
    final result = await _db.rpc(
      'fn_add_slots_manual',
      params: {'p_count': count},
    );
    return result as Map<String, dynamic>;
  }

  /// جلب حالة الميناء اللحظية
  Future<Map<String, dynamic>> getPortStatus() async {
    final result = await _db.rpc('rpc_get_port_status');
    return result as Map<String, dynamic>;
  }

  /// تحديث الـ driver_id (تعيين سائق بديل يدوياً — للـ Admin فقط)
  Future<void> reassignDriver({
    required String appointmentId,
    required String newDriverId,
  }) async {
    await _db
        .from('appointments')
        .update({
          'driver_id':  newDriverId,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', appointmentId);
    // trg_notify_replacement يتفعل تلقائياً
  }

  // ── Cleanup ────────────────────────────────────────────
  void dispose() {
    _channel?.unsubscribe();
    _streamCtrl.close();
  }
}
