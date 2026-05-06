// ============================================================
//  user_management_service.dart
//  خدمة إدارة المستخدمين — السائقون والوكلاء
//  Smart Port v1.0.0
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

// ============================================================
//  MODELS
// ============================================================

class DriverModel {
  final String  id;
  final String  name;
  final String  phone;
  final double  score;
  final String  status;
  final int     dailyLimit;
  final bool    isActive;
  final double? latitude;
  final double? longitude;
  // من جدول users
  final String? email;
  final String? userId;

  // إحصائيات
  final int completedToday;
  final int totalPenalties;
  final int activeContracts;

  const DriverModel({
    required this.id,
    required this.name,
    required this.phone,
    required this.score,
    required this.status,
    required this.dailyLimit,
    required this.isActive,
    this.latitude,
    this.longitude,
    this.email,
    this.userId,
    this.completedToday = 0,
    this.totalPenalties = 0,
    this.activeContracts = 0,
  });

  factory DriverModel.fromJson(Map<String, dynamic> j) => DriverModel(
    id:          j['id']          as String,
    name:        j['name']        as String? ?? '---',
    phone:       j['phone']       as String? ?? '---',
    score:       (j['score']      as num?)?.toDouble() ?? 100,
    status:      j['status']      as String? ?? 'available',
    dailyLimit:  (j['daily_limit'] as num?)?.toInt() ?? 1,
    isActive:    j['is_active']   as bool? ?? true,
    latitude:    (j['latitude']   as num?)?.toDouble(),
    longitude:   (j['longitude']  as num?)?.toDouble(),
    email:       j['email']       as String?,
    userId:      j['user_id']     as String?,
    completedToday: (j['completed_today'] as num?)?.toInt() ?? 0,
    totalPenalties: (j['total_penalties'] as num?)?.toInt() ?? 0,
    activeContracts:(j['active_contracts'] as num?)?.toInt() ?? 0,
  );

  DriverModel copyWith({
    String? name, String? phone, double? score,
    String? status, int? dailyLimit, bool? isActive,
  }) => DriverModel(
    id: id, userId: userId, email: email,
    latitude: latitude, longitude: longitude,
    completedToday: completedToday,
    totalPenalties: totalPenalties,
    activeContracts: activeContracts,
    name:       name       ?? this.name,
    phone:      phone      ?? this.phone,
    score:      score      ?? this.score,
    status:     status     ?? this.status,
    dailyLimit: dailyLimit ?? this.dailyLimit,
    isActive:   isActive   ?? this.isActive,
  );
}

class AgentModel {
  final String id;
  final String userId;
  final String companyName;
  final String phone;
  final bool   isActive;
  final String? email;
  final String? fullName;

  // إحصائيات
  final int allocatedSlots;
  final int usedSlots;
  final int totalContracts;
  final int completedToday;

  const AgentModel({
    required this.id,
    required this.userId,
    required this.companyName,
    required this.phone,
    required this.isActive,
    this.email,
    this.fullName,
    this.allocatedSlots = 0,
    this.usedSlots = 0,
    this.totalContracts = 0,
    this.completedToday = 0,
  });

  factory AgentModel.fromJson(Map<String, dynamic> j) => AgentModel(
    id:          j['id']           as String,
    userId:      j['user_id']      as String,
    companyName: j['company_name'] as String? ?? '---',
    phone:       j['phone']        as String? ?? '---',
    isActive:    j['is_active']    as bool?   ?? true,
    email:       j['email']        as String?,
    fullName:    j['full_name']    as String?,
    allocatedSlots: (j['allocated_slots'] as num?)?.toInt() ?? 0,
    usedSlots:   (j['used_slots']  as num?)?.toInt() ?? 0,
    totalContracts:(j['total_contracts'] as num?)?.toInt() ?? 0,
    completedToday:(j['completed_today'] as num?)?.toInt() ?? 0,
  );

  AgentModel copyWith({
    String? companyName, String? phone, bool? isActive}) => AgentModel(
    id: id, userId: userId, email: email, fullName: fullName,
    allocatedSlots: allocatedSlots, usedSlots: usedSlots,
    totalContracts: totalContracts, completedToday: completedToday,
    companyName: companyName ?? this.companyName,
    phone:       phone       ?? this.phone,
    isActive:    isActive    ?? this.isActive,
  );
}

class ContractModel {
  final String  id;
  final String  agentId;
  final String  agentName;
  final String  driverId;
  final String  driverName;
  final DateTime startDate;
  final DateTime? endDate;
  final bool    isActive;

  const ContractModel({
    required this.id,
    required this.agentId,
    required this.agentName,
    required this.driverId,
    required this.driverName,
    required this.startDate,
    this.endDate,
    required this.isActive,
  });

  factory ContractModel.fromJson(Map<String, dynamic> j) => ContractModel(
    id:         j['id']         as String,
    agentId:    j['agent_id']   as String,
    agentName:  j['agents']?['company_name'] as String? ?? '---',
    driverId:   j['driver_id']  as String,
    driverName: j['drivers']?['name'] as String? ?? '---',
    startDate:  DateTime.parse(j['start_date'] as String),
    endDate:    j['end_date'] != null
        ? DateTime.tryParse(j['end_date'] as String)
        : null,
    isActive:   j['is_active']  as bool? ?? true,
  );

  bool get isExpired =>
      endDate != null && DateTime.now().isAfter(endDate!);
}

// ============================================================
//  USER MANAGEMENT SERVICE
// ============================================================
class UserManagementService {

  // ══════════════════════════════════════════════════════════
  //  DRIVERS
  // ══════════════════════════════════════════════════════════

  static Future<List<DriverModel>> fetchDrivers({
    bool? activeOnly,
    String? statusFilter,
  }) async {
    try {
      final today = _today();

      var query = supabase
          .from('drivers')
          .select('''
            *,
            agent_driver_contracts!left(id, is_active)
          ''');

      if (activeOnly == true) query = query.eq('is_active', true);
      if (statusFilter != null) query = query.eq('status', statusFilter);

      final res = await query.order('score', ascending: false);

      final List<DriverModel> drivers = [];

      for (final d in res as List) {
        final contracts = (d['agent_driver_contracts'] as List?)
            ?.where((c) => c['is_active'] == true)
            .length ??
            0;

        final completed = await supabase
            .from('appointments')
            .select('id')
            .eq('driver_id', d['id'])
            .eq('status', 'completed')
            .eq('slot_date', today);

        final penalties = await supabase
            .from('driver_penalties')
            .select('id')
            .eq('driver_id', d['id']);

        final map = Map<String, dynamic>.from(d as Map);
        map['active_contracts'] = contracts;
        map['completed_today'] = (completed as List).length;
        map['total_penalties'] = (penalties as List).length;

        drivers.add(DriverModel.fromJson(map));
      }

      return drivers;
    } catch (e) {
      print('fetchDrivers error: $e');
      return [];
    }
  }

  static Future<({bool ok, String? error})> updateDriver({
    required String driverId,
    String?  name,
    String?  phone,
    double?  score,
    int?     dailyLimit,
    bool?    isActive,
    String?  status,
  }) async {
    try {
      final update = <String, dynamic>{};
      if (name       != null) update['name']        = name;
      if (phone      != null) update['phone']       = phone;
      if (score      != null) update['score']       = score;
      if (dailyLimit != null) update['daily_limit'] = dailyLimit;
      if (isActive   != null) update['is_active']   = isActive;
      if (status     != null) update['status']      = status;

      if (update.isEmpty) return (ok: true, error: null);

      await supabase.from('drivers').update(update).eq('id', driverId);
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  static Future<({bool ok, String? error})> toggleDriverActive(
      String driverId, bool isActive) async {
    return updateDriver(driverId: driverId, isActive: isActive);
  }

  static Future<({bool ok, String? error})> resetDriverScore(
      String driverId) async {
    return updateDriver(driverId: driverId, score: 100);
  }

  static Future<({bool ok, String? error})> createDriver({
    required String name,
    required String phone,
    required int    dailyLimit,
  }) async {
    try {
      await supabase.from('drivers').insert({
        'name':        name,
        'phone':       phone,
        'daily_limit': dailyLimit,
        'score':       100,
        'status':      'available',
        'is_active':   true,
      });
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  // ══════════════════════════════════════════════════════════
  //  AGENTS
  // ══════════════════════════════════════════════════════════

  static Future<List<AgentModel>> fetchAgents({
    bool? activeOnly,
  }) async {
    try {
      final today = _today();

      var query = supabase
          .from('v_agents')
          .select('*');

      if (activeOnly == true) query = query.eq('is_active', true);

      final res = await query.order('created_at', ascending: false);

      final List<AgentModel> agents = [];
      for (final a in res as List) {
        final contracts = await supabase
            .from('agent_driver_contracts')
            .select('id')
            .eq('agent_id', a['id'])
            .eq('is_active', true);

        final slots = await supabase
            .from('agent_slot_allocations')
            .select('allocated_slots, used_slots')
            .eq('agent_id', a['id'])
            .eq('slot_date', today)
            .maybeSingle();

        final completed = await supabase
            .from('appointments')
            .select('id')
            .eq('agent_id', a['id'])
            .eq('status', 'completed')
            .eq('slot_date', today);

        final map = Map<String, dynamic>.from(a as Map);
        map['email'] = a['users']?['email'];
        map['full_name'] = a['users']?['full_name'];
        map['total_contracts'] = (contracts as List).length;
        map['allocated_slots'] = slots?['allocated_slots'] ?? 0;
        map['used_slots'] = slots?['used_slots'] ?? 0;
        map['completed_today'] = (completed as List).length;

        agents.add(AgentModel.fromJson(map));
      }

      return agents;
    } catch (e) {
      print('fetchAgents error: $e');
      return [];
    }
  }

  static Future<({bool ok, String? error})> updateAgent({
    required String agentId,
    String? companyName,
    String? phone,
    bool?   isActive,
  }) async {
    try {
      final update = <String, dynamic>{};
      if (companyName != null) update['company_name'] = companyName;
      if (phone       != null) update['phone']        = phone;
      if (isActive    != null) update['is_active']    = isActive;

      if (update.isEmpty) return (ok: true, error: null);

      await supabase.from('agents').update(update).eq('id', agentId);
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  static Future<({bool ok, String? error})> toggleAgentActive(
      String agentId, bool isActive) async {
    return updateAgent(agentId: agentId, isActive: isActive);
  }

  // ══════════════════════════════════════════════════════════
  //  CONTRACTS
  // ══════════════════════════════════════════════════════════

  static Future<List<ContractModel>> fetchContracts({
    String? agentId,
    String? driverId,
    bool?   activeOnly,
  }) async {
    try {
      var query = supabase
          .from('agent_driver_contracts')
          .select('''
            *,
            agents(company_name),
            drivers(name)
          ''');

      if (agentId  != null) query = query.eq('agent_id',  agentId);
      if (driverId != null) query = query.eq('driver_id', driverId);
      if (activeOnly == true) query = query.eq('is_active', true);

      final res = await query.order('created_at', ascending: false);

      return (res as List)
          .map((e) => ContractModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) { return []; }
  }

  static Future<({bool ok, String? error})> createContract({
    required String agentId,
    required String driverId,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    try {
      // تحقق من عدم وجود عقد نشط مسبقاً
      final existing = await supabase
          .from('agent_driver_contracts')
          .select('id')
          .eq('agent_id', agentId)
          .eq('driver_id', driverId)
          .eq('is_active', true)
          .maybeSingle();

      if (existing != null) {
        return (ok: false, error: 'يوجد عقد نشط بالفعل بين هذا الوكيل والسائق');
      }

      await supabase.from('agent_driver_contracts').insert({
        'agent_id':   agentId,
        'driver_id':  driverId,
        'start_date': startDate.toIso8601String().split('T')[0],
        'end_date':   endDate?.toIso8601String().split('T')[0],
        'is_active':  true,
      });
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  static Future<({bool ok, String? error})> terminateContract(
      String contractId) async {
    try {
      await supabase
          .from('agent_driver_contracts')
          .update({
            'is_active': false,
            'end_date':  DateTime.now().toIso8601String().split('T')[0],
          })
          .eq('id', contractId);
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  // ══════════════════════════════════════════════════════════
  //  SEARCH
  // ══════════════════════════════════════════════════════════

  static Future<List<DriverModel>> searchDrivers(String query) async {
    try {
      final res = await supabase
          .from('drivers')
          .select()
          .or('name.ilike.%$query%,phone.ilike.%$query%')
          .eq('is_active', true)
          .limit(10);

      return (res as List)
          .map((e) => DriverModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) { return []; }
  }

  // ══════════════════════════════════════════════════════════
  //  REALTIME
  // ══════════════════════════════════════════════════════════

  static RealtimeChannel listenDrivers(void Function() onUpdate) {
    return supabase
        .channel('mgmt-drivers')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public', table: 'drivers',
          callback: (_) => onUpdate())
        .subscribe();
  }

  static RealtimeChannel listenAgents(void Function() onUpdate) {
    return supabase
        .channel('mgmt-agents')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public', table: 'agents',
          callback: (_) => onUpdate())
        .subscribe();
  }

  static String _today() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2,'0')}'
        '-${n.day.toString().padLeft(2,'0')}';
  }
}
