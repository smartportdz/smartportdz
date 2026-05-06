// ============================================================
//  supabase_service.dart
//  الخدمة المركزية للتواصل مع Supabase
//  Smart Port — v1.0.0
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';


final supabase = Supabase.instance.client;

class AppointmentModel {
  final String id;
  final String driverName;
  final String driverPhone;
  final double driverScore;
  final String containerNo;
  final String containerSize;
  final String status;
  final DateTime assignedAt;
  final DateTime confirmDeadline;
  final String qrToken;
  final String agentCompany;

  const AppointmentModel({
    required this.id,
    required this.driverName,
    required this.driverPhone,
    required this.driverScore,
    required this.containerNo,
    required this.containerSize,
    required this.status,
    required this.assignedAt,
    required this.confirmDeadline,
    required this.qrToken,
    required this.agentCompany,
  });

  factory AppointmentModel.fromJson(Map<String, dynamic> j) {
    return AppointmentModel(
      id:              j['appointment_id'] as String,
      driverName:      j['driver_name'] as String,
      driverPhone:     j['driver_phone'] as String,
      driverScore:     (j['driver_score'] as num).toDouble(),
      containerNo:     j['container_no'] as String? ?? '---',
      containerSize:   j['container_size'] as String? ?? '---',
      status:          j['status'] as String,
      assignedAt:      DateTime.parse(j['assigned_at'] as String),
      confirmDeadline: DateTime.parse(j['confirm_deadline'] as String),
      qrToken:         j['qr_token'] as String,
      agentCompany:    j['agent_company'] as String? ?? '---',
    );
  }
}

class GateLogEntry {
  final String id;
  final String truckPlate;
  final String driverName;
  final String containerNo;
  final String eventType; // 'entry' | 'exit'
  final DateTime eventTime;

  const GateLogEntry({
    required this.id,
    required this.truckPlate,
    required this.driverName,
    required this.containerNo,
    required this.eventType,
    required this.eventTime,
  });

  factory GateLogEntry.fromJson(Map<String, dynamic> j) {
    return GateLogEntry(
      id:          j['id'] as String,
      truckPlate:  j['trucks']?['plate_number'] as String? ?? '---',
      driverName:  j['drivers']?['name'] as String? ?? '---',
      containerNo: '---', // يُحدَّث لاحقاً من appointments
      eventType:   j['event_type'] as String,
      eventTime:   DateTime.parse(j['event_time'] as String),
    );
  }
}

class PortCapacity {
  final int availableSlots;
  final int totalExits;
  final int allocatedSlots;
  final int usedSlots;

  const PortCapacity({
    required this.availableSlots,
    required this.totalExits,
    required this.allocatedSlots,
    required this.usedSlots,
  });

  factory PortCapacity.fromJson(Map<String, dynamic> j) {
    return PortCapacity(
      availableSlots: j['available_slots'] as int,
      totalExits:     j['total_exits'] as int,
      allocatedSlots: (j['total_allocated'] as num?)?.toInt() ?? 0,
      usedSlots:      (j['total_used'] as num?)?.toInt() ?? 0,
    );
  }
}

class VerifyResult {
  final String appointmentId;
  final String driverName;
  final String driverPhone;
  final double driverScore;
  final String truckPlate;
  final String containerNo;
  final String containerSize;
  final String agentCompany;
  final bool isValid;
  final String? invalidReason;

  const VerifyResult({
    required this.appointmentId,
    required this.driverName,
    required this.driverPhone,
    required this.driverScore,
    required this.truckPlate,
    required this.containerNo,
    required this.containerSize,
    required this.agentCompany,
    required this.isValid,
    this.invalidReason,
  });

  factory VerifyResult.invalid(String reason) {
    return VerifyResult(
      appointmentId: '',
      driverName: 'مجهول',
      driverPhone: '---',
      driverScore: 0,
      truckPlate: '---',
      containerNo: '---',
      containerSize: '---',
      agentCompany: '---',
      isValid: false,
      invalidReason: reason,
    );
  }
}

// ============================================================
//  GATE SERVICE
// ============================================================
class GateService {

  // ── التحقق من رمز QR ──────────────────────────────────────
  static Future<VerifyResult> verifyQrToken(String qrToken) async {
    try {
      final res = await supabase
          .from('v_active_appointments')
          .select()
          .eq('qr_token', qrToken)
          .eq('status', 'confirmed')
          .maybeSingle();
print(res);
      if (res == null) {
        return VerifyResult.invalid('لا يوجد موعد مؤكد لهذا الرمز');
      }

      final driverId = res['driver_id'];
      if (driverId == null) {
        return VerifyResult.invalid('السائق غير مرتبط بالموعد');
      }

      // جلب لوحة الشاحنة من truck_queue → trucks
      final truckRes = await supabase
          .from('trucks')
          .select('plate_number')
          .eq('owner_id', res['driver_id'] ?? '')
          .maybeSingle();
print(truckRes);
      final plate = truckRes?['plate_number'] as String? ?? '---';
      print(plate);

      return VerifyResult(
        appointmentId: res['appointment_id'] as String,
        driverName:    res['driver_name'] as String,
        driverPhone:   res['driver_phone'] as String,
        driverScore:   (res['driver_score'] as num).toDouble(),
        truckPlate:    plate,
        containerNo:   res['container_no'] as String? ?? '---',
        containerSize: res['container_size'] as String? ?? '---',
        agentCompany:  res['agent_company'] as String? ?? '---',
        isValid:       true,
      );
    } catch (e) {
      return VerifyResult.invalid('خطأ في الاتصال: ${e.toString()}');
    }
  }

  // ── تسجيل دخول/خروج ──────────────────────────────────────
  static Future<bool> logGateEvent({
    required String appointmentId,
    required String eventType,
    required String qrToken,   // 🔥 أضف هذا// 'entry' | 'exit'
    String? notes,
  }) async {
    try {
      print(appointmentId);
      // 1. جلب بيانات الموعد للحصول على truck_id و driver_id
      final appt = await supabase
          .from('appointments')
          .select('driver_id, container_id')
          .eq('id', appointmentId)
          .single();

      // 2. جلب truck من truck_queue
      final truck = await supabase
          .from('trucks')
          .select()
          .eq('owner_id', appt['driver_id'])
          .maybeSingle();

      // 3. إدراج سجل البوابة
      await supabase.from('gate_logs').insert({
        'truck_id':    truck?['id'],
        'driver_id':   appt['driver_id'],
        'event_type':  eventType,
        'qr_token':    qrToken,   // 🔥 هذا هو الحل
        'verified_by': supabase.auth.currentUser?.id,
        'notes':       notes,
      });

      // 4. تحديث حالة الموعد (اختياري عند الخروج)
      if (eventType == 'exit') {
        await supabase
            .from('appointments')
            .update({'status': 'completed'})
            .eq('id', appointmentId);
      }

      // ملاحظة: port_capacity يُحدَّث تلقائياً عبر Trigger في قاعدة البيانات

      return true;
    } catch (e) {
      return false;
    }
  }

  // ── جلب سجل اليوم ─────────────────────────────────────────
  static Future<List<GateLogEntry>> fetchTodayLogs() async {
    try {
      final today = DateTime.now();
      final start = DateTime(today.year, today.month, today.day)
          .toIso8601String();

      final res = await supabase
          .from('gate_logs')
          .select('*, trucks(plate_number), drivers(name)')
          .gte('event_time', start)
          .order('event_time', ascending: false)
          .limit(50);

      return (res as List)
          .map((e) => GateLogEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ── جلب القدرة الاستيعابية اللحظية ───────────────────────
  static Future<PortCapacity?> fetchCapacity() async {
    try {
      final today = DateTime.now();
      final dateStr =
          '${today.year}-${today.month.toString().padLeft(2, '0')}'
          '-${today.day.toString().padLeft(2, '0')}';

      final res = await supabase
          .from('v_daily_capacity')
          .select()
          .eq('slot_date', dateStr)
          .maybeSingle();

      if (res == null) return null;
      return PortCapacity.fromJson(res as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  // ── Realtime: مراقبة التغييرات على gate_logs ──────────────
  static RealtimeChannel listenToGateLogs(
      void Function(GateLogEntry) onNew) {
    return supabase
        .channel('gate-logs-channel')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'gate_logs',
          callback: (payload) {
            final entry =
                GateLogEntry.fromJson(payload.newRecord);
            onNew(entry);
          },
        )
        .subscribe();
  }

  // ── Realtime: مراقبة port_capacity ───────────────────────
  static RealtimeChannel listenToCapacity(
      void Function(PortCapacity) onUpdate) {
    return supabase
        .channel('capacity-channel')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'port_capacity',
          callback: (payload) async {
            final cap = await fetchCapacity();
            if (cap != null) onUpdate(cap);
          },
        )
        .subscribe();
  }
}

// ============================================================
//  AGENT SERVICE
// ============================================================
class AgentService {

  // ── جلب معرّف الوكيل الحالي ───────────────────────────────
  static Future<String?> _getAgentId() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return null;

    final res = await supabase
        .from('agents')
        .select('id')
        .eq('user_id', userId)
        .maybeSingle();

    return res?['id'] as String?;
  }

  // ── جلب المواعيد النشطة للوكيل ───────────────────────────
  static Future<List<AppointmentModel>> fetchActiveAppointments() async {
    try {
      final agentId = await _getAgentId();
      if (agentId == null) return [];

      final today = DateTime.now();
      final dateStr =
          '${today.year}-${today.month.toString().padLeft(2, '0')}'
          '-${today.day.toString().padLeft(2, '0')}';

      final res = await supabase
          .from('v_active_appointments')
          .select()
          .eq('agent_company', agentId) // سيُعدَّل حسب الـ view
          .eq('slot_date', dateStr)
          .order('assigned_at', ascending: false);

      return (res as List)
          .map((e) =>
              AppointmentModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  // ── جلب كل المواعيد (مع فلتر اختياري) ────────────────────
  static Future<List<AppointmentModel>> fetchAppointments({
    String? statusFilter,
  }) async {
    try {
      print("\n==============================");
      print("🚀 FETCH APPOINTMENTS START");
      print("STATUS FILTER => $statusFilter");

      final agentId = await _getAgentId();
      print("AGENT ID => $agentId");

      if (agentId == null) {
        print("❌ AGENT ID IS NULL");
        return [];
      }

      var query = supabase
          .from('v_active_appointments')
          .select('*');

      print("📦 BASE QUERY CREATED");

      if (statusFilter != null && statusFilter.isNotEmpty && statusFilter != 'all') {
        query = query.eq('status', statusFilter);
        print("🔹 APPLIED STATUS FILTER => $statusFilter");
      }

      query = query.eq('agent_id', agentId);
      print("🔹 APPLIED AGENT FILTER => $agentId");

      final res = await query
          .order('assigned_at', ascending: false)
          .limit(100);

      print("📊 RAW RESULT COUNT => ${(res as List).length}");
      print("📊 RAW RESULT => $res");

      print("==============================\n");

      return (res as List)
          .map((e) => AppointmentModel.fromJson(e))
          .toList();

    } catch (e, st) {
      print("❌ ERROR => $e");
      print(st);
      return [];
    }
  }

  // ── جلب السلوتات المخصصة للوكيل ───────────────────────────
  static Future<Map<String, int>> fetchSlotAllocation() async {
    try {
      final agentId = await _getAgentId();
      if (agentId == null) return {};

      final today = DateTime.now();
      final dateStr =
          '${today.year}-${today.month.toString().padLeft(2, '0')}'
          '-${today.day.toString().padLeft(2, '0')}';

      final res = await supabase
          .from('agent_slot_allocations')
          .select('allocated_slots, used_slots')
          .eq('agent_id', agentId)
          .eq('slot_date', dateStr)
          .maybeSingle();

      if (res == null) return {'allocated': 0, 'used': 0, 'available': 0};

      final allocated = res['allocated_slots'] as int;
      final used      = res['used_slots'] as int;

      return {
        'allocated': allocated,
        'used':      used,
        'available': allocated - used,
      };
    } catch (_) {
      return {};
    }
  }

  // ── تأكيد تسليم الـ Bon ───────────────────────────────────


  // ── Realtime: مراقبة المواعيد ─────────────────────────────
  static RealtimeChannel listenToAppointments(
      void Function() onUpdate) {
    return supabase
        .channel('appointments-channel')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'appointments',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }

  // ── Realtime: مراقبة السلوتات ─────────────────────────────
  static RealtimeChannel listenToSlots(void Function() onUpdate) {
    return supabase
        .channel('slots-channel')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'agent_slot_allocations',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }


  static Future<List<AppointmentModel>> fetchAppointmentsid({
    String? statusFilter,
    DateTime? date,
  }) async {
    final agentId = await _getAgentId();
    if (agentId == null) return [];

    final slotDate = date ?? DateTime.now();
    final dateStr =
        '${slotDate.year}-'
        '${slotDate.month.toString().padLeft(2, '0')}-'
        '${slotDate.day.toString().padLeft(2, '0')}';

    // بناء الـ query بدون تنفيذ
    var query = supabase
        .from('appointments')
        .select("""
        id, status, slot_date, assigned_at, confirm_deadline,
        qr_token, priority_score, rejection_reason, updated_at,
        drivers(id, name, phone, score, status),
        agents(id, company_name, phone),
        containers(id, container_no, size, status)
      """)
        .eq('agent_id', agentId)
        .eq('slot_date', dateStr);

    // فلترة الحالة (اختياري)
    if (statusFilter != null && statusFilter != 'all') {
      query = query.eq('status', statusFilter);
    }

    // التنفيذ يكون في النهاية فقط
    final res = await query.order('assigned_at', ascending: false);

    return (res as List).map((e) {
      final map = Map<String, dynamic>.from(e as Map);

      final driver = e['drivers'] as Map?;
      final container = e['containers'] as Map?;

      map['driver_id'] = driver?['id'];
      map['driver_name'] = driver?['name'] ?? '---';
      map['driver_phone'] = driver?['phone'] ?? '---';
      map['driver_score'] = driver?['score'] ?? 100;

      map['container_no'] = container?['container_no'] ?? '---';
      map['container_size'] = container?['size'] ?? '---';
      map['container_status'] = container?['status'] ?? '---';

      map['appointment_id'] = e['id'];

      return AppointmentModel.fromJson(map);
    }).toList();
  }
}
