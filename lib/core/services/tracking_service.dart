// ============================================================
//  tracking_service.dart
//  خدمة تتبع الشاحنات والحاويات
//  Smart Port v1.0.0
// ============================================================

import 'package:supabase_flutter/supabase_flutter.dart';

final supabase = Supabase.instance.client;

// ============================================================
//  MODELS
// ============================================================

enum ShipmentStatus {
  waitingLoad,   // في انتظار التحميل
  loaded,        // تم التحميل — في الميناء
  inTransit,     // خرجت من البوابة
  delivered,     // وصلت
}

class ShipmentModel {
  final String        id;
  final String        containerNo;
  final String        containerSize;
  final String        containerType;
  final String        truckPlate;
  final String        driverName;
  final String        driverPhone;
  final String        agentCompany;
  final ShipmentStatus status;
  final DateTime?     departureTime;
  final DateTime?     expectedArrival;
  final DateTime?     actualArrival;

  // من appointment
  final String?       appointmentId;
  final String?       qrToken;

  // تتبع الموقع
  final List<TrackingEvent> events;

  const ShipmentModel({
    required this.id,
    required this.containerNo,
    required this.containerSize,
    required this.containerType,
    required this.truckPlate,
    required this.driverName,
    required this.driverPhone,
    required this.agentCompany,
    required this.status,
    this.departureTime,
    this.expectedArrival,
    this.actualArrival,
    this.appointmentId,
    this.qrToken,
    this.events = const [],
  });

  factory ShipmentModel.fromJson(Map<String, dynamic> j,
      {List<TrackingEvent> events = const []}) =>
      ShipmentModel(
        id:              j['id']              as String,
        containerNo:     j['container_no']    as String? ?? '---',
        containerSize:   j['container_size']  as String? ?? '---',
        containerType:   j['container_type']  as String? ?? 'dry',
        truckPlate:      j['truck_plate']     as String? ?? '---',
        driverName:      j['driver_name']     as String? ?? '---',
        driverPhone:     j['driver_phone']    as String? ?? '---',
        agentCompany:    j['agent_company']   as String? ?? '---',
        status:          _parseStatus(j['status'] as String? ?? ''),
        departureTime:   j['departure_time'] != null
            ? DateTime.tryParse(j['departure_time'] as String)
            : null,
        expectedArrival: j['expected_arrival'] != null
            ? DateTime.tryParse(j['expected_arrival'] as String)
            : null,
        actualArrival:   j['actual_arrival'] != null
            ? DateTime.tryParse(j['actual_arrival'] as String)
            : null,
        appointmentId:   j['appointment_id'] as String?,
        qrToken:         j['qr_token']       as String?,
        events:          events,
      );

  static ShipmentStatus _parseStatus(String s) {
    switch (s) {
      case 'loaded':     return ShipmentStatus.loaded;
      case 'in_transit': return ShipmentStatus.inTransit;
      case 'delivered':  return ShipmentStatus.delivered;
      default:           return ShipmentStatus.waitingLoad;
    }
  }

  bool get isActive =>
      status == ShipmentStatus.inTransit ||
      status == ShipmentStatus.loaded;

  Duration? get elapsed => departureTime != null
      ? DateTime.now().difference(departureTime!)
      : null;

  double get progressPercent {
    switch (status) {
      case ShipmentStatus.waitingLoad: return 0.0;
      case ShipmentStatus.loaded:      return 0.25;
      case ShipmentStatus.inTransit:   return 0.65;
      case ShipmentStatus.delivered:   return 1.0;
    }
  }
}

class TrackingEvent {
  final String   id;
  final String   locationName;
  final String   status;
  final String?  notes;
  final DateTime eventTime;
  final String   source; // 'gate_log' | 'shipment_tracking' | 'container_movement'

  const TrackingEvent({
    required this.id,
    required this.locationName,
    required this.status,
    this.notes,
    required this.eventTime,
    required this.source,
  });

  factory TrackingEvent.fromTracking(Map<String, dynamic> j) =>
      TrackingEvent(
        id:           j['id']            as String,
        locationName: j['location_name'] as String? ?? '---',
        status:       j['status']        as String? ?? '---',
        notes:        j['notes']         as String?,
        eventTime:    DateTime.parse(j['event_time'] as String),
        source:       'shipment_tracking',
      );

  factory TrackingEvent.fromMovement(Map<String, dynamic> j) =>
      TrackingEvent(
        id:           j['id']             as String,
        locationName: j['location']       as String? ?? '---',
        status:       j['movement_type']  as String? ?? '---',
        notes:        null,
        eventTime:    DateTime.parse(j['event_time'] as String),
        source:       'container_movement',
      );

  factory TrackingEvent.fromGate(Map<String, dynamic> j) =>
      TrackingEvent(
        id:           j['id']          as String,
        locationName: 'بوابة الميناء',
        status:       j['event_type']  as String,
        notes:        j['notes']       as String?,
        eventTime:    DateTime.parse(j['event_time'] as String),
        source:       'gate_log',
      );

  String get statusLabel {
    switch (status) {
      case 'unload':      return 'تفريغ من السفينة';
      case 'store':       return 'تخزين في الساحة';
      case 'assign_truck':return 'تخصيص للشاحنة';
      case 'load_truck':  return 'تحميل على الشاحنة';
      case 'gate_out':    return 'خروج من الميناء';
      case 'in_transit':  return 'في الطريق';
      case 'delivered':   return 'تم التسليم';
      case 'entry':       return 'دخول البوابة';
      case 'exit':        return 'خروج البوابة';
      case 'departed':    return 'غادر الميناء';
      default:            return status;
    }
  }
}

class DeliveryConfirmation {
  final String    shipmentId;
  final String    receiverName;
  final DateTime  receivedAt;
  final String?   notes;

  const DeliveryConfirmation({
    required this.shipmentId,
    required this.receiverName,
    required this.receivedAt,
    this.notes,
  });

  factory DeliveryConfirmation.fromJson(Map<String, dynamic> j) =>
      DeliveryConfirmation(
        shipmentId:   j['shipment_id']   as String,
        receiverName: j['receiver_name'] as String? ?? '---',
        receivedAt:   DateTime.parse(j['received_at'] as String),
        notes:        j['notes']         as String?,
      );
}

// ============================================================
//  TRACKING SERVICE
// ============================================================
class TrackingService {

  // ── 1. جلب شحنات اليوم / النشطة ──────────────────────────
  static Future<List<ShipmentModel>> fetchActiveShipments({
    String? agentId,
  }) async {
    try {
      var q = supabase
          .from('container_shipments')
          .select('''
            id, status, departure_time, expected_arrival, actual_arrival,
            containers(container_no, size, container_type),
            trucks(plate_number),
            drivers(name, phone),
            appointments!left(
              id, qr_token,
              agents(company_name)
            )
          ''')
          .inFilter('status', ['in_transit', 'loaded'])
          .order('departure_time', ascending: false);

      final res = await q;
      return _mapShipments(res as List);
    } catch (_) { return []; }
  }

  // ── 2. جلب كل الشحنات (مع فلتر) ──────────────────────────
  static Future<List<ShipmentModel>> fetchShipments({
    String? statusFilter,
    String? agentId,
    DateTime? dateFrom,
    int limit = 30,
  }) async {
    try {
      var query = supabase
          .from('container_shipments')
          .select('''
          id, status, departure_time, expected_arrival, actual_arrival,
          containers(container_no, size, container_type),
          trucks(plate_number),
          drivers(name, phone),
          appointments!left(
            id, qr_token,
            agents(company_name)
          )
        ''');

      if (statusFilter != null && statusFilter.isNotEmpty) {
        query = query.eq('status', statusFilter);
      }

      if (dateFrom != null) {
        query = query.gte('departure_time', dateFrom.toIso8601String());
      }

      final res = await query
          .order('departure_time', ascending: false)
          .limit(limit);

      return _mapShipments(res as List);
    } catch (e) {
      print('fetchShipments error: $e');
      return [];
    }
  }
  // ── 3. جلب تفاصيل شحنة واحدة + أحداث التتبع ─────────────
  static Future<ShipmentModel?> fetchShipmentDetail(
      String shipmentId) async {
    try {
      // الشحنة الأساسية
      final raw = await supabase
          .from('container_shipments')
          .select('''
            id, status, departure_time, expected_arrival, actual_arrival,
            containers(container_no, size, container_type),
            trucks(plate_number),
            drivers(name, phone),
            appointments!left(
              id, qr_token,
              agents(company_name)
            )
          ''')
          .eq('id', shipmentId)
          .single();

      final shipment = _mapShipments([raw]).first;
      final containerId = (raw['containers'] as Map?)?.containsKey('id') == true
          ? raw['containers']['id'] as String? : null;

      // أحداث التتبع من 3 مصادر
      final events = await _fetchAllEvents(
        shipmentId: shipmentId,
        containerId: containerId,
        driverId:   (raw['drivers'] as Map?)?.containsKey('id') == true
            ? raw['drivers']['id'] as String? : null,
      );

      return ShipmentModel(
        id:              shipment.id,
        containerNo:     shipment.containerNo,
        containerSize:   shipment.containerSize,
        containerType:   shipment.containerType,
        truckPlate:      shipment.truckPlate,
        driverName:      shipment.driverName,
        driverPhone:     shipment.driverPhone,
        agentCompany:    shipment.agentCompany,
        status:          shipment.status,
        departureTime:   shipment.departureTime,
        expectedArrival: shipment.expectedArrival,
        actualArrival:   shipment.actualArrival,
        appointmentId:   shipment.appointmentId,
        qrToken:         shipment.qrToken,
        events:          events,
      );
    } catch (_) { return null; }
  }

  // ── 4. جلب أحداث التتبع من 3 مصادر ──────────────────────
  static Future<List<TrackingEvent>> _fetchAllEvents({
    required String  shipmentId,
    String?          containerId,
    String?          driverId,
  }) async {
    final events = <TrackingEvent>[];

    // shipment_tracking
    try {
      final tracking = await supabase
          .from('shipment_tracking')
          .select()
          .eq('shipment_id', shipmentId)
          .order('event_time', ascending: true);
      events.addAll((tracking as List)
          .map((e) => TrackingEvent.fromTracking(e as Map<String, dynamic>)));
    } catch (_) {}

    // container_movements
    if (containerId != null) {
      try {
        final movements = await supabase
            .from('container_movements')
            .select()
            .eq('container_id', containerId)
            .order('event_time', ascending: true);
        events.addAll((movements as List)
            .map((e) => TrackingEvent.fromMovement(e as Map<String, dynamic>)));
      } catch (_) {}
    }

    // gate_logs للسائق في هذا اليوم
    if (driverId != null) {
      try {
        final gates = await supabase
            .from('gate_logs')
            .select()
            .eq('driver_id', driverId)
            .order('event_time', ascending: true)
            .limit(5);
        events.addAll((gates as List)
            .map((e) => TrackingEvent.fromGate(e as Map<String, dynamic>)));
      } catch (_) {}
    }

    // رتّب حسب الوقت + أزل المكررات
    events.sort((a, b) => a.eventTime.compareTo(b.eventTime));
    return events;
  }

  // ── 5. تأكيد التسليم ─────────────────────────────────────
  static Future<({bool ok, String? error})> confirmDelivery({
    required String shipmentId,
    required String receiverName,
    String? notes,
  }) async {
    try {
      // 1. إدراج تأكيد التسليم
      await supabase.from('delivery_confirmations').insert({
        'shipment_id':   shipmentId,
        'receiver_name': receiverName.trim(),
        'received_at':   DateTime.now().toIso8601String(),
        'notes':         notes?.trim(),
      });

      // 2. تحديث حالة الشحنة
      await supabase
          .from('container_shipments')
          .update({
            'status':         'delivered',
            'actual_arrival': DateTime.now().toIso8601String(),
          })
          .eq('id', shipmentId);

      // 3. تحديث حالة الحاوية
      final shipment = await supabase
          .from('container_shipments')
          .select('container_id')
          .eq('id', shipmentId)
          .single();

      if (shipment['container_id'] != null) {
        await supabase
            .from('containers')
            .update({'status': 'delivered'})
            .eq('id', shipment['container_id']);

        // حركة أخيرة
        await supabase.from('container_movements').insert({
          'container_id':  shipment['container_id'],
          'movement_type': 'delivered',
          'location':      'تم التسليم للمستلم: ${receiverName.trim()}',
          'operator_id':   supabase.auth.currentUser?.id,
        });
      }

      // 4. إضافة حدث تتبع
      await supabase.from('shipment_tracking').insert({
        'shipment_id':   shipmentId,
        'location_name': 'وجهة التسليم',
        'status':        'delivered',
        'notes':         'تم الاستلام بواسطة: ${receiverName.trim()}',
        'event_time':    DateTime.now().toIso8601String(),
      });

      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  // ── 6. إضافة حدث تتبع يدوي ───────────────────────────────
  static Future<bool> addTrackingEvent({
    required String shipmentId,
    required String locationName,
    required String status,
    String? notes,
  }) async {
    try {
      await supabase.from('shipment_tracking').insert({
        'shipment_id':   shipmentId,
        'location_name': locationName,
        'status':        status,
        'notes':         notes,
        'event_time':    DateTime.now().toIso8601String(),
      });
      return true;
    } catch (_) { return false; }
  }

  // ── 7. جلب تأكيد التسليم ────────────────────────────────
  static Future<DeliveryConfirmation?> fetchDeliveryConfirmation(
      String shipmentId) async {
    try {
      final res = await supabase
          .from('delivery_confirmations')
          .select()
          .eq('shipment_id', shipmentId)
          .maybeSingle();
      return res != null
          ? DeliveryConfirmation.fromJson(res as Map<String, dynamic>)
          : null;
    } catch (_) { return null; }
  }

  // ── 8. إحصائيات اليوم ───────────────────────────────────
  static Future<Map<String, int>> fetchDailyStats() async {
    try {
      final today = DateTime.now();
      final start = DateTime(today.year, today.month, today.day)
          .toIso8601String();

      final res = await supabase
          .from('container_shipments')
          .select('status')
          .gte('departure_time', start);

      final list = res as List;
      return {
        'total':      list.length,
        'in_transit': list.where((e) => e['status'] == 'in_transit').length,
        'delivered':  list.where((e) => e['status'] == 'delivered').length,
        'loaded':     list.where((e) => e['status'] == 'loaded').length,
      };
    } catch (_) { return {'total': 0, 'in_transit': 0, 'delivered': 0, 'loaded': 0}; }
  }

  // ── Realtime ─────────────────────────────────────────────
  static RealtimeChannel listenShipments(void Function() onUpdate) {
    return supabase
        .channel('tracking-shipments')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public', table: 'container_shipments',
          callback: (_) => onUpdate())
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public', table: 'shipment_tracking',
          callback: (_) => onUpdate())
        .subscribe();
  }

  static RealtimeChannel listenShipmentDetail(
      String shipmentId,
      void Function() onUpdate,
      ) {
    return supabase
        .channel('tracking-detail-$shipmentId')
        .onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'shipment_tracking',
      filter: PostgresChangeFilter(
        column: 'shipment_id',
        type: PostgresChangeFilterType.eq, // ✅ الصحيح
        value: shipmentId,
      ),
      callback: (_) => onUpdate(),
    )
        .onPostgresChanges(
      event: PostgresChangeEvent.update,
      schema: 'public',
      table: 'container_shipments',
      filter: PostgresChangeFilter(
        column: 'id',
        type: PostgresChangeFilterType.eq, // ✅ الصحيح
        value: shipmentId,
      ),
      callback: (_) => onUpdate(),
    )
        .subscribe();
  }

  // ── Helper: تحويل JSON إلى ShipmentModel ─────────────────
  static List<ShipmentModel> _mapShipments(List raw) {
    return raw.map((e) {
      final map = Map<String, dynamic>.from(e as Map);
      final c   = e['containers'];
      final t   = e['trucks'];
      final d   = e['drivers'];
      final appts = e['appointments'];
      final appt  = appts is List && appts.isNotEmpty ? appts.first : null;
      final agent = appt?['agents'];

      map['container_no']   = c?['container_no']  ?? '---';
      map['container_size'] = c?['size']           ?? '---';
      map['container_type'] = c?['container_type'] ?? 'dry';
      map['truck_plate']    = t?['plate_number']   ?? '---';
      map['driver_name']    = d?['name']            ?? '---';
      map['driver_phone']   = d?['phone']           ?? '---';
      map['agent_company']  = agent?['company_name']?? '---';
      map['appointment_id'] = appt?['id'];
      map['qr_token']       = appt?['qr_token'];

      return ShipmentModel.fromJson(map);
    }).toList();
  }
}
