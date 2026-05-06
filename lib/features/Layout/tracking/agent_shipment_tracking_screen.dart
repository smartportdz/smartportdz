// ============================================================
//  agent_shipment_tracking_screen.dart
//  Smart Port — شاشة تتبع الشحنات للوكيل
//  تتبع الحاويات بعد مغادرة الميناء حتى التسليم
//  ✅ Timeline تفاعلي + خريطة تقدم مرئية
//  ✅ Realtime + إحصائيات + فلتر + بحث
//  ✅ Dark/Light + RTL/LTR + Responsive
// ============================================================

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/themeprovider.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../shared/responsive/responsive.dart';
import '../manager/agent_dashboard_screen.dart';

final _sb = Supabase.instance.client;

// ============================================================
//  MODELS
// ============================================================

enum ShipmentStatus {
  inTransit, delivered, delayed, unknown;

  static ShipmentStatus fromString(String s) {
    switch (s) {
      case 'in_transit': return ShipmentStatus.inTransit;
      case 'delivered':  return ShipmentStatus.delivered;
      case 'delayed':    return ShipmentStatus.delayed;
      default:           return ShipmentStatus.unknown;
    }
  }

  String get dbValue {
    switch (this) {
      case ShipmentStatus.inTransit: return 'in_transit';
      case ShipmentStatus.delivered: return 'delivered';
      case ShipmentStatus.delayed:   return 'delayed';
      case ShipmentStatus.unknown:   return 'unknown';
    }
  }

  Color get color {
    switch (this) {
      case ShipmentStatus.inTransit: return const Color(0xFF3B82F6);
      case ShipmentStatus.delivered: return AppTheme.success;
      case ShipmentStatus.delayed:   return AppTheme.danger;
      case ShipmentStatus.unknown:   return const Color(0xFF6B7280);
    }
  }

  IconData get icon {
    switch (this) {
      case ShipmentStatus.inTransit: return Icons.local_shipping_rounded;
      case ShipmentStatus.delivered: return Icons.check_circle_rounded;
      case ShipmentStatus.delayed:   return Icons.warning_rounded;
      case ShipmentStatus.unknown:   return Icons.help_outline_rounded;
    }
  }

  String label(BuildContext ctx) {
    switch (this) {
      case ShipmentStatus.inTransit: return ctx.tr('ship_in_transit');
      case ShipmentStatus.delivered: return ctx.tr('ship_delivered');
      case ShipmentStatus.delayed:   return ctx.tr('ship_delayed');
      case ShipmentStatus.unknown:   return ctx.tr('ship_unknown');
    }
  }
}

class ShipmentModel {
  final String          id;
  final String          containerNo;
  final String          containerSize;
  final String          containerType;
  final String          driverName;
  final String          driverPhone;
  final String          truckPlate;
  final ShipmentStatus  status;
  final DateTime        departureTime;
  final DateTime?       expectedArrival;
  final DateTime?       actualArrival;
  final List<TrackingPoint> trackingPoints;

  const ShipmentModel({
    required this.id,
    required this.containerNo,
    required this.containerSize,
    required this.containerType,
    required this.driverName,
    required this.driverPhone,
    required this.truckPlate,
    required this.status,
    required this.departureTime,
    this.expectedArrival,
    this.actualArrival,
    this.trackingPoints = const [],
  });

  bool get isDelivered  => status == ShipmentStatus.delivered;
  bool get isInTransit  => status == ShipmentStatus.inTransit;
  bool get isDelayed    => status == ShipmentStatus.delayed;

  // نسبة التقدم المقدرة بناءً على الوقت
  double get progressPercent {
    if (isDelivered) return 1.0;
    if (expectedArrival == null) return 0.3;
    final total   = expectedArrival!.difference(departureTime).inMinutes;
    final elapsed = DateTime.now().difference(departureTime).inMinutes;
    if (total <= 0) return 0.5;
    return (elapsed / total).clamp(0.0, 0.95);
  }

  Duration get elapsed => DateTime.now().difference(departureTime);

  Duration? get remaining {
    if (expectedArrival == null) return null;
    final r = expectedArrival!.difference(DateTime.now());
    return r.isNegative ? Duration.zero : r;
  }

  factory ShipmentModel.fromJson(
      Map<String, dynamic> j, List<TrackingPoint> points) {
    return ShipmentModel(
      id:             j['id']           as String,
      containerNo:    j['container_no'] as String? ?? '---',
      containerSize:  j['container_size'] as String? ?? '---',
      containerType:  j['container_type'] as String? ?? 'dry',
      driverName:     j['driver_name']  as String? ?? '---',
      driverPhone:    j['driver_phone'] as String? ?? '---',
      truckPlate:     j['truck_plate']  as String? ?? '---',
      status:         ShipmentStatus.fromString(j['status'] as String? ?? ''),
      departureTime:  DateTime.parse(j['departure_time'] as String),
      expectedArrival: j['expected_arrival'] != null
          ? DateTime.parse(j['expected_arrival'] as String)
          : null,
      actualArrival: j['actual_arrival'] != null
          ? DateTime.parse(j['actual_arrival'] as String)
          : null,
      trackingPoints: points,
    );
  }
}

class TrackingPoint {
  final String   id;
  final String   locationName;
  final String   status;
  final String?  notes;
  final DateTime eventTime;

  const TrackingPoint({
    required this.id,
    required this.locationName,
    required this.status,
    this.notes,
    required this.eventTime,
  });

  factory TrackingPoint.fromJson(Map<String, dynamic> j) => TrackingPoint(
    id:           j['id']            as String,
    locationName: j['location_name'] as String? ?? '---',
    status:       j['status']        as String? ?? '',
    notes:        j['notes']         as String?,
    eventTime:    DateTime.parse(j['event_time'] as String),
  );

  Color get statusColor {
    switch (status) {
      case 'departed':   return const Color(0xFF3B82F6);
      case 'checkpoint': return AppTheme.warning;
      case 'arrived':    return AppTheme.success;
      case 'delayed':    return AppTheme.danger;
      default:           return const Color(0xFF6B7280);
    }
  }

  IconData get statusIcon {
    switch (status) {
      case 'departed':   return Icons.logout_rounded;
      case 'checkpoint': return Icons.location_on_rounded;
      case 'arrived':    return Icons.flag_rounded;
      case 'delayed':    return Icons.warning_rounded;
      default:           return Icons.circle_rounded;
    }
  }
}

// ============================================================
//  SERVICE
// ============================================================
class ShipmentService {

  // ── جلب شحنات الوكيل ─────────────────────────────────────
  static Future<List<ShipmentModel>> fetchShipments({
    String? statusFilter,
  }) async {
    try {
      // جلب agentId من جدول agents
      final userId = _sb.auth.currentUser?.id;
      if (userId == null) return [];

      final agentRes = await _sb
          .from('agents')
          .select('id')
          .eq('user_id', userId)
          .maybeSingle();
      if (agentRes == null) return [];
      final agentId = agentRes['id'] as String;

      // جلب الحاويات المكتملة (تحميلات اليوم وما قبله)
      var loadingsQuery = _sb
          .from('container_loadings')
          .select('''
            id,
            loaded_at,
            container_id,
            driver_id,
            truck_id,
            agent_id,
            containers(container_no, size, container_type),
            drivers(name, phone),
            trucks(plate_number)
          ''')
          .eq('agent_id', agentId)
          .order('loaded_at', ascending: false)
          .limit(30);

      final loadings = await loadingsQuery as List;

      if (loadings.isEmpty) return [];

      // جلب بيانات الشحن من container_shipments
      final containerIds = loadings
          .map((l) => l['container_id'] as String)
          .toList();

      final shipmentsRes = await _sb
          .from('container_shipments')
          .select()
          .inFilter('container_id', containerIds)
          .order('departure_time', ascending: false);

      final shipmentMap = <String, Map<String, dynamic>>{};
      for (final s in shipmentsRes as List) {
        shipmentMap[s['container_id'] as String] =
            s as Map<String, dynamic>;
      }

      // جلب نقاط التتبع
      final shipmentIds = (shipmentsRes as List)
          .map((s) => s['id'] as String)
          .toList();

      Map<String, List<TrackingPoint>> trackingMap = {};
      if (shipmentIds.isNotEmpty) {
        final trackingRes = await _sb
            .from('shipment_tracking')
            .select()
            .inFilter('shipment_id', shipmentIds)
            .order('event_time', ascending: true);

        for (final t in trackingRes as List) {
          final sid = t['shipment_id'] as String;
          trackingMap.putIfAbsent(sid, () => []);
          trackingMap[sid]!
              .add(TrackingPoint.fromJson(t as Map<String, dynamic>));
        }
      }

      // دمج البيانات
      final result = <ShipmentModel>[];
      for (final loading in loadings) {
        final containerId = loading['container_id'] as String;
        final shipment    = shipmentMap[containerId];
        final container   = loading['containers']  as Map?;
        final driver      = loading['drivers']     as Map?;
        final truck       = loading['trucks']      as Map?;

        final map = <String, dynamic>{
          'id':               shipment?['id'] ?? loading['id'],
          'container_no':     container?['container_no']   ?? '---',
          'container_size':   container?['size']           ?? '---',
          'container_type':   container?['container_type'] ?? 'dry',
          'driver_name':      driver?['name']              ?? '---',
          'driver_phone':     driver?['phone']             ?? '---',
          'truck_plate':      truck?['plate_number']       ?? '---',
          'status':           shipment?['status']          ?? 'in_transit',
          'departure_time':   shipment?['departure_time']  ??
              loading['loaded_at'],
          'expected_arrival': shipment?['expected_arrival'],
          'actual_arrival':   shipment?['actual_arrival'],
        };

        final points = shipment != null
            ? (trackingMap[shipment['id'] as String] ?? [])
            : <TrackingPoint>[];

        final model = ShipmentModel.fromJson(map, points);

        // فلتر الحالة
        if (statusFilter != null &&
            statusFilter != 'all' &&
            model.status.dbValue != statusFilter) continue;

        result.add(model);
      }

      return result;
    } catch (e) {
      return [];
    }
  }

  // ── إضافة نقطة تتبع يدوياً ───────────────────────────────
  static Future<bool> addTrackingPoint({
    required String shipmentId,
    required String locationName,
    required String status,
    String? notes,
  }) async {
    try {
      await _sb.from('shipment_tracking').insert({
        'shipment_id':   shipmentId,
        'location_name': locationName,
        'status':        status,
        'notes':         notes,
        'event_time':    DateTime.now().toIso8601String(),
      });
      return true;
    } catch (_) { return false; }
  }

  // ── تأكيد التسليم ─────────────────────────────────────────
  static Future<bool> confirmDelivery({
    required String shipmentId,
    String? receiverName,
    String? notes,
  }) async {
    try {
      final now = DateTime.now().toIso8601String();
      await _sb.from('container_shipments').update({
        'status':         'delivered',
        'actual_arrival': now,
      }).eq('id', shipmentId);

      // إضافة نقطة وصول
      await _sb.from('shipment_tracking').insert({
        'shipment_id':   shipmentId,
        'location_name': receiverName ?? 'وجهة التسليم',
        'status':        'arrived',
        'notes':         notes ?? 'تم التسليم بنجاح',
        'event_time':    now,
      });

      // تحديث حالة الحاوية
      final res = await _sb
          .from('container_shipments')
          .select('container_id, driver_id')
          .eq('id', shipmentId)
          .maybeSingle();
      if (res != null) {
        await _sb.from('containers').update({
          'status': 'delivered',
        }).eq('id', res['container_id']);

        if (res['driver_id'] != null) {
          print(res['driver_id'] );// جلب السكور الحالي
          final driver = await _sb
              .from('drivers')
              .select('score')
              .eq('id', res['driver_id'])
              .maybeSingle();

          if (driver != null) {
            final currentScore = (driver['score'] ?? 0) as num;

            // زيادة 10 نقاط مع حد أقصى 100
            final newScore = (currentScore + 10).clamp(0, 100);

            await _sb.from('drivers').update({
              'status': 'available',
              'score': newScore,
              'updated_at': now,
            }).eq('id', res['driver_id']);
          }
        }
      }
      return true;
    } catch (_) { return false; }
  }

  // ── Realtime ──────────────────────────────────────────────
  static RealtimeChannel listenShipments(void Function() onUpdate) {
    return _sb
        .channel('agent-shipments-rt')
        .onPostgresChanges(
          event:  PostgresChangeEvent.all,
          schema: 'public',
          table:  'shipment_tracking',
          callback: (_) => onUpdate(),
        )
        .onPostgresChanges(
          event:  PostgresChangeEvent.all,
          schema: 'public',
          table:  'container_shipments',
          callback: (_) => onUpdate(),
        )
        .subscribe();
  }
}

// ============================================================
//  SCREEN
// ============================================================
class AgentShipmentTrackingScreen extends StatefulWidget {
  const AgentShipmentTrackingScreen({super.key});

  @override
  State<AgentShipmentTrackingScreen> createState() =>
      _AgentShipmentTrackingScreenState();
}

class _AgentShipmentTrackingScreenState
    extends State<AgentShipmentTrackingScreen>
    with TickerProviderStateMixin {

  // ── Data ──────────────────────────────────────────────────
  List<ShipmentModel> _all     = [];
  bool  _loading  = true;
  bool  _hasError = false;

  // ── Filters ───────────────────────────────────────────────
  final _searchCtrl  = TextEditingController();
  String?  _filterStatus;
  bool     _showSearch = false;

  // ── Realtime ──────────────────────────────────────────────
  RealtimeChannel? _channel;
  Timer?           _debounce;

  // ── Animations ────────────────────────────────────────────
  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;
  late final AnimationController _pulseCtrl;
  late final Animation<double>   _pulseAnim;

  // ── Stats ─────────────────────────────────────────────────
  int get _inTransit => _all
      .where((s) => s.status == ShipmentStatus.inTransit).length;
  int get _delivered => _all
      .where((s) => s.status == ShipmentStatus.delivered).length;
  int get _delayed   => _all
      .where((s) => s.status == ShipmentStatus.delayed).length;

  // ── Filtered ─────────────────────────────────────────────
  List<ShipmentModel> get _filtered {
    return _all.where((s) {
      if (_filterStatus != null && _filterStatus != 'all') {
        if (s.status.dbValue != _filterStatus) return false;
      }
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q.isNotEmpty) {
        return s.containerNo.toLowerCase().contains(q)  ||
               s.driverName.toLowerCase().contains(q)   ||
               s.truckPlate.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  // ── Init ──────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();

    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);

    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _pulseAnim = CurvedAnimation(
        parent: _pulseCtrl, curve: Curves.easeInOut);

    _searchCtrl.addListener(() => setState(() {}));
    _loadData();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _pulseCtrl.dispose();
    _searchCtrl.dispose();
    _channel?.unsubscribe();
    _debounce?.cancel();
    super.dispose();
  }

  // ── Load ──────────────────────────────────────────────────
  Future<void> _loadData() async {
    setState(() { _loading = true; _hasError = false; });
    _fadeCtrl.reset();
    try {
      final data = await ShipmentService.fetchShipments(
          statusFilter: _filterStatus);
      if (!mounted) return;
      setState(() { _all = data; _loading = false; });
      _fadeCtrl.forward();
    } catch (_) {
      if (mounted) setState(() { _loading = false; _hasError = true; });
    }
  }

  void _subscribeRealtime() {
    _channel = ShipmentService.listenShipments(() {
      if (!mounted) return;
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 1), _loadData);
    });
  }

  // ── Sheets ────────────────────────────────────────────────
  void _openDetailSheet(ShipmentModel s) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ShipmentDetailSheet(
        shipment: s,
        onDelivered: () {
          Navigator.pop(context);
          _loadData();
        },
        onAddPoint: () {
          Navigator.pop(context);
          _openAddPointSheet(s);
        },
      ),
    );
  }

  void _openAddPointSheet(ShipmentModel s) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddTrackingPointSheet(
        shipment: s,
        onAdded: _loadData,
      ),
    );
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    context.watch<ThemeProvider>();
    context.watch<LocaleProvider>();
    final isRtl = context.watch<LocaleProvider>()
        .locale.languageCode == 'ar';

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: context.bgC,
        body: SafeArea(
          child: Column(children: [
            _buildHeader(),
            _buildSummaryCards(),
            _buildFilterRow(),
            if (_showSearch) _buildSearchBar(),
            Expanded(child: _buildBody()),
          ]),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────
  Widget _buildHeader() {
    return Container(
      padding: EdgeInsets.fromLTRB(context.hPad, 14, 12, 12),
      decoration: BoxDecoration(
        color: context.cardC,
        border: Border(bottom: BorderSide(color: context.divC)),
      ),
      child: Row(children: [
        // Back
        GestureDetector(
          onTap: () => Navigator.maybePop(context),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: context.surfaceC,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.divC),
            ),
            child: Icon(Icons.arrow_back_ios_new_rounded,
                color: context.textS, size: 16),
          ),
        ),
        const SizedBox(width: 12),

        // Title
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text(context.tr('shipment_tracking'),
                  style: TextStyle(
                      color: context.textP,
                      fontSize: 18,
                      fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              // Live dot
              AnimatedBuilder(
                animation: _pulseAnim,
                builder: (_, __) => Container(
                  width: 7, height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.success.withOpacity(
                        0.5 + _pulseAnim.value * 0.5),
                    boxShadow: [BoxShadow(
                        color: AppTheme.success.withOpacity(
                            _pulseAnim.value * 0.4),
                        blurRadius: 6)],
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text('Live',
                  style: const TextStyle(
                      color: AppTheme.success, fontSize: 10,
                      fontWeight: FontWeight.w600)),
            ]),
            Text('${_all.length} ${context.tr("ship_total_count")}',
                style: TextStyle(
                    color: context.textS, fontSize: 12)),
          ],
        )),

        // Actions
        Row(mainAxisSize: MainAxisSize.min, children: [
          _HBtn(
            icon: _showSearch
                ? Icons.search_off_rounded
                : Icons.search_rounded,
            color: _showSearch ? AppTheme.accent : context.textS,
            onTap: () => setState(() => _showSearch = !_showSearch),
          ),
          const SizedBox(width: 6),
          _HBtn(
            icon: Icons.refresh_rounded,
            color: context.textS,
            onTap: _loadData,
          ),
        ]),
      ]),
    );
  }

  // ── Summary Cards ─────────────────────────────────────────
  Widget _buildSummaryCards() {
    return Container(
      padding: EdgeInsets.fromLTRB(context.hPad, 14, context.hPad, 14),
      color: context.cardC,
      child: Row(children: [
        _SummaryCard(
          label: context.tr('ship_in_transit'),
          value: _inTransit,
          color: const Color(0xFF3B82F6),
          icon: Icons.local_shipping_rounded,
          onTap: () {
            setState(() => _filterStatus = 'in_transit');
            _loadData();
          },
          selected: _filterStatus == 'in_transit',
        ),
        const SizedBox(width: 10),
        _SummaryCard(
          label: context.tr('ship_delivered'),
          value: _delivered,
          color: AppTheme.success,
          icon: Icons.check_circle_rounded,
          onTap: () {
            setState(() => _filterStatus = 'delivered');
            _loadData();
          },
          selected: _filterStatus == 'delivered',
        ),
        const SizedBox(width: 10),
        _SummaryCard(
          label: context.tr('ship_delayed'),
          value: _delayed,
          color: AppTheme.danger,
          icon: Icons.warning_rounded,
          onTap: () {
            setState(() => _filterStatus = 'delayed');
            _loadData();
          },
          selected: _filterStatus == 'delayed',
        ),
      ]),
    );
  }

  // ── Filter Row ────────────────────────────────────────────
  Widget _buildFilterRow() {
    final filters = [
      (null,          'filter_all',           Icons.all_inclusive_rounded),
      ('in_transit',  'ship_in_transit',      Icons.local_shipping_rounded),
      ('delivered',   'ship_delivered',       Icons.check_circle_rounded),
      ('delayed',     'ship_delayed',         Icons.warning_rounded),
    ];

    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: context.navyLightC,
        border: Border(bottom: BorderSide(color: context.divC)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(context.hPad, 8, context.hPad, 8),
        itemCount: filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 7),
        itemBuilder: (_, i) {
          final (val, key, icon) = filters[i];
          final sel   = _filterStatus == val;
          final color = val == null
              ? AppTheme.accent
              : ShipmentStatus.fromString(val).color;

          return GestureDetector(
            onTap: () {
              setState(() => _filterStatus = val);
              _loadData();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: sel
                    ? color.withOpacity(0.15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: sel ? color : context.divC,
                    width: sel ? 1.5 : 1),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon,
                    color: sel ? color : context.textS, size: 12),
                const SizedBox(width: 5),
                Text(context.tr(key),
                    style: TextStyle(
                        color: sel ? color : context.textS,
                        fontSize: 12,
                        fontWeight: sel
                            ? FontWeight.w700
                            : FontWeight.w500)),
              ]),
            ),
          );
        },
      ),
    );
  }

  // ── Search Bar ────────────────────────────────────────────
  Widget _buildSearchBar() {
    return Container(
      color: context.navyLightC,
      padding: EdgeInsets.fromLTRB(
          context.hPad, 0, context.hPad, 10),
      child: TextField(
        controller: _searchCtrl,
        autofocus: true,
        style: TextStyle(color: context.textP, fontSize: 14),
        decoration: InputDecoration(
          hintText: context.tr('ship_search_hint'),
          hintStyle: TextStyle(color: context.textS, fontSize: 13),
          prefixIcon: Icon(Icons.search_rounded,
              color: context.textS, size: 18),
          suffixIcon: _searchCtrl.text.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.clear_rounded,
                      color: context.textS, size: 16),
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() {});
                  })
              : null,
          filled: true,
          fillColor: context.cardC,
          contentPadding: const EdgeInsets.symmetric(
              vertical: 10, horizontal: 16),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.divC)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: context.divC)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                  color: AppTheme.accent, width: 1.5)),
        ),
      ),
    );
  }

  // ── Body ──────────────────────────────────────────────────
  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(
          color: AppTheme.accent, strokeWidth: 2));
    }
    if (_hasError) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_rounded,
              color: AppTheme.danger, size: 52),
          const SizedBox(height: 14),
          Text(context.tr('supabase_error'),
              style: TextStyle(color: context.textP, fontSize: 15)),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh_rounded),
            label: Text(context.tr('retry')),
            style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: AppTheme.bg(true),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
          ),
        ]),
      );
    }
    if (_filtered.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.local_shipping_outlined,
              color: context.textS.withOpacity(0.3), size: 72),
          const SizedBox(height: 14),
          Text(context.tr('no_shipments'),
              style: TextStyle(
                  color: context.textS, fontSize: 15,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          if (_filterStatus != null || _searchCtrl.text.isNotEmpty)
            TextButton(
              onPressed: () {
                setState(() {
                  _filterStatus = null;
                  _searchCtrl.clear();
                });
                _loadData();
              },
              child: Text(context.tr('clear_filters'),
                  style: const TextStyle(
                      color: AppTheme.accent)),
            ),
        ]),
      );
    }

    return FadeTransition(
      opacity: _fadeAnim,
      child: RefreshIndicator(
        color: AppTheme.accent,
        backgroundColor: context.cardC,
        onRefresh: _loadData,
        child: Responsive.isDesktop(context)
            ? _buildGrid()
            : _buildList(),
      ),
    );
  }

  Widget _buildGrid() {
    final list = _filtered;
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(
          context.hPad, 12, context.hPad, 80),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.15,
      ),
      itemCount: list.length,
      itemBuilder: (_, i) => _ShipmentCard(
        shipment: list[i],
        onTap: () => _openDetailSheet(list[i]),
        pulseAnim: _pulseAnim,
      ),
    );
  }

  Widget _buildList() {
    final list = _filtered;
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
          context.hPad, 12, context.hPad, 80),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _ShipmentCard(
        shipment: list[i],
        onTap: () => _openDetailSheet(list[i]),
        pulseAnim: _pulseAnim,
      ),
    );
  }
}

// ============================================================
//  SHIPMENT CARD
// ============================================================
class _ShipmentCard extends StatelessWidget {
  final ShipmentModel    shipment;
  final VoidCallback     onTap;
  final Animation<double> pulseAnim;

  const _ShipmentCard({
    required this.shipment,
    required this.onTap,
    required this.pulseAnim,
  });

  @override
  Widget build(BuildContext context) {
    final s      = shipment;
    final color  = s.status.color;
    final pct    = s.progressPercent;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: context.cardC,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withOpacity(0.25)),
          boxShadow: context.isDark
              ? [BoxShadow(
                  color: color.withOpacity(0.06),
                  blurRadius: 16, offset: const Offset(0, 4))]
              : [BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 12, offset: const Offset(0, 3))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header ──────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.07),
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18)),
                border: Border(
                    bottom: BorderSide(
                        color: color.withOpacity(0.12))),
              ),
              child: Row(children: [
                // Status icon with pulse for in-transit
                s.isInTransit
                    ? AnimatedBuilder(
                        animation: pulseAnim,
                        builder: (_, __) => Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: color.withOpacity(
                                0.1 + pulseAnim.value * 0.1),
                            borderRadius: BorderRadius.circular(8),
                            boxShadow: [BoxShadow(
                                color: color.withOpacity(
                                    pulseAnim.value * 0.3),
                                blurRadius: 8)],
                          ),
                          child: Icon(s.status.icon,
                              color: color, size: 14),
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(s.status.icon,
                            color: color, size: 14),
                      ),
                const SizedBox(width: 8),
                Text(s.status.label(context),
                    style: TextStyle(
                        color: color, fontSize: 12,
                        fontWeight: FontWeight.w700)),
                const Spacer(),
                // Elapsed time badge
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: context.surfaceC,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(_fmtElapsed(s.elapsed),
                      style: TextStyle(
                          color: context.textS, fontSize: 10)),
                ),
              ]),
            ),

            // ── Body ────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // رقم الحاوية + الحجم
                  Row(children: [
                    Icon(Icons.inventory_2_rounded,
                        color: AppTheme.accent, size: 16),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(s.containerNo,
                          style: TextStyle(
                              color: context.textP,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'monospace')),
                    ),
                    _SizeBadge(size: s.containerSize,
                        type: s.containerType),
                  ]),
                  const SizedBox(height: 8),

                  // السائق
                  Row(children: [
                    _MiniInfo(
                      icon: Icons.person_rounded,
                      value: s.driverName,
                      color: context.textS,
                    ),
                    const SizedBox(width: 12),
                    _MiniInfo(
                      icon: Icons.local_shipping_outlined,
                      value: s.truckPlate,
                      color: context.textS,
                    ),
                  ]),
                  const SizedBox(height: 10),

                  // شريط التقدم
                  _ProgressBar(
                    progress:  pct,
                    color:     color,
                    departed:  s.departureTime,
                    expected:  s.expectedArrival,
                    delivered: s.actualArrival,
                  ),
                  const SizedBox(height: 10),

                  // آخر نقطة تتبع
                  if (s.trackingPoints.isNotEmpty) ...[
                    _LastPointRow(point: s.trackingPoints.last),
                    const SizedBox(height: 10),
                  ],

                  // Remaining time
                  if (s.isInTransit && s.remaining != null)
                    _RemainingRow(remaining: s.remaining!),
                ],
              ),
            ),

            // ── Footer ──────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: Row(children: [
                // عدد نقاط التتبع
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.surfaceC,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    Icon(Icons.timeline_rounded,
                        color: context.textS, size: 12),
                    const SizedBox(width: 4),
                    Text(
                        '${s.trackingPoints.length} '
                        '${context.tr("ship_points")}',
                        style: TextStyle(
                            color: context.textS, fontSize: 10)),
                  ]),
                ),
                const Spacer(),
                Text(context.tr('tap_for_details'),
                    style: TextStyle(
                        color: color, fontSize: 11,
                        fontWeight: FontWeight.w600)),
                const SizedBox(width: 4),
                Icon(Icons.arrow_forward_ios_rounded,
                    color: color, size: 11),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtElapsed(Duration d) {
    if (d.inMinutes < 60) return '${d.inMinutes}د';
    if (d.inHours < 24)   return '${d.inHours}س';
    return '${d.inDays}ي';
  }
}

// ============================================================
//  PROGRESS BAR
// ============================================================
class _ProgressBar extends StatelessWidget {
  final double    progress;
  final Color     color;
  final DateTime  departed;
  final DateTime? expected;
  final DateTime? delivered;

  const _ProgressBar({
    required this.progress,
    required this.color,
    required this.departed,
    this.expected,
    this.delivered,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Progress Track
        Stack(
          children: [
            // Track
            Container(
              height: 6,
              decoration: BoxDecoration(
                color: context.surfaceC,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            // Fill
            FractionallySizedBox(
              widthFactor: progress,
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [color.withOpacity(0.6), color],
                  ),
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: [BoxShadow(
                      color: color.withOpacity(0.3),
                      blurRadius: 4)],
                ),
              ),
            ),
            // Truck icon positioned at progress
            Positioned(
              left: null,
              child: FractionallySizedBox(
                widthFactor: progress.clamp(0.05, 0.95),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Icon(Icons.local_shipping_rounded,
                      color: color, size: 14),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        // Labels
        Row(children: [
          // Departure
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.anchor_rounded,
                color: color, size: 10),
            Text(_fmtShort(departed),
                style: TextStyle(
                    color: context.textS, fontSize: 9)),
          ]),
          const Spacer(),
          // Expected/Delivered
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Icon(
              delivered != null
                  ? Icons.flag_rounded
                  : Icons.location_on_rounded,
              color: delivered != null
                  ? AppTheme.success
                  : context.textS,
              size: 10,
            ),
            Text(
              delivered != null
                  ? _fmtShort(delivered!)
                  : expected != null
                      ? _fmtShort(expected!)
                      : '---',
              style: TextStyle(
                  color: delivered != null
                      ? AppTheme.success
                      : context.textS,
                  fontSize: 9),
            ),
          ]),
        ]),
      ],
    );
  }

  String _fmtShort(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

// ============================================================
//  SHIPMENT DETAIL BOTTOM SHEET
// ============================================================
class _ShipmentDetailSheet extends StatefulWidget {
  final ShipmentModel shipment;
  final VoidCallback  onDelivered;
  final VoidCallback  onAddPoint;

  const _ShipmentDetailSheet({
    required this.shipment,
    required this.onDelivered,
    required this.onAddPoint,
  });

  @override
  State<_ShipmentDetailSheet> createState() =>
      _ShipmentDetailSheetState();
}

class _ShipmentDetailSheetState extends State<_ShipmentDetailSheet> {
  bool _confirming = false;

  Future<void> _confirmDelivery() async {
    setState(() => _confirming = true);
    final ok = await ShipmentService.confirmDelivery(
        shipmentId: widget.shipment.id);
    if (!mounted) return;
    setState(() => _confirming = false);
    if (ok) {
      widget.onDelivered();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.tr('delivery_confirmed')),
        backgroundColor: AppTheme.success,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s     = widget.shipment;
    final color = s.status.color;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.5,
      builder: (_, ctrl) => Container(
        decoration: BoxDecoration(
          color: context.navyLightC,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(children: [
          // Handle
          Container(
            width: 40, height: 4,
            margin: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
                color: context.divC,
                borderRadius: BorderRadius.circular(2)),
          ),

          // Header
          Padding(
            padding: EdgeInsets.fromLTRB(
                context.hPad, 0, context.hPad, 12),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(s.status.icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.containerNo,
                      style: TextStyle(
                          color: context.textP,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          fontFamily: 'monospace')),
                  Text(s.status.label(context),
                      style: TextStyle(
                          color: color, fontSize: 12)),
                ],
              )),
              _SizeBadge(size: s.containerSize, type: s.containerType),
            ]),
          ),
          Divider(height: 1, color: context.divC),

          // Content
          Expanded(
            child: ListView(
              controller: ctrl,
              padding: EdgeInsets.all(context.hPad),
              children: [
                // ── Progress Bar Full ────────────────────
                _FullProgressBar(shipment: s),
                const SizedBox(height: 16),

                // ── Info Grid ────────────────────────────
                _InfoGrid(shipment: s),
                const SizedBox(height: 16),

                // ── Timeline ─────────────────────────────
                _Timeline(points: s.trackingPoints, status: s.status),
                const SizedBox(height: 16),

                // ── Actions ──────────────────────────────
                if (s.isInTransit || s.isDelayed) ...[
                  // إضافة نقطة تتبع
                  OutlinedButton.icon(
                    onPressed: widget.onAddPoint,
                    icon: const Icon(Icons.add_location_rounded, size: 18),
                    label: Text(context.tr('add_tracking_point')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF3B82F6),
                      side: const BorderSide(
                          color: Color(0xFF3B82F6)),
                      padding: const EdgeInsets.symmetric(
                          vertical: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 10),

                  // تأكيد التسليم
                  ElevatedButton.icon(
                    onPressed: _confirming ? null : _confirmDelivery,
                    icon: _confirming
                        ? const SizedBox(
                            width: 16, height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white))
                        : const Icon(Icons.check_circle_rounded,
                            size: 18),
                    label: Text(context.tr('confirm_delivery')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                      textStyle: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15),
                      elevation: 0,
                    ),
                  ),
                ],

                if (s.isDelivered)
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.success.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: AppTheme.success.withOpacity(0.3)),
                    ),
                    child: Row(
                        mainAxisAlignment:
                            MainAxisAlignment.center,
                        children: [
                      const Icon(Icons.check_circle_rounded,
                          color: AppTheme.success, size: 20),
                      const SizedBox(width: 10),
                      Text(context.tr('shipment_delivered_ok'),
                          style: const TextStyle(
                              color: AppTheme.success,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                    ]),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

// ============================================================
//  FULL PROGRESS BAR IN DETAIL SHEET
// ============================================================
class _FullProgressBar extends StatelessWidget {
  final ShipmentModel shipment;
  const _FullProgressBar({required this.shipment});

  @override
  Widget build(BuildContext context) {
    final s     = shipment;
    final color = s.status.color;
    final pct   = s.progressPercent;

    // 3 مراحل: مغادرة ← في الطريق ← وصل
    const stages = ['مغادرة الميناء', 'في الطريق', 'الوصول'];
    int currentStage = s.isDelivered ? 2 : s.isInTransit ? 1 : 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.cardC,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(children: [
        // Stage indicators
        Row(children: stages.asMap().entries.map((e) {
          final i    = e.key;
          final name = e.value;
          final done = i <= currentStage;
          final curr = i == currentStage && !s.isDelivered;
          final stageColor = done ? color : context.textS.withOpacity(0.3);

          return Expanded(child: Column(children: [
            Row(children: [
              if (i > 0)
                Expanded(child: Container(
                    height: 2,
                    color: i <= currentStage
                        ? color.withOpacity(0.5)
                        : context.divC)),
              Container(
                width: 28, height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done
                      ? stageColor.withOpacity(0.15)
                      : context.surfaceC,
                  border: Border.all(
                      color: done ? stageColor : context.divC,
                      width: curr ? 2 : 1),
                ),
                child: curr
                    ? Center(child: Container(
                        width: 10, height: 10,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color)))
                    : Icon(
                        i == 0 ? Icons.anchor_rounded
                            : i == 1 ? Icons.local_shipping_rounded
                            : Icons.flag_rounded,
                        color: stageColor,
                        size: 14),
              ),
              if (i < stages.length - 1)
                Expanded(child: Container(
                    height: 2,
                    color: i < currentStage
                        ? color.withOpacity(0.5)
                        : context.divC)),
            ]),
            const SizedBox(height: 4),
            Text(name,
                style: TextStyle(
                    color: done ? stageColor : context.textS,
                    fontSize: 10,
                    fontWeight: done
                        ? FontWeight.w600
                        : FontWeight.w400),
                textAlign: TextAlign.center),
          ]));
        }).toList()),

        const SizedBox(height: 14),

        // Percent bar
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: pct,
            backgroundColor: context.surfaceC,
            valueColor: AlwaysStoppedAnimation(color),
            minHeight: 8,
          ),
        ),
        const SizedBox(height: 6),
        Row(children: [
          Text(_fmtFull(s.departureTime),
              style: TextStyle(color: context.textS, fontSize: 10)),
          const Spacer(),
          Text('${(pct * 100).toInt()}%',
              style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
          const Spacer(),
          Text(
            s.actualArrival != null
                ? _fmtFull(s.actualArrival!)
                : s.expectedArrival != null
                    ? _fmtFull(s.expectedArrival!)
                    : '---',
            style: TextStyle(color: context.textS, fontSize: 10),
          ),
        ]),
      ]),
    );
  }

  String _fmtFull(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '${t.day}/${t.month}  $h:$m';
  }
}

// ============================================================
//  INFO GRID
// ============================================================
class _InfoGrid extends StatelessWidget {
  final ShipmentModel shipment;
  const _InfoGrid({required this.shipment});

  @override
  Widget build(BuildContext context) {
    final s = shipment;
    final items = [
      (Icons.person_rounded,          context.tr('driver_name'),   s.driverName),
      (Icons.phone_rounded,           context.tr('driver_phone'),  s.driverPhone),
      (Icons.local_shipping_outlined, context.tr('truck_plate'),   s.truckPlate),
      (Icons.straighten_rounded,      context.tr('container_size'),s.containerSize),
      (Icons.schedule_rounded,        context.tr('departure'),     _fmtFull(s.departureTime)),
      (Icons.timer_outlined,          context.tr('elapsed'),       _fmtElapsed(s.elapsed)),
    ];

    return GridView.count(
      crossAxisCount: 2,
      childAspectRatio: 3.0,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      children: items.map((item) => Container(
        padding: const EdgeInsets.symmetric(
            horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: context.cardC,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.divC),
        ),
        child: Row(children: [
          Icon(item.$1, color: AppTheme.accent, size: 14),
          const SizedBox(width: 7),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(item.$2,
                  style: TextStyle(
                      color: context.textS, fontSize: 9)),
              Text(item.$3,
                  style: TextStyle(
                      color: context.textP,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          )),
        ]),
      )).toList(),
    );
  }

  String _fmtFull(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '${t.day}/${t.month}/${t.year}  $h:$m';
  }

  String _fmtElapsed(Duration d) {
    if (d.inMinutes < 60) return '${d.inMinutes} دقيقة';
    if (d.inHours < 24)   return '${d.inHours} ساعة';
    return '${d.inDays} يوم';
  }
}

// ============================================================
//  TIMELINE WIDGET
// ============================================================
class _Timeline extends StatelessWidget {
  final List<TrackingPoint> points;
  final ShipmentStatus      status;

  const _Timeline({required this.points, required this.status});

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: context.cardC,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.divC),
        ),
        child: Column(children: [
          Icon(Icons.timeline_rounded,
              color: context.textS.withOpacity(0.3), size: 36),
          const SizedBox(height: 8),
          Text(context.tr('no_tracking_points'),
              style: TextStyle(
                  color: context.textS, fontSize: 13)),
        ]),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: context.cardC,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.divC),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start,
          children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Row(children: [
            const Icon(Icons.timeline_rounded,
                color: AppTheme.accent, size: 15),
            const SizedBox(width: 6),
            Text(context.tr('tracking_timeline'),
                style: TextStyle(
                    color: context.textP,
                    fontSize: 13,
                    fontWeight: FontWeight.w700)),
            const Spacer(),
            Text('${points.length} ${context.tr("ship_points")}',
                style: TextStyle(
                    color: context.textS, fontSize: 11)),
          ]),
        ),
        Divider(height: 1, color: context.divC),

        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: points.length,
          itemBuilder: (_, i) {
            final p       = points[i];
            final isLast  = i == points.length - 1;
            final color   = p.statusColor;

            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Timeline Line + Dot
                  Column(children: [
                    const SizedBox(height: 14),
                    Container(
                      width: 28, height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: color.withOpacity(0.12),
                        border: Border.all(color: color, width: 1.5),
                      ),
                      child: Icon(p.statusIcon,
                          color: color, size: 13),
                    ),
                    if (!isLast)
                      Container(
                          width: 2, height: 40,
                          color: context.divC),
                  ]),
                  const SizedBox(width: 12),

                  // Content
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(
                              child: Text(p.locationName,
                                  style: TextStyle(
                                      color: context.textP,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600)),
                            ),
                            Text(_fmtFull(p.eventTime),
                                style: TextStyle(
                                    color: context.textS,
                                    fontSize: 10)),
                          ]),
                          if (p.notes != null &&
                              p.notes!.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(p.notes!,
                                style: TextStyle(
                                    color: context.textS,
                                    fontSize: 11)),
                          ],
                          const SizedBox(height: 2),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: color.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(p.status,
                                style: TextStyle(
                                    color: color,
                                    fontSize: 9,
                                    fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 8),
      ]),
    );
  }

  String _fmtFull(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '${t.day}/${t.month}  $h:$m';
  }
}

// ============================================================
//  ADD TRACKING POINT SHEET
// ============================================================
class _AddTrackingPointSheet extends StatefulWidget {
  final ShipmentModel shipment;
  final VoidCallback  onAdded;

  const _AddTrackingPointSheet({
    required this.shipment,
    required this.onAdded,
  });

  @override
  State<_AddTrackingPointSheet> createState() =>
      _AddTrackingPointSheetState();
}

class _AddTrackingPointSheetState
    extends State<_AddTrackingPointSheet> {
  final _locCtrl   = TextEditingController();
  final _notesCtrl = TextEditingController();
  String _status   = 'checkpoint';
  bool   _loading  = false;

  final _statuses = [
    ('checkpoint', 'نقطة مرور',    Icons.location_on_rounded),
    ('delayed',    'تأخير',         Icons.warning_rounded),
    ('arrived',    'وصول',          Icons.flag_rounded),
  ];

  Future<void> _submit() async {
    if (_locCtrl.text.trim().isEmpty) return;
    setState(() => _loading = true);

    final ok = await ShipmentService.addTrackingPoint(
      shipmentId:   widget.shipment.id,
      locationName: _locCtrl.text.trim(),
      status:       _status,
      notes: _notesCtrl.text.trim().isEmpty
          ? null
          : _notesCtrl.text.trim(),
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (ok) {
      widget.onAdded();
      if (mounted) Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(context.tr('add_point_error')),
        backgroundColor: AppTheme.danger,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  void dispose() {
    _locCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: context.navyLightC,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(context.hPad, 12, context.hPad, 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
                color: context.divC,
                borderRadius: BorderRadius.circular(2)),
          ),

          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.add_location_rounded,
                color: Color(0xFF3B82F6), size: 18),
            const SizedBox(width: 8),
            Text(context.tr('add_tracking_point'),
                style: TextStyle(
                    color: context.textP,
                    fontSize: 16,
                    fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 20),

          // نوع النقطة
          Row(children: _statuses.map((s) {
            final sel = _status == s.$1;
            final color = s.$1 == 'arrived'
                ? AppTheme.success
                : s.$1 == 'delayed'
                    ? AppTheme.danger
                    : const Color(0xFF3B82F6);
            return Expanded(child: GestureDetector(
              onTap: () => setState(() => _status = s.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: EdgeInsets.only(
                    left: s.$1 == _statuses[0].$1 ? 0 : 6),
                padding: const EdgeInsets.symmetric(
                    vertical: 10),
                decoration: BoxDecoration(
                  color: sel
                      ? color.withOpacity(0.15)
                      : context.cardC,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: sel ? color : context.divC,
                      width: sel ? 1.5 : 1),
                ),
                child: Column(children: [
                  Icon(s.$3,
                      color: sel ? color : context.textS,
                      size: 18),
                  const SizedBox(height: 3),
                  Text(s.$2,
                      style: TextStyle(
                          color: sel ? color : context.textS,
                          fontSize: 11,
                          fontWeight: sel
                              ? FontWeight.w700
                              : FontWeight.w400)),
                ]),
              ),
            ));
          }).toList()),
          const SizedBox(height: 14),

          // اسم الموقع
          _InputField(
            ctrl:        _locCtrl,
            hint:        context.tr('location_name_hint'),
            icon:        Icons.location_on_rounded,
            color:       const Color(0xFF3B82F6),
          ),
          const SizedBox(height: 10),

          // ملاحظات
          _InputField(
            ctrl:        _notesCtrl,
            hint:        context.tr('notes_optional'),
            icon:        Icons.notes_rounded,
            color:       context.textS,
          ),
          const SizedBox(height: 16),

          // زر الإضافة
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _loading ? null : _submit,
              icon: _loading
                  ? const SizedBox(
                      width: 16, height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.add_location_alt_rounded,
                      size: 18),
              label: Text(context.tr('add_point_btn')),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF3B82F6),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
                textStyle: const TextStyle(
                    fontWeight: FontWeight.w800, fontSize: 15),
                elevation: 0,
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

// ============================================================
//  SMALL WIDGETS
// ============================================================

class _SummaryCard extends StatelessWidget {
  final String       label;
  final int          value;
  final Color        color;
  final IconData     icon;
  final VoidCallback onTap;
  final bool         selected;

  const _SummaryCard({
    required this.label, required this.value, required this.color,
    required this.icon,  required this.onTap, required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? color.withOpacity(0.12)
                : context.surfaceC,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: selected
                    ? color.withOpacity(0.4)
                    : context.divC,
                width: selected ? 1.5 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, color: color, size: 14),
                const Spacer(),
                Text('$value',
                    style: TextStyle(
                        color: color,
                        fontSize: 20,
                        fontWeight: FontWeight.w900)),
              ]),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(
                      color: context.textS, fontSize: 10),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}

class _HBtn extends StatelessWidget {
  final IconData icon; final Color color; final VoidCallback onTap;
  const _HBtn({required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
          color: context.surfaceC,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.divC)),
      child: Icon(icon, color: color, size: 18),
    ),
  );
}

class _SizeBadge extends StatelessWidget {
  final String size; final String type;
  const _SizeBadge({required this.size, required this.type});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
            color: AppTheme.accent.withOpacity(0.1),
            borderRadius: BorderRadius.circular(6)),
        child: Text(size,
            style: const TextStyle(
                color: AppTheme.accent,
                fontSize: 10,
                fontWeight: FontWeight.w700)),
      ),
      if (type != 'dry') ...[
        const SizedBox(width: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
              color: AppTheme.warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(6)),
          child: Text(type,
              style: const TextStyle(
                  color: AppTheme.warning,
                  fontSize: 10,
                  fontWeight: FontWeight.w700)),
        ),
      ],
    ],
  );
}

class _MiniInfo extends StatelessWidget {
  final IconData icon; final String value; final Color color;
  const _MiniInfo({required this.icon, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, color: color, size: 11),
      const SizedBox(width: 4),
      Text(value, style: TextStyle(color: color, fontSize: 11),
          maxLines: 1, overflow: TextOverflow.ellipsis),
    ],
  );
}

class _LastPointRow extends StatelessWidget {
  final TrackingPoint point;
  const _LastPointRow({required this.point});

  @override
  Widget build(BuildContext context) {
    final color = point.statusColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(children: [
        Icon(point.statusIcon, color: color, size: 12),
        const SizedBox(width: 6),
        Expanded(child: Text(point.locationName,
            style: TextStyle(color: context.textP,
                fontSize: 11, fontWeight: FontWeight.w600),
            maxLines: 1, overflow: TextOverflow.ellipsis)),
        Text(_fmt(point.eventTime),
            style: TextStyle(color: context.textS, fontSize: 10)),
      ]),
    );
  }

  String _fmt(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }
}

class _RemainingRow extends StatelessWidget {
  final Duration remaining;
  const _RemainingRow({required this.remaining});

  @override
  Widget build(BuildContext context) {
    final color = remaining.inMinutes < 30
        ? AppTheme.danger : AppTheme.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(children: [
        Icon(Icons.timer_outlined, color: color, size: 12),
        const SizedBox(width: 5),
        Text(
          '${context.tr("eta")}: ${_fmt(remaining)}',
          style: TextStyle(
              color: color, fontSize: 11,
              fontWeight: FontWeight.w600),
        ),
      ]),
    );
  }

  String _fmt(Duration d) {
    if (d.inMinutes < 60) return '${d.inMinutes} دقيقة';
    return '${d.inHours}س ${d.inMinutes % 60}د';
  }
}

class _InputField extends StatelessWidget {
  final TextEditingController ctrl;
  final String hint; final IconData icon; final Color color;
  const _InputField({
    required this.ctrl, required this.hint,
    required this.icon, required this.color,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
        color: context.cardC,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.divC)),
    child: TextField(
      controller: ctrl,
      style: TextStyle(color: context.textP, fontSize: 14),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: context.textS, fontSize: 13),
        prefixIcon: Icon(icon, color: color, size: 18),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: 12, vertical: 14),
      ),
    ),
  );
}
