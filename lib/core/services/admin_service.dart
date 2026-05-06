// ============================================================
//  admin_service.dart — النسخة المُصلَحة
//  الإصلاحات:
//  ✅ listenPortStatus لا تستمع لـ appointments (مصدر الفوضى)
//  ✅ fetchAgentStats بـ query واحد بدلاً من N+1
//  ✅ دوال granular منفصلة بدلاً من _loadAll دائماً
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

// ============================================================
//  MODELS — بدون تغيير
// ============================================================

class PortStatus {
  final int availableSlots;
  final int totalExits;
  final int totalAppointments;
  final int pendingAppointments;
  final int confirmedAppointments;
  final int completedAppointments;
  final int containersAvailable;
  final int driversAvailable;
  final String status;
  final DateTime? updatedAt;

  const PortStatus({
    required this.availableSlots,
    required this.totalExits,
    required this.totalAppointments,
    required this.pendingAppointments,
    required this.confirmedAppointments,
    required this.completedAppointments,
    required this.containersAvailable,
    required this.driversAvailable,
    required this.status,
    this.updatedAt,
  });

  factory PortStatus.fromJson(Map<String, dynamic> j) => PortStatus(
    availableSlots:        (j['available_slots']        as num?)?.toInt() ?? 0,
    totalExits:            (j['total_exits']             as num?)?.toInt() ?? 0,
    totalAppointments:     (j['total_appointments']      as num?)?.toInt() ?? 0,
    pendingAppointments:   (j['pending_appointments']    as num?)?.toInt() ?? 0,
    confirmedAppointments: (j['confirmed_appointments']  as num?)?.toInt() ?? 0,
    completedAppointments: (j['completed_appointments']  as num?)?.toInt() ?? 0,
    containersAvailable:   (j['containers_available']    as num?)?.toInt() ?? 0,
    driversAvailable:      (j['drivers_available']       as num?)?.toInt() ?? 0,
    status:                j['port_status'] as String?  ?? 'no_data',
    updatedAt: j['updated_at'] != null
        ? DateTime.tryParse(j['updated_at'] as String)
        : null,
  );

  factory PortStatus.empty() => const PortStatus(
    availableSlots: 0, totalExits: 0, totalAppointments: 0,
    pendingAppointments: 0, confirmedAppointments: 0,
    completedAppointments: 0, containersAvailable: 0,
    driversAvailable: 0, status: 'no_data',
  );
}

class AgentStats {
  final String agentId;
  final String companyName;
  final int allocatedSlots;
  final int usedSlots;
  final int totalAppointments;
  final int completedToday;
  final int containersReady;

  const AgentStats({
    required this.agentId,
    required this.companyName,
    required this.allocatedSlots,
    required this.usedSlots,
    required this.totalAppointments,
    required this.completedToday,
    required this.containersReady,
  });

  double get usagePercent =>
      allocatedSlots == 0 ? 0 : (usedSlots / allocatedSlots).clamp(0, 1);

  factory AgentStats.fromJson(Map<String, dynamic> j) => AgentStats(
    agentId:          j['agent_id']           as String,
    companyName:      j['company_name']        as String?  ?? '---',
    allocatedSlots:   (j['allocated_slots']    as num?)?.toInt() ?? 0,
    usedSlots:        (j['used_slots']         as num?)?.toInt() ?? 0,
    totalAppointments:(j['total_appointments'] as num?)?.toInt() ?? 0,
    completedToday:   (j['completed_today']    as num?)?.toInt() ?? 0,
    containersReady:  (j['containers_ready']   as num?)?.toInt() ?? 0,
  );
}

class DriverStats {
  final String driverId;
  final String name;
  final String phone;
  final double score;
  final String status;
  final int completedToday;
  final int totalPenalties;

  const DriverStats({
    required this.driverId, required this.name, required this.phone,
    required this.score, required this.status,
    required this.completedToday, required this.totalPenalties,
  });

  factory DriverStats.fromJson(Map<String, dynamic> j) => DriverStats(
    driverId:       j['driver_id']        as String,
    name:           j['name']             as String?  ?? '---',
    phone:          j['phone']            as String?  ?? '---',
    score:          (j['score']           as num?)?.toDouble() ?? 0,
    status:         j['status']           as String?  ?? 'available',
    completedToday: (j['completed']       as num?)?.toInt() ?? 0,
    totalPenalties: (j['total_penalties'] as num?)?.toInt() ?? 0,
  );
}

class LoadingActivity {
  final String containerNo;
  final String containerSize;
  final String driverName;
  final String truckPlate;
  final String agentCompany;
  final DateTime loadedAt;

  const LoadingActivity({
    required this.containerNo, required this.containerSize,
    required this.driverName,  required this.truckPlate,
    required this.agentCompany, required this.loadedAt,
  });

  factory LoadingActivity.fromJson(Map<String, dynamic> j) => LoadingActivity(
    containerNo:   j['container_no']   as String?  ?? '---',
    containerSize: j['container_size'] as String?  ?? '---',
    driverName:    j['driver_name']    as String?  ?? '---',
    truckPlate:    j['truck_plate']    as String?  ?? '---',
    agentCompany:  j['agent_company']  as String?  ?? '---',
    loadedAt: DateTime.parse(j['loaded_at'] as String),
  );
}

class GateActivity {
  final String truckPlate;
  final String driverName;
  final String eventType;
  final DateTime eventTime;

  const GateActivity({
    required this.truckPlate, required this.driverName,
    required this.eventType,  required this.eventTime,
  });

  factory GateActivity.fromJson(Map<String, dynamic> j) => GateActivity(
    truckPlate: j['trucks']?['plate_number']  as String? ?? '---',
    driverName: j['drivers']?['name']          as String? ?? '---',
    eventType:  j['event_type']                as String,
    eventTime:  DateTime.parse(j['event_time'] as String),
  );
}

// ============================================================
//  ADMIN SERVICE — المُصلَح
// ============================================================
class AdminService {

  // ── 1. حالة الميناء اللحظية ──────────────────────────────
  static Future<PortStatus> fetchPortStatus() async {
    try {
      final res = await supabase.rpc('rpc_get_port_status');
      return PortStatus.fromJson(res as Map<String, dynamic>);
    } catch (_) { return PortStatus.empty(); }
  }

  // ── 2. إحصائيات الوكلاء — ✅ FIXED: query واحد بدلاً من N+1
  static Future<List<AgentStats>> fetchAgentStats() async {
    try {
      final today = _today();

      // ✅ جلب كل البيانات في 3 queries موازية بدلاً من N*2
      final results = await Future.wait([
        // الوكلاء النشطون
        supabase
            .from('agents')
            .select('id, company_name')
            .eq('is_active', true),

        // كل تخصيصات اليوم
        supabase
            .from('agent_slot_allocations')
            .select('agent_id, allocated_slots, used_slots')
            .eq('slot_date', today),

        // كل مواعيد اليوم مع الوكيل
        supabase
            .from('appointments')
            .select('agent_id, status')
            .eq('slot_date', today),

        // عدد الحاويات المتاحة (واحد للكل)
        supabase
            .from('containers')
            .select('id')
            .eq('status', 'onboard')
            .eq('is_deleted', false),
      ]);

      final agents      = results[0] as List;
      final allocations = results[1] as List;
      final appts       = results[2] as List;
      final containers  = results[3] as List;
      final containersCount = containers.length;

      // ✅ بناء Maps للبحث السريع O(1)
      final allocMap = <String, Map>{};
      for (final a in allocations) {
        allocMap[a['agent_id'] as String] = a as Map;
      }

      // حساب إحصائيات المواعيد لكل وكيل
      final apptCount     = <String, int>{};
      final completedCount = <String, int>{};
      for (final a in appts) {
        final agentId = a['agent_id'] as String;
        apptCount[agentId] = (apptCount[agentId] ?? 0) + 1;
        if (a['status'] == 'completed') {
          completedCount[agentId] = (completedCount[agentId] ?? 0) + 1;
        }
      }

      return agents.map<AgentStats>((agent) {
        final agentId = agent['id'] as String;
        final alloc   = allocMap[agentId];
        return AgentStats(
          agentId:          agentId,
          companyName:      agent['company_name'] as String? ?? '---',
          allocatedSlots:   alloc?['allocated_slots'] as int? ?? 0,
          usedSlots:        alloc?['used_slots']      as int? ?? 0,
          totalAppointments: apptCount[agentId]       ?? 0,
          completedToday:    completedCount[agentId]  ?? 0,
          containersReady:   containersCount,
        );
      }).toList();

    } catch (e) {
      return [];
    }
  }

  // ── 3. إحصائيات السائقين ─────────────────────────────────
  static Future<List<DriverStats>> fetchDriverStats() async {
    try {
      final res = await supabase
          .from('v_driver_daily_stats')
          .select()
          .eq('stat_date', _today())
          .order('completed', ascending: false)
          .limit(20);

      return (res as List).map((e) {
        final map = Map<String, dynamic>.from(e as Map);
        map['driver_id']      = e['driver_id'];
        map['total_penalties'] = 0;
        return DriverStats.fromJson(map);
      }).toList();
    } catch (_) { return []; }
  }

  // ── 4. آخر التحميلات ─────────────────────────────────────
  static Future<List<LoadingActivity>> fetchRecentLoadings() async {
    try {
      final res = await supabase
          .from('v_loading_details')
          .select()
          .order('loaded_at', ascending: false)
          .limit(15);
      return (res as List)
          .map((e) => LoadingActivity.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) { return []; }
  }

  // ── 5. نشاط البوابة اليوم ────────────────────────────────
  static Future<List<GateActivity>> fetchGateActivity() async {
    try {
      final res = await supabase
          .from('gate_logs')
          .select('event_type, event_time, trucks(plate_number), drivers(name)')
          .gte('event_time', '${_today()}T00:00:00')
          .order('event_time', ascending: false)
          .limit(20);
      return (res as List)
          .map((e) => GateActivity.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) { return []; }
  }

  // ── 6. فتح Slots يدوياً ───────────────────────────────────
  static Future<({bool ok, int added, String? error})> addSlots(int count) async {
    try {
      final res  = await supabase.rpc('fn_add_slots_manual', params: {'p_count': count});
      final data = res as Map<String, dynamic>;
      return (ok: data['success'] as bool? ?? false, added: data['added'] as int? ?? 0, error: null);
    } catch (e) {
      return (ok: false, added: 0, error: e.toString());
    }
  }

  // ── 7. الفتح الصباحي اليدوي ──────────────────────────────
  static Future<bool> triggerDailyReset() async {
    try {
      await supabase.rpc('fn_daily_slot_reset');
      return true;
    } catch (_) { return false; }
  }

  // ── 8. الإعدادات ──────────────────────────────────────────
  static Future<Map<String, dynamic>?> fetchSettings() async {
    try {
      return await supabase.from('port_settings').select().maybeSingle();
    } catch (_) { return null; }
  }

  static Future<bool> updateSettings({
    required int  dailyCapacity,
    required bool autoOpenSlots,
    required int  confirmMinutes,
    required int  avg_service_minutes,
    required int  entryDelay,
  }) async {
    try {
      await supabase.from('port_settings').update({
        'daily_capacity':      dailyCapacity,
        'auto_open_slots':     autoOpenSlots,
        'confirm_minutes':     confirmMinutes,
        'avg_service_minutes': avg_service_minutes,
        'buffer_minutes':      entryDelay,
        'updated_at':          DateTime.now().toIso8601String(),
      }).not('id', 'is', null);
      return true;
    } catch (_) { return false; }
  }

  // ── 9. Realtime — ✅ FIXED ────────────────────────────────
  // ✅ إصلاح: port_capacity فقط، بدون appointments
  // appointments تتغير كل دقيقتين وكانت تُطلق _loadAll() دائماً
  static RealtimeChannel listenPortStatus(void Function() onUpdate) {
    return supabase
        .channel('admin-port-status')
        .onPostgresChanges(
          event:  PostgresChangeEvent.all,
          schema: 'public',
          table:  'port_capacity',      // ← port_capacity فقط
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }

  // ✅ Realtime منفصل للمواعيد — يُطلق callback خفيف
  static RealtimeChannel listenAppointments(void Function() onUpdate) {
    return supabase
        .channel('admin-appointments')
        .onPostgresChanges(
          event:  PostgresChangeEvent.all,
          schema: 'public',
          table:  'appointments',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }

  static RealtimeChannel listenGate(void Function() onUpdate) {
    return supabase
        .channel('admin-gate')
        .onPostgresChanges(
          event:  PostgresChangeEvent.insert,
          schema: 'public',
          table:  'gate_logs',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }

  static RealtimeChannel listenLoadings(void Function() onUpdate) {
    return supabase
        .channel('admin-loadings')
        .onPostgresChanges(
          event:  PostgresChangeEvent.insert,
          schema: 'public',
          table:  'container_loadings',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }

  // ── Helper ────────────────────────────────────────────────
  static String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2,'0')}'
        '-${n.day.toString().padLeft(2,'0')}';
  }
}
