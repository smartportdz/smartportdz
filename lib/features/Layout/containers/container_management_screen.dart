// ============================================================
//  container_management_screen.dart
//  شاشة إدارة الحاويات — مع استيراد Excel
//  ✅ ThemeProvider  — وضع فاتح / غامق
//  ✅ Responsive     — موبايل / تابلت / ديسكتوب
//  ✅ i18n           — العربية (RTL) / الفرنسية (LTR)
//  Smart Port v1.0.0
// ============================================================

import 'dart:io';
import 'dart:typed_data';
import 'package:excel/excel.dart' hide Border;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/themeprovider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../shared/responsive/responsive.dart';


final supabase = Supabase.instance.client;

// ============================================================
//  COLORS — يتكيف مع الثيم
// ============================================================
class CMColors {
  final bool dark;
  const CMColors(this.dark);

// ── خلفيات وأسطح (التحول إلى الزمرد العميق)
  Color get bg      => dark ? const Color(0xFF080F0F) : const Color(0xFFF9FBFB);
  Color get surface => dark ? const Color(0xFF0D1A1A) : const Color(0xFFFFFFFF);
  Color get card    => dark ? const Color(0xFF112020) : const Color(0xFFF1F5F5);
  Color get card2   => dark ? const Color(0xFF152A2A) : const Color(0xFFFFFFFF);
  Color get border  => dark ? const Color(0xFF1A3030) : const Color(0xFFE5E7EB);
  Color get border2 => dark ? const Color(0xFF223F3F) : const Color(0xFFD1D5DB);

// ── نصوص (تباين مريح للعين بلمحة خضراء)
  Color get textPrim => dark ? const Color(0xFFF0FDF4) : const Color(0xFF080F0F);
  Color get textSec  => dark ? const Color(0xFF6B7280) : const Color(0xFF6B7280);
  Color get textMid  => dark ? const Color(0xFF9CA3AF) : const Color(0xFF4B5563);

// ── ألوان ثابتة (اللون الأساسي الآن هو الزمرد)
  static const Color blue   = Color(0xFF10B981); // Emerald Primary
  static const Color blueLt = Color(0xFF34D399); // Emerald Light
  static const Color blueDk = Color(0xFF059669); // Emerald Dark
  static const Color cyan   = Color(0xFF06B6D4);
  static const Color green  = Color(0xFF10B981); // Emerald
  static const Color amber  = Color(0xFFF59E0B);
  static const Color red    = Color(0xFFEF4444);
  static const Color purple = Color(0xFF8B5CF6);
}

// ============================================================
//  MODEL
// ============================================================
class ContainerModel {
  final String   id;
  final String   containerNo;
  final String   size;
  final String   containerType;
  final String   status;
  final DateTime createdAt;
  final bool     isDeleted;
  final String?  yardSlot;
  final String?  agentName;

  const ContainerModel({
    required this.id,
    required this.containerNo,
    required this.size,
    required this.containerType,
    required this.status,
    required this.createdAt,
    required this.isDeleted,
    this.yardSlot,
    this.agentName,
  });

  factory ContainerModel.fromJson(Map<String, dynamic> j) => ContainerModel(
    id:            j['id']             as String,
    containerNo:   j['container_no']   as String,
    size:          j['size']           as String?  ?? '---',
    containerType: j['container_type'] as String?  ?? 'dry',
    status:        j['status']         as String?  ?? 'onboard',
    createdAt:     DateTime.parse(j['created_at'] as String),
    isDeleted:     j['is_deleted']     as bool?    ?? false,
    yardSlot:      j['yard_slot']      as String?,
    agentName:     j['agent_name']     as String?,
  );

  /// Couleur selon le statut
  Color get statusColor {
    switch (status) {
      case 'onboard':    return CMColors.green;
      case 'in_transit': return CMColors.amber;
      case 'delivered':  return CMColors.blue;
      default:           return const Color(0xFF3D4E6E);
    }
  }

  /// Clé i18n du statut (à traduire dans le widget)
  String get statusKey {
    switch (status) {
      case 'onboard':    return 'cm_status_onboard';
      case 'in_transit': return 'cm_status_transit';
      case 'delivered':  return 'cm_status_delivered';
      default:           return status;
    }
  }

  /// Couleur selon le type
  Color get typeColor {
    switch (containerType) {
      case 'reefer':   return CMColors.cyan;
      case 'open_top': return CMColors.purple;
      default:         return const Color(0xFF64748B);
    }
  }

  /// Clé i18n du type (à traduire dans le widget)
  String get typeKey {
    switch (containerType) {
      case 'reefer':   return 'cm_type_reefer';
      case 'open_top': return 'cm_type_open';
      default:         return 'cm_type_dry';
    }
  }
}

// ============================================================
//  IMPORT RESULT
// ============================================================
class ImportResult {
  final int          imported;
  final int          skipped;
  final int          errors;
  final List<String> errorMessages;

  const ImportResult({
    required this.imported,
    required this.skipped,
    required this.errors,
    required this.errorMessages,
  });
}

// ============================================================
//  SERVICE
// ============================================================
class ContainerService {

  static Future<List<ContainerModel>> fetchContainers({
    String? statusFilter,
    String? sizeFilter,
    String? searchQuery,
    bool includeDeleted = false,
  }) async {
    try {
      var query = supabase.from('containers').select('''
        *,
        container_locations(
          yard_slots(block, row_no, slot_no, yards(name))
        ),
        appointments!left(agents(company_name))
      ''');

      if (!includeDeleted) query = query.eq('is_deleted', false);
      if (statusFilter != null && statusFilter.isNotEmpty)
        query = query.eq('status', statusFilter);
      if (sizeFilter != null && sizeFilter.isNotEmpty)
        query = query.eq('size', sizeFilter);

      final res = await query
          .order('created_at', ascending: false)
          .limit(200);

      return (res as List).map((e) {
        final map = Map<String, dynamic>.from(e as Map);
        final loc  = e['container_locations'];
        final slot = loc is Map ? loc['yard_slots'] : null;
        if (slot is Map) {
          final yard = slot['yards'];
          map['yard_slot'] =
              '${yard?['name'] ?? ''} — ${slot['block']}/'
              '${slot['row_no']}/${slot['slot_no']}';
        }
        final appts = e['appointments'];
        if (appts is List && appts.isNotEmpty) {
          map['agent_name'] = appts.first['agents']?['company_name'];
        }
        return ContainerModel.fromJson(map);
      }).where((c) {
        if (searchQuery == null || searchQuery.isEmpty) return true;
        return c.containerNo.toLowerCase().contains(searchQuery.toLowerCase());
      }).toList();
    } catch (e) {
      print('fetchContainers error: $e');
      return [];
    }
  }

  static Future<({bool ok, String? error})> addContainer({
    required String containerNo,
    required String size,
    required String containerType,
    required String status,
  }) async {
    try {
      final exists = await supabase
          .from('containers')
          .select('id')
          .eq('container_no', containerNo.trim())
          .maybeSingle();
      if (exists != null) return (ok: false, error: 'cm_no_exists');

      await supabase.from('containers').insert({
        'container_no':   containerNo.trim().toUpperCase(),
        'size':           size,
        'container_type': containerType,
        'status':         status,
        'is_deleted':     false,
      });
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  static Future<({bool ok, String? error})> updateContainer({
    required String id,
    String? status,
    String? containerType,
  }) async {
    try {
      final update = <String, dynamic>{};
      if (status        != null) update['status']         = status;
      if (containerType != null) update['container_type'] = containerType;
      if (update.isEmpty) return (ok: true, error: null);
      await supabase.from('containers').update(update).eq('id', id);
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  static Future<({bool ok, String? error})> softDelete(String id) async {
    try {
      await supabase.from('containers')
          .update({'is_deleted': true}).eq('id', id);
      return (ok: true, error: null);
    } catch (e) {
      return (ok: false, error: e.toString());
    }
  }

  // ── استيراد من Excel — رسائل الخطأ تُرجع كمفاتيح i18n ─────
  static Future<ImportResult> importFromExcel(
      Uint8List bytes, {
        required String Function(String, Map<String, String>) trFmt,
      }) async {
    int imported = 0, skipped = 0, errors = 0;
    final errorMessages = <String>[];

    try {
      final excel = Excel.decodeBytes(bytes);

      if (excel.tables.isEmpty) {
        return ImportResult(
          imported: 0,
          skipped: 0,
          errors: 1,
          errorMessages: [trFmt('cm_import_no_sheet', {})],
        );
      }

      final sheet = excel.tables.values.first;
      final rows = sheet.rows;

      if (rows.isEmpty) {
        return ImportResult(
          imported: 0,
          skipped: 0,
          errors: 1,
          errorMessages: [trFmt('cm_import_empty', {})],
        );
      }

      final header = rows[0]
          .map((c) => c?.value?.toString().trim() ?? '')
          .toList();

      final noIdx   = _colIndex(header, ['رقم الحاوية', 'container_no']);
      final sizeIdx = _colIndex(header, ['الحجم', 'size']);
      final typeIdx = _colIndex(header, ['النوع', 'container_type', 'type']);
      final stIdx   = _colIndex(header, ['الحالة', 'status']);

      if (noIdx == -1 || sizeIdx == -1) {
        return ImportResult(
          imported: 0,
          skipped: 0,
          errors: 1,
          errorMessages: [trFmt('cm_import_no_cols', {})],
        );
      }

      for (int i = 1; i < rows.length && i <= 500; i++) {
        final row = rows[i];
        if (row.isEmpty || row.every((c) => c?.value == null)) continue;

        final no   = _cellStr(row, noIdx);
        final size = _cellStr(row, sizeIdx);

        if (no.isEmpty || size.isEmpty) {
          errors++;
          errorMessages.add(
              trFmt('cm_import_row_empty', {'row': '$i'}));
          continue;
        }

        final cleanSize = size.toLowerCase().contains('40') ? '40ft' : '20ft';
        final type = _normalizeType(_cellStr(row, typeIdx));
        final st   = _normalizeStatus(_cellStr(row, stIdx));

        try {
          await supabase.from('containers').upsert({
            'container_no':   no.toUpperCase(),
            'size':           cleanSize,
            'container_type': type,
            'status':         st,
            'is_deleted':     false,
          }, onConflict: 'container_no', ignoreDuplicates: true);

          imported++;
        } catch (e) {
          errors++;
          errorMessages.add(
            trFmt('cm_import_row_err', {
              'row': '$i',
              'no': no,
              'msg': e.toString(),
            }),
          );
        }
      }
    } catch (e) {
      errors++;
      errorMessages.add(
        trFmt('cm_import_file_err', {'err': e.toString()}),
      );
    }

    return ImportResult(
      imported: imported,
      skipped: skipped,
      errors: errors,
      errorMessages: errorMessages,
    );
  }

  static int _colIndex(List<String> header, List<String> names) {
    for (final name in names) {
      final i = header.indexWhere(
          (h) => h.toLowerCase().contains(name.toLowerCase()));
      if (i != -1) return i;
    }
    return -1;
  }

  static String _cellStr(List<dynamic> row, int idx) {
    if (idx < 0 || idx >= row.length) return '';
    return row[idx]?.value?.toString().trim() ?? '';
  }

  static String _normalizeType(String v) {
    if (v.contains('reefer') || v.contains('مبرد')) return 'reefer';
    if (v.contains('open')   || v.contains('مكشوف')) return 'open_top';
    return 'dry';
  }

  static String _normalizeStatus(String v) {
    if (v.contains('transit') || v.contains('نقل')) return 'in_transit';
    if (v.contains('deliver') || v.contains('سلم')) return 'delivered';
    return 'onboard';
  }

  static RealtimeChannel listen(void Function() onUpdate) {
    return supabase
        .channel('containers-mgmt')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public', table: 'containers',
          callback: (_) => onUpdate())
        .subscribe();
  }
}

// ============================================================
//  SCREEN
// ============================================================
class ContainerManagementScreen extends StatefulWidget {
  const ContainerManagementScreen({super.key});

  @override
  State<ContainerManagementScreen> createState() =>
      _ContainerManagementScreenState();
}

class _ContainerManagementScreenState
    extends State<ContainerManagementScreen>
    with TickerProviderStateMixin {

  List<ContainerModel> _containers = [];
  bool    _loading     = true;
  bool    _hasError    = false;
  String  _search      = '';
  String? _statusFilter;
  String? _sizeFilter;
  bool    _showDeleted = false;

  RealtimeChannel? _channel;

  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;
  final _searchCtrl = TextEditingController();

  // ── Helpers thème / i18n ──────────────────────────────────
  CMColors get _c =>
      CMColors(Provider.of<ThemeProvider>(context, listen: false).isDarkMode);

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

  // ── Stats ─────────────────────────────────────────────────
  Map<String, int> get _stats => {
    'total':      _containers.length,
    'onboard':    _containers.where((c) => c.status == 'onboard').length,
    'in_transit': _containers.where((c) => c.status == 'in_transit').length,
    'delivered':  _containers.where((c) => c.status == 'delivered').length,
    'ft20':       _containers.where((c) => c.size == '20ft').length,
    'ft40':       _containers.where((c) => c.size == '40ft').length,
  };

  List<ContainerModel> get _filtered => _containers.where((c) {
    if (_search.isNotEmpty &&
        !c.containerNo.toLowerCase().contains(_search)) return false;
    if (_statusFilter != null && c.status != _statusFilter) return false;
    if (_sizeFilter   != null && c.size   != _sizeFilter)  return false;
    return true;
  }).toList();

  // ── Init / Dispose ────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500))
      ..forward();
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _load();
    _channel = ContainerService.listen(() { if (mounted) _load(); });
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _searchCtrl.dispose();
    _channel?.unsubscribe();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _hasError = false; });
    final list = await ContainerService.fetchContainers(
        includeDeleted: _showDeleted);
    if (!mounted) return;
    setState(() { _containers = list; _loading = false; });
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark   = context.watch<ThemeProvider>().isDarkMode;
    final isArabic = context.watch<LocaleProvider>().locale.languageCode == 'ar';

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: CMColors(isDark).bg,
        body: FadeTransition(
          opacity: _fadeAnim,
          child: SafeArea(child: Column(children: [
            _buildHeader(),
            _buildStats(),
            _buildSearchBar(),
            _buildFilters(),
            Expanded(child: _loading
                ? _loadingWidget()
                : _hasError
                    ? _errorWidget()
                    : _buildList()),
          ])),
        ),
        floatingActionButton: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FloatingActionButton(
              heroTag: 'excel',
              onPressed: _importExcel,
              backgroundColor: CMColors.green,
              foregroundColor: Colors.white,
              mini: true,
              tooltip: _tr('cm_import_excel_tip'),
              child: const Icon(Icons.upload_file_rounded, size: 20)),
            const SizedBox(height: 10),
            FloatingActionButton.extended(
              heroTag: 'add',
              onPressed: _showAddSheet,
              backgroundColor: CMColors.blue,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(_tr('cm_add_container'),
                  style: const TextStyle(fontWeight: FontWeight.w800))),
          ],
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────
  Widget _buildHeader() {
    final c      = _c;
    final isDesk = Responsive.isDesktop(context);
    final hPad   = isDesk ? 32.0 : 20.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
      child: Row(children: [
        // أيقونة
        Container(
          width: isDesk ? 52 : 44,
          height: isDesk ? 52 : 44,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [CMColors.blue, CMColors.blueDk]),
            borderRadius: BorderRadius.circular(13),
            boxShadow: [BoxShadow(
                color: CMColors.blue.withOpacity(0.3),
                blurRadius: 12,
                offset: const Offset(0, 4))]),
          child: Icon(Icons.inventory_2_rounded,
              color: Colors.white, size: isDesk ? 26 : 22)),
        const SizedBox(width: 14),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_tr('cm_title'),
                style: TextStyle(
                    color: c.textPrim,
                    fontSize: isDesk ? 22 : 19,
                    fontWeight: FontWeight.w800)),
            Text(_trFmt('cm_count', {'count': '${_filtered.length}'}),
                style: TextStyle(color: c.textSec, fontSize: 12)),
          ])),
        // زر المحذوفات
        GestureDetector(
          onTap: () { setState(() => _showDeleted = !_showDeleted); _load(); },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: _showDeleted
                  ? CMColors.red.withOpacity(0.12)
                  : c.surface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: _showDeleted
                    ? CMColors.red.withOpacity(0.4)
                    : c.border)),
            child: Row(children: [
              Icon(Icons.delete_outline_rounded,
                  color: _showDeleted ? CMColors.red : c.textSec,
                  size: 15),
              const SizedBox(width: 4),
              Text(_tr('cm_deleted_btn'),
                  style: TextStyle(
                      color: _showDeleted ? CMColors.red : c.textSec,
                      fontSize: 10,
                      fontWeight: _showDeleted
                          ? FontWeight.w700 : FontWeight.w400)),
            ])),
        ),
        const SizedBox(width: 8),
        // زر التحديث
        GestureDetector(
          onTap: _load,
          child: Container(
            width: 36, height: 36,
            decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: c.border)),
            child: Icon(Icons.refresh_rounded, color: c.textSec, size: 18))),
      ]),
    );
  }

  // ── Stats ─────────────────────────────────────────────────
  Widget _buildStats() {
    final hPad = Responsive.isDesktop(context) ? 32.0 : 20.0;

    final tiles = [
      (_tr('cm_stat_all'),       '${_stats['total']}',      CMColors.blueLt,  null),
      (_tr('cm_stat_onboard'),   '${_stats['onboard']}',    CMColors.green,   'onboard'),
      (_tr('cm_stat_transit'),   '${_stats['in_transit']}', CMColors.amber,   'in_transit'),
      (_tr('cm_stat_delivered'), '${_stats['delivered']}',  CMColors.blue,    'delivered'),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 0),
      child: Row(
        children: tiles.map((t) => Expanded(
          child: GestureDetector(
            onTap: () => setState(() =>
                _statusFilter = _statusFilter == t.$4 ? null : t.$4),
            child: _StatTile(
              label:     t.$1,
              value:     t.$2,
              color:     t.$3,
              selected:  _statusFilter == t.$4,
            ),
          ),
        )).toList(),
      ),
    );
  }

  // ── Search Bar ────────────────────────────────────────────
  Widget _buildSearchBar() {
    final c    = _c;
    final hPad = Responsive.isDesktop(context) ? 32.0 : 20.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
      child: Container(
        height: 44,
        decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border)),
        child: TextField(
          controller: _searchCtrl,
          style: TextStyle(
              color: c.textPrim, fontSize: 13, fontFamily: 'monospace'),
          onChanged: (v) => setState(() => _search = v.toLowerCase()),
          decoration: InputDecoration(
            hintText:  _tr('cm_search_hint'),
            hintStyle: TextStyle(color: c.textSec, fontSize: 12),
            prefixIcon: Icon(Icons.search_rounded,
                color: c.textSec, size: 18),
            suffixIcon: _search.isNotEmpty
                ? GestureDetector(
                    onTap: () {
                      setState(() => _search = '');
                      _searchCtrl.clear();
                    },
                    child: Icon(Icons.close_rounded,
                        color: c.textSec, size: 16))
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 12, vertical: 13)),
        )),
    );
  }

  // ── Filters ───────────────────────────────────────────────
  Widget _buildFilters() {
    final hPad = Responsive.isDesktop(context) ? 32.0 : 20.0;
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(hPad, 8, hPad, 0),
        children: [
          _FilterChip('20ft', CMColors.cyan, _sizeFilter == '20ft',
              () => setState(() =>
                  _sizeFilter = _sizeFilter == '20ft' ? null : '20ft')),
          const SizedBox(width: 7),
          _FilterChip('40ft', CMColors.purple, _sizeFilter == '40ft',
              () => setState(() =>
                  _sizeFilter = _sizeFilter == '40ft' ? null : '40ft')),
        ],
      ),
    );
  }

  // ── List ──────────────────────────────────────────────────
  Widget _buildList() {
    final list   = _filtered;
    final hPad   = Responsive.isDesktop(context) ? 32.0 : 20.0;
    final c      = _c;

    if (list.isEmpty) {
      return Center(child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.inventory_2_outlined,
              color: c.textSec.withOpacity(0.3), size: 56),
          const SizedBox(height: 14),
          Text(_tr('cm_no_containers'),
              style: TextStyle(color: c.textSec, fontSize: 14)),
          const SizedBox(height: 6),
          Text(_tr('cm_no_containers_hint'),
              style: TextStyle(color: c.textSec, fontSize: 11)),
        ]));
    }

    // ── Grille pour tablette/desktop ─────────────────────────
    if (Responsive.isTablet(context) || Responsive.isDesktop(context)) {
      final cols = Responsive.isDesktop(context) ? 3 : 2;
      return RefreshIndicator(
        onRefresh: _load,
        color: CMColors.blue, backgroundColor: c.card,
        child: GridView.builder(
          padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 100),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: Responsive.isDesktop(context) ? 2.0 : 1.75,
          ),
          itemCount: list.length,
          itemBuilder: (_, i) => _ContainerCard(
            container: list[i],
            onEdit:    () => _showEditSheet(list[i]),
            onDelete:  () => _delete(list[i]),
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      color: CMColors.blue, backgroundColor: c.card,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 100),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 7),
        itemBuilder: (_, i) => _ContainerCard(
          container: list[i],
          onEdit:    () => _showEditSheet(list[i]),
          onDelete:  () => _delete(list[i]),
        ),
      ),
    );
  }

  // ============================================================
  //  ACTIONS
  // ============================================================
  Future<void> _importExcel() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls'],
      allowMultiple: false,
      withData: true, // 🔥 مهم جدًا
    );

    if (result == null || result.files.isEmpty) return;

    final bytes = result.files.single.bytes;
    if (bytes == null) return;

    _showImportProgress(bytes);
  }
  Future<void> _showImportProgress(Uint8List  path) async {
    final res = await showDialog<ImportResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ImportProgressDialog(
        bytes: path,
        trFmt: _trFmt,
      ),
    );

    if (res != null) {
      _showImportResult(res);
      if (res.imported > 0) _load();
    }
  }

  void _showImportResult(ImportResult res) {
    showDialog(
      context: context,
      builder: (_) => _ImportResultDialog(result: res),
    );
  }

  // ── إضافة حاوية ───────────────────────────────────────────
  void _showAddSheet() {
    final noCtrl  = TextEditingController();
    String size   = '40ft';
    String type   = 'dry';
    String status = 'onboard';
    bool   loading = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(builder: (ctx, setS) {
          final c = CMColors(
              Provider.of<ThemeProvider>(ctx, listen: false).isDarkMode);

          // Helper local pour les tuiles de sélection
          Widget _selTile(String val, String label, Color color,
              bool selected, void Function() onTap) =>
            Expanded(child: Padding(
              padding: const EdgeInsets.only(right: 5),
              child: GestureDetector(
                onTap: onTap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: selected
                        ? color.withOpacity(0.15)
                        : c.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: selected
                            ? color.withOpacity(0.5)
                            : c.border)),
                  child: Center(child: Text(label,
                    style: TextStyle(
                      color: selected ? color : c.textSec,
                      fontSize: 12,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500)))))));

          return Container(
            decoration: BoxDecoration(
                color: c.card2,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24))),
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _handle(c),
                Text(_tr('cm_add_title'),
                    style: TextStyle(color: c.textPrim,
                        fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 18),

                // رقم الحاوية
                _InputField(_tr('cm_no_label'), noCtrl,
                    Icons.inventory_2_rounded, CMColors.blue,
                    hint: _tr('cm_no_hint'),
                    caps: TextCapitalization.characters),
                const SizedBox(height: 12),

                // الحجم
                _SectionLabel(_tr('cm_size_label'), c),
                const SizedBox(height: 6),
                Row(children: ['20ft', '40ft'].map((s) =>
                  _selTile(s, s, CMColors.blue, size == s,
                      () => setS(() => size = s))).toList()),
                const SizedBox(height: 12),

                // النوع
                _SectionLabel(_tr('cm_type_label'), c),
                const SizedBox(height: 6),
                Row(children: [
                  ('dry',      _tr('cm_type_dry'),   c.textMid),
                  ('reefer',   _tr('cm_type_reefer'), CMColors.cyan),
                  ('open_top', _tr('cm_type_open'),   CMColors.purple),
                ].map(((String, String, Color) t) =>
                  _selTile(t.$1, t.$2, t.$3, type == t.$1,
                      () => setS(() => type = t.$1))).toList()),
                const SizedBox(height: 12),

                // الحالة
                _SectionLabel(_tr('cm_init_status'), c),
                const SizedBox(height: 6),
                Row(children: [
                  ('onboard',    _tr('cm_status_onboard'), CMColors.green),
                  ('in_transit', _tr('cm_status_transit'), CMColors.amber),
                ].map(((String, String, Color) t) =>
                  _selTile(t.$1, t.$2, t.$3, status == t.$1,
                      () => setS(() => status = t.$1))).toList()),
                const SizedBox(height: 20),

                SizedBox(width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: loading ? null : () async {
                      if (noCtrl.text.trim().isEmpty) {
                        _snack(_tr('cm_no_required'), CMColors.red);
                        return;
                      }
                      setS(() => loading = true);
                      final res = await ContainerService.addContainer(
                        containerNo:   noCtrl.text,
                        size:          size,
                        containerType: type,
                        status:        status,
                      );
                      if (!mounted) return;
                      Navigator.pop(ctx);
                      _snack(
                        res.ok ? _tr('cm_added_ok')
                            : (res.error == 'cm_no_exists'
                                ? _tr('cm_no_exists')
                                : (res.error ?? _tr('error'))),
                        res.ok ? CMColors.green : CMColors.red);
                      if (res.ok) _load();
                    },
                    icon: loading
                        ? const SizedBox(
                            width: 18, height: 18,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.add_circle_rounded, size: 20),
                    label: Text(
                        loading ? _tr('cm_adding') : _tr('cm_add_btn'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CMColors.blue,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))))),
              ]),
          );
        }),
      ),
    );
  }

  // ── تعديل حاوية ───────────────────────────────────────────
  void _showEditSheet(ContainerModel container) {
    String status = container.status;
    String type   = container.containerType;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        final c = CMColors(
            Provider.of<ThemeProvider>(ctx, listen: false).isDarkMode);

        Widget _selTile(String val, String label, Color color,
            bool selected, void Function() onTap) =>
          Expanded(child: Padding(
            padding: const EdgeInsets.only(right: 5),
            child: GestureDetector(
              onTap: onTap,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: selected
                      ? color.withOpacity(0.12)
                      : c.surface,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                      color: selected
                          ? color.withOpacity(0.4)
                          : c.border)),
                child: Center(child: Text(label,
                  style: TextStyle(
                    color: selected ? color : c.textSec,
                    fontSize: 11,
                    fontWeight:
                        selected ? FontWeight.w700 : FontWeight.w500)))))));

        return Container(
          decoration: BoxDecoration(
              color: c.card2,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24))),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _handle(c),
              Row(children: [
                Icon(Icons.inventory_2_rounded,
                    color: CMColors.blue, size: 20),
                const SizedBox(width: 10),
                Text(container.containerNo,
                    style: TextStyle(color: c.textPrim, fontSize: 16,
                        fontWeight: FontWeight.w800,
                        fontFamily: 'monospace')),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: CMColors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6)),
                  child: Text(container.size,
                      style: const TextStyle(
                          color: CMColors.blueLt,
                          fontSize: 11,
                          fontWeight: FontWeight.w700))),
              ]),
              const SizedBox(height: 20),

              _SectionLabel(_tr('status_label'), c),
              const SizedBox(height: 8),
              Row(children: [
                ('onboard',    _tr('cm_status_onboard'),  CMColors.green),
                ('in_transit', _tr('cm_status_transit'),  CMColors.amber),
                ('delivered',  _tr('cm_status_delivered'), CMColors.blue),
              ].map(((String, String, Color) t) =>
                _selTile(t.$1, t.$2, t.$3, status == t.$1,
                    () => setS(() => status = t.$1))).toList()),
              const SizedBox(height: 14),

              _SectionLabel(_tr('cm_type_label'), c),
              const SizedBox(height: 8),
              Row(children: [
                ('dry',      _tr('cm_type_dry'),   c.textMid),
                ('reefer',   _tr('cm_type_reefer'), CMColors.cyan),
                ('open_top', _tr('cm_type_open'),   CMColors.purple),
              ].map(((String, String, Color) t) =>
                _selTile(t.$1, t.$2, t.$3, type == t.$1,
                    () => setS(() => type = t.$1))).toList()),
              const SizedBox(height: 20),

              SizedBox(width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    final res = await ContainerService.updateContainer(
                        id: container.id,
                        status: status,
                        containerType: type);
                    if (!mounted) return;
                    Navigator.pop(ctx);
                    _snack(
                      res.ok ? _tr('saved_ok')
                          : _trFmt('error_msg', {'error': res.error ?? ''}),
                      res.ok ? CMColors.green : CMColors.red);
                    if (res.ok) _load();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CMColors.blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                  child: Text(_tr('save_changes'),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15)))),
            ]),
        );
      }),
    );
  }

  // ── حذف ───────────────────────────────────────────────────
  Future<void> _delete(ContainerModel container) async {
    final c  = _c;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: c.card2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(_tr('cm_delete_title'),
            style: TextStyle(color: c.textPrim,
                fontSize: 16, fontWeight: FontWeight.w700)),
        content: Text(
          _trFmt('cm_delete_msg', {'no': container.containerNo}),
          style: TextStyle(color: c.textMid, fontSize: 13)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_tr('cancel'),
                style: TextStyle(color: c.textSec))),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: CMColors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8))),
            child: Text(_tr('cm_delete_btn'),
                style: const TextStyle(fontWeight: FontWeight.w700))),
        ],
      ),
    );
    if (ok != true) return;
    final res = await ContainerService.softDelete(container.id);
    _snack(
      res.ok ? _tr('cm_deleted_ok')
          : _trFmt('error_msg', {'error': res.error ?? ''}),
      res.ok ? CMColors.amber : CMColors.red);
    if (res.ok) _load();
  }

  // ── Snack ─────────────────────────────────────────────────
  void _snack(String msg, Color color) {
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

  // ── Loading / Error widgets ───────────────────────────────
  Widget _loadingWidget() {
    final c = _c;
    return Center(child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const CircularProgressIndicator(
            color: CMColors.blue, strokeWidth: 2),
        const SizedBox(height: 14),
        Text(_tr('cm_loading'),
            style: TextStyle(color: c.textSec, fontSize: 13)),
      ]));
  }

  Widget _errorWidget() {
    final c = _c;
    return Center(child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.cloud_off_rounded, color: CMColors.red, size: 48),
        const SizedBox(height: 12),
        Text(_tr('cm_load_error'),
            style: TextStyle(color: c.textPrim, fontSize: 15)),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: _load,
          icon: const Icon(Icons.refresh_rounded),
          label: Text(_tr('cm_retry')),
          style: ElevatedButton.styleFrom(
            backgroundColor: CMColors.blue, foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10)))),
      ]));
  }

  // ── Shared helpers ────────────────────────────────────────
  Widget _handle(CMColors c) => Center(child: Container(
    width: 40, height: 4,
    margin: const EdgeInsets.only(bottom: 18),
    decoration: BoxDecoration(
        color: c.border2, borderRadius: BorderRadius.circular(2))));
}

// ============================================================
//  CONTAINER CARD
// ============================================================
class _ContainerCard extends StatelessWidget {
  final ContainerModel container;
  final VoidCallback   onEdit;
  final VoidCallback   onDelete;

  const _ContainerCard({
    required this.container,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final c   = CMColors(context.watch<ThemeProvider>().isDarkMode);
    final con = container;

    final statusLabel = context.tr(con.statusKey);
    final typeLabel   = context.tr(con.typeKey);

    return Container(
      decoration: BoxDecoration(
        color: con.isDeleted
            ? c.surface.withOpacity(0.5)
            : c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: con.isDeleted
              ? c.border.withOpacity(0.4)
              : c.border)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          // أيقونة الحجم
          Container(
            width: 48, height: 48,
            decoration: BoxDecoration(
              color: con.statusColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                  color: con.statusColor.withOpacity(0.2))),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.inventory_2_rounded,
                    color: con.statusColor, size: 18),
                Text(con.size,
                    style: TextStyle(
                        color: con.statusColor,
                        fontSize: 8,
                        fontWeight: FontWeight.w700)),
              ])),
          const SizedBox(width: 12),

          // التفاصيل
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Flexible(child: Text(con.containerNo,
                    style: TextStyle(
                      color: con.isDeleted ? c.textSec : c.textPrim,
                      fontSize: 14, fontWeight: FontWeight.w800,
                      fontFamily: 'monospace',
                      decoration: con.isDeleted
                          ? TextDecoration.lineThrough : null))),
                const SizedBox(width: 6),
                _Badge(statusLabel, con.statusColor),
              ]),
              const SizedBox(height: 4),
              Row(children: [
                _Badge(typeLabel, con.typeColor, small: true),
                if (con.yardSlot != null) ...[
                  const SizedBox(width: 5),
                  Icon(Icons.location_on_outlined,
                      color: c.textSec, size: 11),
                  const SizedBox(width: 2),
                  Flexible(child: Text(con.yardSlot!,
                      style: TextStyle(color: c.textSec, fontSize: 10),
                      overflow: TextOverflow.ellipsis)),
                ],
              ]),
              if (con.agentName != null) ...[
                const SizedBox(height: 2),
                Row(children: [
                  Icon(Icons.business_outlined,
                      color: c.textSec, size: 11),
                  const SizedBox(width: 3),
                  Text(con.agentName!,
                      style: TextStyle(color: c.textSec, fontSize: 10)),
                ]),
              ],
            ])),

          // أزرار التعديل/الحذف
          if (!con.isDeleted)
            Column(children: [
              GestureDetector(
                onTap: onEdit,
                child: Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    color: CMColors.blue.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(9)),
                  child: const Icon(Icons.edit_rounded,
                      color: CMColors.blue, size: 15))),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: onDelete,
                child: Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    color: CMColors.red.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(9)),
                  child: const Icon(Icons.delete_outline_rounded,
                      color: CMColors.red, size: 15))),
            ]),
        ]),
      ),
    );
  }
}

// ============================================================
//  IMPORT DIALOGS
// ============================================================

class _ImportProgressDialog extends StatefulWidget {
  final Uint8List bytes;
  final String Function(String, Map<String, String>) trFmt;

  const _ImportProgressDialog({
    required this.bytes,
    required this.trFmt,
  });

  @override
  State<_ImportProgressDialog> createState() => _ImportProgressDialogState();
}

class _ImportProgressDialogState extends State<_ImportProgressDialog> {
  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final result = await ContainerService.importFromExcel(
      widget.bytes, // ✅ بدل filePath
      trFmt: widget.trFmt,
    );

    if (!mounted) return;

    Navigator.of(context).pop(result); // ✅
  }

  @override
  Widget build(BuildContext context) {
    final c = CMColors(context.watch<ThemeProvider>().isDarkMode);
    return Dialog(
      backgroundColor: c.card2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(
              color: CMColors.green, strokeWidth: 3),
          const SizedBox(height: 20),
          Text(context.tr('cm_import_progress'),
              style: TextStyle(color: c.textPrim,
                  fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(context.tr('cm_import_wait'),
              style: TextStyle(color: c.textSec, fontSize: 12)),
        ]),
      ),
    );
  }
}

class _ImportResultDialog extends StatelessWidget {
  final ImportResult result;
  const _ImportResultDialog({required this.result});

  @override
  Widget build(BuildContext context) {
    final c = CMColors(context.watch<ThemeProvider>().isDarkMode);
    return Dialog(
      backgroundColor: c.card2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(
            result.imported > 0
                ? Icons.check_circle_rounded
                : Icons.warning_rounded,
            color: result.imported > 0 ? CMColors.green : CMColors.amber,
            size: 52),
          const SizedBox(height: 16),
          Text(
            result.imported > 0
                ? context.tr('cm_import_done')
                : context.tr('cm_import_ended'),
            style: TextStyle(color: c.textPrim,
                fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),

          Row(children: [
            _ResultTile('${result.imported}',
                context.tr('cm_import_ok_label'), CMColors.green),
            _ResultTile('${result.skipped}',
                context.tr('cm_import_dup_label'), CMColors.amber),
            _ResultTile('${result.errors}',
                context.tr('cm_import_err_label'), CMColors.red),
          ]),

          if (result.errorMessages.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              constraints: const BoxConstraints(maxHeight: 120),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: CMColors.red.withOpacity(0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: CMColors.red.withOpacity(0.2))),
              child: ListView(children: result.errorMessages
                  .take(10)
                  .map((e) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text('• $e',
                        style: const TextStyle(
                            color: CMColors.red, fontSize: 11))))
                  .toList())),
          ],

          const SizedBox(height: 20),
          SizedBox(width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: CMColors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12))),
              child: Text(context.tr('cm_import_close'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15)))),
        ]),
      ),
    );
  }
}

// ============================================================
//  SMALL WIDGETS
// ============================================================

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color  color;
  final bool   selected;

  const _StatTile({
    required this.label,
    required this.value,
    required this.color,
    required this.selected,
  });

  @override
  Widget build(BuildContext context) {
    final c = CMColors(context.watch<ThemeProvider>().isDarkMode);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.only(right: 7),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: selected
            ? color.withOpacity(0.14)
            : color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
            color: selected
                ? color.withOpacity(0.45)
                : color.withOpacity(0.2))),
      child: Column(children: [
        Text(value, style: TextStyle(
            color: color, fontSize: 20, fontWeight: FontWeight.w900)),
        Text(label, style: TextStyle(color: c.textSec, fontSize: 9)),
      ]));
  }
}

class _FilterChip extends StatelessWidget {
  final String     label;
  final Color      color;
  final bool       selected;
  final VoidCallback onTap;

  const _FilterChip(this.label, this.color, this.selected, this.onTap);

  @override
  Widget build(BuildContext context) {
    final c = CMColors(context.watch<ThemeProvider>().isDarkMode);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.15) : c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? color.withOpacity(0.5) : c.border)),
        child: Text(label, style: TextStyle(
            color: selected ? color : c.textSec,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500))));
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color  color;
  final bool   small;
  const _Badge(this.label, this.color, {this.small = false});

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
        horizontal: small ? 6 : 8, vertical: small ? 2 : 3),
    decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(5)),
    child: Text(label, style: TextStyle(
        color: color,
        fontSize: small ? 9 : 10,
        fontWeight: FontWeight.w700)));
}

class _ResultTile extends StatelessWidget {
  final String value;
  final String label;
  final Color  color;
  const _ResultTile(this.value, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    final c = CMColors(context.watch<ThemeProvider>().isDarkMode);
    return Expanded(child: Column(children: [
      Text(value, style: TextStyle(
          color: color, fontSize: 24, fontWeight: FontWeight.w900)),
      Text(label, style: TextStyle(color: c.textSec, fontSize: 11)),
    ]));
  }
}

class _InputField extends StatelessWidget {
  final String                label;
  final TextEditingController ctrl;
  final IconData              icon;
  final Color                 color;
  final String?               hint;
  final TextInputType?        inputType;
  final TextCapitalization    caps;

  const _InputField(this.label, this.ctrl, this.icon, this.color, {
    this.hint, this.inputType,
    this.caps = TextCapitalization.none});

  @override
  Widget build(BuildContext context) {
    final c = CMColors(context.watch<ThemeProvider>().isDarkMode);
    return Container(
      decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border)),
      child: TextField(
        controller: ctrl,
        keyboardType: inputType,
        textCapitalization: caps,
        style: TextStyle(color: c.textPrim, fontSize: 14),
        decoration: InputDecoration(
          labelText:  label,
          labelStyle: TextStyle(color: c.textSec, fontSize: 12),
          hintText:   hint,
          hintStyle:  TextStyle(color: c.textSec, fontSize: 12),
          prefixIcon: Icon(icon, color: color, size: 18),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 14))));
  }
}

class _SectionLabel extends StatelessWidget {
  final String    text;
  final CMColors  c;
  const _SectionLabel(this.text, this.c);

  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(color: c.textMid, fontSize: 12));
}
