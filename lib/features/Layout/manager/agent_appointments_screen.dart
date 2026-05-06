// ============================================================
//  agent_appointments_screen.dart
//  Smart Port — شاشة إدارة المواعيد الكاملة للوكيل
//  ✅ بحث + فلتر متقدم + فرز
//  ✅ إعادة طباعة Bon لأي موعد مؤكد/مكتمل
//  ✅ تفاصيل كاملة في Bottom Sheet
//  ✅ Dark/Light + RTL/LTR + Responsive
// ============================================================

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/themeprovider.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/services/bon_pdf_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../shared/responsive/responsive.dart';
import 'agent_dashboard_screen.dart';

// re-use from agent_dashboard_screen.dart

final _sb = Supabase.instance.client;

// ============================================================
//  SORT OPTIONS
// ============================================================
enum _SortBy { newest, oldest, driverName, containerNo, status }

extension _SortByLabel on _SortBy {
  String label(BuildContext ctx) {
    switch (this) {
      case _SortBy.newest:       return ctx.tr('sort_newest');
      case _SortBy.oldest:       return ctx.tr('sort_oldest');
      case _SortBy.driverName:   return ctx.tr('sort_driver');
      case _SortBy.containerNo:  return ctx.tr('sort_container');
      case _SortBy.status:       return ctx.tr('sort_status');
    }
  }
}

// ============================================================
//  STATUS HELPER
// ============================================================
class _StatusCfg {
  final Color    color;
  final IconData icon;
  final String   label;
  const _StatusCfg(this.color, this.icon, this.label);
}

_StatusCfg _statusCfg(BuildContext ctx, String s) {
  switch (s) {
    case 'confirmed':
      return _StatusCfg(AppTheme.success,  Icons.check_circle_rounded,      ctx.tr('status_confirmed'));
    case 'pending':
      return _StatusCfg(AppTheme.warning,  Icons.hourglass_empty_rounded,   ctx.tr('status_pending'));
    case 'completed':
      return _StatusCfg(AppTheme.accent,   Icons.local_shipping_rounded,    ctx.tr('status_completed'));
    case 'no_response':
      return _StatusCfg(AppTheme.danger,   Icons.notifications_off_rounded, ctx.tr('status_no_response'));
    case 'cancelled':
      return _StatusCfg(const Color(0xFF6B7280), Icons.block_rounded,       ctx.tr('status_cancelled'));
    default:
      return _StatusCfg(AppTheme.danger,   Icons.cancel_rounded,            ctx.tr('status_rejected'));
  }
}

// ============================================================
//  SCREEN
// ============================================================
class AgentAppointmentsScreen extends StatefulWidget {
  const AgentAppointmentsScreen({super.key});

  @override
  State<AgentAppointmentsScreen> createState() =>
      _AgentAppointmentsScreenState();
}

class _AgentAppointmentsScreenState extends State<AgentAppointmentsScreen>
    with TickerProviderStateMixin {

  // ── Data ──────────────────────────────────────────────────
  List<AppointmentModel> _all      = [];
  bool  _loading  = true;
  bool  _hasError = false;

  // ── Filters ───────────────────────────────────────────────
  final _searchCtrl = TextEditingController();
  String?  _filterStatus;       // null = all
  DateTime _filterDate = DateTime.now();
  _SortBy  _sortBy     = _SortBy.newest;
  bool     _showSearch = false;

  // ── Realtime ──────────────────────────────────────────────
  RealtimeChannel? _channel;
  Timer?           _debounce;

  // ── Animations ────────────────────────────────────────────
  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;
  late final AnimationController _slideCtrl;
  late final Animation<Offset>   _slideAnim;

  // ── Stats (computed) ─────────────────────────────────────
  Map<String, int> get _stats {
    final m = <String, int>{};
    for (final a in _all) m[a.status] = (m[a.status] ?? 0) + 1;
    return m;
  }

  // ── Filtered & Sorted ─────────────────────────────────────
  List<AppointmentModel> get _filtered {
    var list = _all.where((a) {
      // فلتر الحالة
      if (_filterStatus != null && _filterStatus != 'all') {
        if (a.status != _filterStatus) return false;
      }
      // فلتر البحث
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q.isNotEmpty) {
        return a.driverName.toLowerCase().contains(q)  ||
               a.containerNo.toLowerCase().contains(q) ||
               a.driverPhone.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    // فرز
    switch (_sortBy) {
      case _SortBy.newest:
        list.sort((a, b) => b.assignedAt.compareTo(a.assignedAt));
        break;
      case _SortBy.oldest:
        list.sort((a, b) => a.assignedAt.compareTo(b.assignedAt));
        break;
      case _SortBy.driverName:
        list.sort((a, b) => a.driverName.compareTo(b.driverName));
        break;
      case _SortBy.containerNo:
        list.sort((a, b) => a.containerNo.compareTo(b.containerNo));
        break;
      case _SortBy.status:
        const order = ['confirmed','pending','completed','no_response','rejected','cancelled'];
        list.sort((a, b) =>
            order.indexOf(a.status).compareTo(order.indexOf(b.status)));
        break;
    }
    return list;
  }

  // ── Init ──────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();

    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500));
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);

    _slideCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _slideAnim = Tween<Offset>(
        begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(CurvedAnimation(parent: _slideCtrl, curve: Curves.easeOut));

    _searchCtrl.addListener(() => setState(() {}));

    _loadData();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _slideCtrl.dispose();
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
      final data = await AgentService.fetchAppointmentsid(
        statusFilter: _filterStatus,
        date: _filterDate,
      );
      if (!mounted) return;
      setState(() { _all = data; _loading = false; });
      _fadeCtrl.forward();
      _slideCtrl.forward(from: 0);
    } catch (_) {
      if (mounted) setState(() { _loading = false; _hasError = true; });
    }
  }

  void _subscribeRealtime() {
    _channel = AgentService.listenToAppointments(() {
      if (!mounted) return;
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 1), _loadData);
    });
  }

  // ── Date Picker ───────────────────────────────────────────
  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _filterDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.dark(
            primary: AppTheme.accent,
            surface: AppTheme.surface(context.isDark),
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() => _filterDate = picked);
      _loadData();
    }
  }

  // ── Bon Sheet ─────────────────────────────────────────────
  void _openBonSheet(AppointmentModel appt) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _BonSheetFull(appt: appt),
    );
  }

  // ── Detail Sheet ──────────────────────────────────────────
  void _openDetailSheet(AppointmentModel appt) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _DetailSheet(
        appt: appt,
        onPrintBon: () {
          Navigator.pop(context);
          _openBonSheet(appt);
        },
      ),
    );
  }

  // ── Sort Sheet ────────────────────────────────────────────
  void _openSortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _SortSheet(
        current: _sortBy,
        onSelected: (s) {
          setState(() => _sortBy = s);
          Navigator.pop(context);
        },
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

    return Directionality(
      textDirection: context.watch<LocaleProvider>().locale.languageCode == 'ar'
          ? TextDirection.rtl
          : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: context.bgC,
        body: SafeArea(
          child: Column(children: [
            _buildHeader(),
            _buildStatsBar(),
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
    final date = _filterDate;
    final isToday = date.day == DateTime.now().day &&
        date.month == DateTime.now().month &&
        date.year == DateTime.now().year;
    final dateLabel = isToday
        ? context.tr('today')
        : '${date.day}/${date.month}/${date.year}';

    return Container(
      padding: EdgeInsets.fromLTRB(context.hPad, 14, 12, 12),
      decoration: BoxDecoration(
        color: context.cardC,
        border: Border(bottom: BorderSide(color: context.divC)),
      ),
      child: Row(children: [
        // زر الرجوع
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

        // العنوان
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('appt_management'),
                style: TextStyle(
                    color: context.textP,
                    fontSize: 18,
                    fontWeight: FontWeight.w800)),
            GestureDetector(
              onTap: _pickDate,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.calendar_today_rounded,
                    color: AppTheme.accent, size: 12),
                const SizedBox(width: 4),
                Text(dateLabel,
                    style: const TextStyle(
                        color: AppTheme.accent, fontSize: 12)),
                const SizedBox(width: 2),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    color: AppTheme.accent, size: 14),
              ]),
            ),
          ],
        )),

        // أزرار الأدوات
        Row(mainAxisSize: MainAxisSize.min, children: [
          // بحث
          _HeaderBtn(
            icon: _showSearch ? Icons.search_off_rounded : Icons.search_rounded,
            color: _showSearch ? AppTheme.accent : context.textS,
            onTap: () => setState(() => _showSearch = !_showSearch),
          ),
          const SizedBox(width: 6),
          // فرز
          _HeaderBtn(
            icon: Icons.sort_rounded,
            color: context.textS,
            onTap: _openSortSheet,
          ),
          const SizedBox(width: 6),
          // تحديث
          _HeaderBtn(
            icon: Icons.refresh_rounded,
            color: context.textS,
            onTap: _loadData,
          ),
        ]),
      ]),
    );
  }

  // ── Stats Bar ─────────────────────────────────────────────
  Widget _buildStatsBar() {
    final s = _stats;
    final items = [
      ('الكل',       _all.length,                  AppTheme.accent),
      ('مؤكد',       s['confirmed']   ?? 0,         AppTheme.success),
      ('انتظار',     s['pending']     ?? 0,         AppTheme.warning),
      ('مكتمل',      s['completed']   ?? 0,         const Color(0xFF3B82F6)),
      ('مرفوض',      s['rejected']    ?? 0,         AppTheme.danger),
      ('لا استجابة', s['no_response'] ?? 0,         const Color(0xFF8B5CF6)),
    ];

    return Container(
      height: 64,
      color: context.cardC,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(
            horizontal: context.hPad, vertical: 10),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (label, count, color) = items[i];
          return GestureDetector(
            onTap: () {
              setState(() =>
                _filterStatus = i == 0 ? null : items[i].$1 == 'مؤكد'
                    ? 'confirmed' : items[i].$1 == 'انتظار'
                    ? 'pending' : items[i].$1 == 'مكتمل'
                    ? 'completed' : items[i].$1 == 'مرفوض'
                    ? 'rejected' : 'no_response');
              _loadData();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withOpacity(0.25)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('$count',
                    style: TextStyle(
                        color: color,
                        fontSize: 15,
                        fontWeight: FontWeight.w800)),
                const SizedBox(width: 5),
                Text(label,
                    style: TextStyle(
                        color: color.withOpacity(0.8), fontSize: 11)),
              ]),
            ),
          );
        },
      ),
    );
  }

  // ── Filter Row ────────────────────────────────────────────
  Widget _buildFilterRow() {
    final statuses = [
      (null,          'filter_all'),
      ('pending',     'filter_pending'),
      ('confirmed',   'filter_confirmed'),
      ('completed',   'filter_completed'),
      ('no_response', 'filter_no_response'),
      ('rejected',    'filter_rejected'),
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
        itemCount: statuses.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, i) {
          final (val, key) = statuses[i];
          final selected = _filterStatus == val;
          final cfg = val != null ? _statusCfg(context, val) : null;
          final color = cfg?.color ?? AppTheme.accent;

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
                color: selected
                    ? color.withOpacity(0.15)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                    color: selected ? color : context.divC,
                    width: selected ? 1.5 : 1),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (cfg != null) ...[
                  Icon(cfg.icon,
                      color: selected ? color : context.textS,
                      size: 11),
                  const SizedBox(width: 4),
                ],
                Text(context.tr(key),
                    style: TextStyle(
                        color: selected ? color : context.textS,
                        fontSize: 12,
                        fontWeight: selected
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
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      color: context.navyLightC,
      padding: EdgeInsets.fromLTRB(context.hPad, 0, context.hPad, 10),
      child: TextField(
        controller: _searchCtrl,
        autofocus: true,
        style: TextStyle(color: context.textP, fontSize: 14),
        decoration: InputDecoration(
          hintText: context.tr('search_hint_appt'),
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
                  },
                )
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
    if (_loading) return _buildLoading();
    if (_hasError) return _buildError();
    if (_filtered.isEmpty) return _buildEmpty();
    return _buildList();
  }

  Widget _buildLoading() => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const CircularProgressIndicator(
          color: AppTheme.accent, strokeWidth: 2),
      const SizedBox(height: 14),
      Text(context.tr('loading_data'),
          style: TextStyle(color: context.textS, fontSize: 13)),
    ]),
  );

  Widget _buildError() => Center(
    child: Padding(
      padding: EdgeInsets.all(context.hPad),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.cloud_off_rounded,
            color: AppTheme.danger, size: 52),
        const SizedBox(height: 14),
        Text(context.tr('supabase_error'),
            style: TextStyle(
                color: context.textP, fontSize: 15,
                fontWeight: FontWeight.w600),
            textAlign: TextAlign.center),
        const SizedBox(height: 20),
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
    ),
  );

  Widget _buildEmpty() => Center(
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.event_busy_rounded,
          color: context.textS.withOpacity(0.3), size: 64),
      const SizedBox(height: 14),
      Text(context.tr('no_appointments'),
          style: TextStyle(
              color: context.textS, fontSize: 15,
              fontWeight: FontWeight.w600)),
      const SizedBox(height: 6),
      if (_searchCtrl.text.isNotEmpty || _filterStatus != null)
        TextButton(
          onPressed: () {
            setState(() {
              _filterStatus = null;
              _searchCtrl.clear();
            });
            _loadData();
          },
          child: Text(context.tr('clear_filters'),
              style: const TextStyle(color: AppTheme.accent)),
        ),
    ]),
  );

  Widget _buildList() {
    final list = _filtered;
    return RefreshIndicator(
      color: AppTheme.accent,
      backgroundColor: context.cardC,
      onRefresh: _loadData,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: Responsive.isDesktop(context)
              ? _buildGrid(list)
              : _buildListView(list),
        ),
      ),
    );
  }

  Widget _buildGrid(List<AppointmentModel> list) {
    return GridView.builder(
      padding: EdgeInsets.fromLTRB(
          context.hPad, 12, context.hPad, 80),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.3,
      ),
      itemCount: list.length,
      itemBuilder: (_, i) => _ApptCard(
        appt:        list[i],
        onTap:       () => _openDetailSheet(list[i]),
        onPrintBon:  () => _openBonSheet(list[i]),
      ),
    );
  }

  Widget _buildListView(List<AppointmentModel> list) {
    return ListView.separated(
      padding: EdgeInsets.fromLTRB(
          context.hPad, 12, context.hPad, 80),
      itemCount: list.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _ApptCard(
        appt:       list[i],
        onTap:      () => _openDetailSheet(list[i]),
        onPrintBon: () => _openBonSheet(list[i]),
      ),
    );
  }
}

// ============================================================
//  APPOINTMENT CARD
// ============================================================
class _ApptCard extends StatelessWidget {
  final AppointmentModel appt;
  final VoidCallback     onTap;
  final VoidCallback     onPrintBon;

  const _ApptCard({
    required this.appt,
    required this.onTap,
    required this.onPrintBon,
  });

  bool get _canPrintBon =>
      appt.status == 'confirmed' || appt.status == 'completed';

  @override
  Widget build(BuildContext context) {
    final cfg     = _statusCfg(context, appt.status);
    final scoreC  = appt.driverScore >= 85
        ? AppTheme.success
        : appt.driverScore >= 65
            ? AppTheme.warning
            : AppTheme.danger;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: context.cardC,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: _canPrintBon
                  ? cfg.color.withOpacity(0.3)
                  : context.divC),
          boxShadow: context.isDark
              ? null
              : [BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 12, offset: const Offset(0, 3))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header ──────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: cfg.color.withOpacity(0.07),
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(16)),
                border: Border(
                    bottom: BorderSide(
                        color: cfg.color.withOpacity(0.15))),
              ),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: cfg.color.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(cfg.icon, color: cfg.color, size: 13),
                ),
                const SizedBox(width: 7),
                Text(cfg.label,
                    style: TextStyle(
                        color: cfg.color,
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
                const Spacer(),
                // ID مختصر
                Text(
                  '#${appt.id.substring(0, 6).toUpperCase()}',
                  style: TextStyle(
                      color: context.textS, fontSize: 10,
                      fontFamily: 'monospace'),
                ),
              ]),
            ),

            // ── Body ────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // السائق
                  Row(children: [
                    Container(
                      width: 38, height: 38,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          cfg.color.withOpacity(0.25),
                          cfg.color.withOpacity(0.08),
                        ]),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Center(
                        child: Text(
                          appt.driverName.isNotEmpty
                              ? appt.driverName[0]
                              : '?',
                          style: TextStyle(
                              color: cfg.color,
                              fontSize: 14,
                              fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(appt.driverName,
                              style: TextStyle(
                                  color: context.textP,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis),
                          Text(appt.driverPhone,
                              style: TextStyle(
                                  color: context.textS, fontSize: 11)),
                        ],
                      ),
                    ),
                    // Score
                    Column(children: [
                      Text('${appt.driverScore.toInt()}',
                          style: TextStyle(
                              color: scoreC,
                              fontSize: 17,
                              fontWeight: FontWeight.w800)),
                      Text('score',
                          style: TextStyle(
                              color: scoreC.withOpacity(0.7),
                              fontSize: 9)),
                    ]),
                  ]),

                  const SizedBox(height: 10),

                  // الحاوية
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: context.surfaceC,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(children: [
                      Icon(Icons.inventory_2_outlined,
                          color: context.textS, size: 14),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(appt.containerNo,
                            style: TextStyle(
                                color: context.textP,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'monospace')),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppTheme.accent.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(appt.containerSize,
                            style: const TextStyle(
                                color: AppTheme.accent,
                                fontSize: 10,
                                fontWeight: FontWeight.w700)),
                      ),
                    ]),
                  ),

                  const SizedBox(height: 8),

                  // الوقت
                  Row(children: [
                    Icon(Icons.access_time_rounded,
                        color: context.textS, size: 12),
                    const SizedBox(width: 4),
                    Text(_fmtTime(appt.assignedAt),
                        style: TextStyle(
                            color: context.textS, fontSize: 11)),
                    const Spacer(),
                    // مؤشر Bon قابل للطباعة
                    if (_canPrintBon)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: cfg.color.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                          Icon(Icons.print_rounded,
                              color: cfg.color, size: 10),
                          const SizedBox(width: 3),
                          Text('Bon',
                              style: TextStyle(
                                  color: cfg.color,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700)),
                        ]),
                      ),
                  ]),
                ],
              ),
            ),

            // ── Action Buttons ───────────────────────────
            if (_canPrintBon)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: Row(children: [
                  // تفاصيل
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onTap,
                      icon: const Icon(Icons.info_outline_rounded,
                          size: 14),
                      label: Text(context.tr('details'),
                          style: const TextStyle(fontSize: 12)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.textS,
                        side: BorderSide(color: context.divC),
                        padding: const EdgeInsets.symmetric(
                            vertical: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // طباعة Bon
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: onPrintBon,
                      icon: const Icon(Icons.print_rounded, size: 15),
                      label: Text(context.tr('print_bon'),
                          style: const TextStyle(fontSize: 12)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: cfg.color,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            vertical: 8),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        elevation: 0,
                        textStyle: const TextStyle(
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ]),
              ),

            // Countdown للمواعيد المعلقة
            if (appt.status == 'pending')
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                child: _MiniCountdown(deadline: appt.confirmDeadline),
              ),
          ],
        ),
      ),
    );
  }

  String _fmtTime(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '$h:$m — ${t.day}/${t.month}/${t.year}';
  }
}

// ============================================================
//  DETAIL BOTTOM SHEET
// ============================================================
class _DetailSheet extends StatelessWidget {
  final AppointmentModel appt;
  final VoidCallback     onPrintBon;

  const _DetailSheet({required this.appt, required this.onPrintBon});

  bool get _canPrint =>
      appt.status == 'confirmed' || appt.status == 'completed';

  @override
  Widget build(BuildContext context) {
    final cfg    = _statusCfg(context, appt.status);
    final scoreC = appt.driverScore >= 85
        ? AppTheme.success
        : appt.driverScore >= 65 ? AppTheme.warning : AppTheme.danger;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      maxChildSize: 0.92,
      minChildSize: 0.4,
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
            padding: EdgeInsets.fromLTRB(context.hPad, 0, context.hPad, 12),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                    color: cfg.color.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10)),
                child: Icon(cfg.icon, color: cfg.color, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.tr('appt_details'),
                      style: TextStyle(
                          color: context.textP, fontSize: 16,
                          fontWeight: FontWeight.w800)),
                  Text(cfg.label,
                      style: TextStyle(
                          color: cfg.color, fontSize: 12)),
                ],
              )),
              // ID
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: context.cardC,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: context.divC),
                ),
                child: Text(
                  '#${appt.id.substring(0, 8).toUpperCase()}',
                  style: TextStyle(
                      color: context.textS,
                      fontSize: 11,
                      fontFamily: 'monospace'),
                ),
              ),
            ]),
          ),
          Divider(height: 1, color: context.divC),

          // Content
          Expanded(
            child: ListView(
              controller: ctrl,
              padding: EdgeInsets.all(context.hPad),
              children: [
                // ── بيانات السائق ────────────────────────
                _SectionCard(
                  title: context.tr('driver_info'),
                  icon: Icons.person_rounded,
                  color: cfg.color,
                  child: Column(children: [
                    _DetailRow(
                        label: context.tr('driver_name'),
                        value: appt.driverName,
                        icon: Icons.badge_rounded),
                    _DetailRow(
                        label: context.tr('driver_phone'),
                        value: appt.driverPhone,
                        icon: Icons.phone_rounded),
                    _DetailRow(
                        label: context.tr('driver_score'),
                        value: '${appt.driverScore.toInt()} / 100',
                        icon: Icons.star_rounded,
                        valueColor: scoreC),
                  ]),
                ),
                const SizedBox(height: 12),

                // ── بيانات الحاوية ───────────────────────
                _SectionCard(
                  title: context.tr('container_info'),
                  icon: Icons.inventory_2_rounded,
                  color: AppTheme.accent,
                  child: Column(children: [
                    _DetailRow(
                        label: context.tr('container_no'),
                        value: appt.containerNo,
                        icon: Icons.qr_code_rounded,
                        mono: true),
                    _DetailRow(
                        label: context.tr('container_size'),
                        value: appt.containerSize,
                        icon: Icons.straighten_rounded),
          
                  ]),
                ),
                const SizedBox(height: 12),

                // ── بيانات الموعد ────────────────────────
                _SectionCard(
                  title: context.tr('appt_info'),
                  icon: Icons.event_rounded,
                  color: AppTheme.warning,
                  child: Column(children: [
                    _DetailRow(
                        label: context.tr('assign_time'),
                        value: _fmtFull(appt.assignedAt),
                        icon: Icons.schedule_rounded),
                    _DetailRow(
                        label: context.tr('deadline'),
                        value: _fmtFull(appt.confirmDeadline),
                        icon: Icons.timer_rounded),
                    if (appt.qrToken.isNotEmpty)
                      _DetailRow(
                          label: 'QR Token',
                          value: appt.qrToken.substring(0, 12) + '...',
                          icon: Icons.qr_code_2_rounded,
                          mono: true),
                  ]),
                ),

                // ── QR Code ──────────────────────────────
                if (_canPrint && appt.qrToken.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _SectionCard(
                    title: 'QR Code',
                    icon: Icons.qr_code_rounded,
                    color: AppTheme.success,
                    child: Center(
                      child: Container(
                        width: 160, height: 160,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: QrImageView(
                          data: appt.qrToken,
                          version: QrVersions.auto,
                          size: 136,
                          backgroundColor: Colors.white,
                          errorCorrectionLevel: QrErrorCorrectLevel.H,
                        ),
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 20),

                // ── أزرار الطباعة ────────────────────────
                if (_canPrint) ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: onPrintBon,
                      icon: const Icon(Icons.print_rounded, size: 18),
                      label: Text(context.tr('print_bon'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: cfg.color,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                            vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ]),
      ),
    );
  }

  String _fmtFull(DateTime t) {
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    return '${t.day}/${t.month}/${t.year}  $h:$m';
  }
}

// ============================================================
//  BON SHEET — إعادة طباعة الـ Bon
// ============================================================
class _BonSheetFull extends StatefulWidget {
  final AppointmentModel appt;
  const _BonSheetFull({required this.appt});

  @override
  State<_BonSheetFull> createState() => _BonSheetFullState();
}

class _BonSheetFullState extends State<_BonSheetFull> {
  bool _loading = false;

  BonData _toBon({
    required String portName,
    required String agentLabel,
  }) =>
      BonData(
        id:            widget.appt.id,
        qrToken:       widget.appt.qrToken,
        driverName:    widget.appt.driverName,
        driverPhone:   widget.appt.driverPhone,
        driverScore:   widget.appt.driverScore,
        containerNo:   widget.appt.containerNo,
        containerSize: widget.appt.containerSize,
        status:        widget.appt.status,
        assignedAt:    widget.appt.assignedAt,
        agentEmail:    _sb.auth.currentUser?.email ?? 'agent',
        portName:      portName,
        agentLabel:    agentLabel,
      );

  Future<void> _act(Future<void> Function() fn) async {
    setState(() => _loading = true);
    try {
      await fn();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(context.tr('pdf_error')),
          backgroundColor: AppTheme.danger,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _preview() {
    final portName   = context.tr('port_name',listen: false);      // ✅ داخل build context
    final agentLabel = context.tr('agent_transit',listen: false);
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _BonPreviewPage(bonData: _toBon(agentLabel: agentLabel,portName:portName ), appt: widget.appt),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = _statusCfg(context, widget.appt.status);
    final isReprint = widget.appt.status == 'completed';

    return Container(
      decoration: BoxDecoration(
        color: context.navyLightC,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(context.hPad, 12, context.hPad, 40),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        // Handle
        Container(
          width: 40, height: 4,
          margin: const EdgeInsets.only(bottom: 20),
          decoration: BoxDecoration(
              color: context.divC,
              borderRadius: BorderRadius.circular(2)),
        ),

        // Header
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: cfg.color.withOpacity(0.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isReprint ? Icons.replay_rounded : Icons.print_rounded,
              color: cfg.color, size: 16),
          ),
          const SizedBox(width: 10),
          Text(
            isReprint
                ? context.tr('reprint_bon')
                : context.tr('bon_delivery'),
            style: TextStyle(
                color: context.textP,
                fontSize: 17,
                fontWeight: FontWeight.w800),
          ),
        ]),
        const SizedBox(height: 4),
        Text(
          widget.appt.driverName,
          style: TextStyle(color: context.textS, fontSize: 13),
        ),

        if (isReprint) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                  color: AppTheme.warning.withOpacity(0.3)),
            ),
            child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
              const Icon(Icons.info_outline_rounded,
                  color: AppTheme.warning, size: 14),
              const SizedBox(width: 6),
              Text(context.tr('reprint_note'),
                  style: const TextStyle(
                      color: AppTheme.warning, fontSize: 12)),
            ]),
          ),
        ],

        const SizedBox(height: 20),

        // QR
        Container(
          constraints: const BoxConstraints(maxWidth: 240),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 16, offset: const Offset(0, 4))],
          ),
          child: LayoutBuilder(
            builder: (_, c) => widget.appt.qrToken.isNotEmpty
                ? QrImageView(
                    data: widget.appt.qrToken,
                    version: QrVersions.auto,
                    size: c.maxWidth - 32,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.H,
                  )
                : SizedBox(
                    width: c.maxWidth - 32,
                    height: c.maxWidth - 32,
                    child: const Icon(Icons.qr_code_2_rounded,
                        size: 80, color: Colors.black26)),
          ),
        ),

        const SizedBox(height: 16),

        // معلومات الحاوية
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: context.cardC,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: context.divC),
          ),
          child: Row(children: [
            const Icon(Icons.inventory_2_outlined,
                color: AppTheme.accent, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text(widget.appt.containerNo,
                style: TextStyle(
                    color: context.textP,
                    fontWeight: FontWeight.w700,
                    fontSize: 14))),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: cfg.color.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(cfg.label,
                  style: TextStyle(
                      color: cfg.color,
                      fontSize: 11,
                      fontWeight: FontWeight.w700)),
            ),
          ]),
        ),

        const SizedBox(height: 16),

        // أزرار الإجراءات
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: CircularProgressIndicator(
                color: AppTheme.accent, strokeWidth: 2),
          )
        else
          Row(children: [
            // معاينة
            Expanded(child: _BonBtn(
              icon: Icons.visibility_rounded,
              label: context.tr('pdf_preview'),
              color: AppTheme.accent,
              onTap: _preview,
            )
            ),
            const SizedBox(width: 8),
            // طباعة
            Expanded(child: _BonBtn(
              icon: Icons.print_rounded,
              label: context.tr('pdf_print'),
              color: AppTheme.warning,
    onTap: () {
    final portName   = context.tr('port_name',listen: false);      // ✅ داخل build context
    final agentLabel = context.tr('agent_transit',listen: false);  // ✅ آمن هنا

    _act(() async {
    final data = _toBon(
    portName: portName,
    agentLabel: agentLabel,
    );

    await Printing.layoutPdf(
    onLayout: (_) async => await BonPdfService.generateBon(data),
    );
    });
    },
    ),
            ),
            const SizedBox(width: 8),
            // مشاركة
            Expanded(child: _BonBtn(
              icon: Icons.share_rounded,
              label: context.tr('pdf_share'),
              color: AppTheme.success,
              onTap: () => _act(() async {
                final portName   = context.tr('port_name',listen: false);      // ✅ داخل build context
                final agentLabel = context.tr('agent_transit',listen: false);
                BonPdfService.shareBon(_toBon(agentLabel: agentLabel,portName:portName )); }
            )),),
          ]),
      ]),
    );
  }
}

// ============================================================
//  BON PREVIEW PAGE
// ============================================================
class _BonPreviewPage extends StatelessWidget {
  final BonData          bonData;
  final AppointmentModel appt;

  const _BonPreviewPage({
    required this.bonData,
    required this.appt,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.bgC,
      appBar: AppBar(
        backgroundColor: context.cardC,
        elevation: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr('pdf_preview_title'),
              style: TextStyle(
                  color: context.textP,
                  fontSize: 15,
                  fontWeight: FontWeight.w700)),
          Text(appt.containerNo,
              style: TextStyle(color: context.textS, fontSize: 11)),
        ]),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.textS),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.print_rounded, color: AppTheme.accent),
            onPressed: () async {
              final b = await BonPdfService.previewBytes(bonData);
              await Printing.layoutPdf(onLayout: (_) => b);
            },
          ),
          IconButton(
            icon: const Icon(Icons.share_rounded, color: AppTheme.warning),
            onPressed: () => BonPdfService.shareBon(bonData),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: PdfPreview(
        build: (format) => BonPdfService.previewBytes(bonData),
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: false,
        allowSharing: false,
        pdfFileName: 'Bon_${appt.containerNo}.pdf',
        loadingWidget: const Center(
          child: CircularProgressIndicator(
              color: AppTheme.accent, strokeWidth: 2)),
        previewPageMargin: const EdgeInsets.all(16),
        scrollViewDecoration: BoxDecoration(
          color: context.isDark
              ? const Color(0xFF080F0F)
              : const Color(0xFFE8EFF8),
        ),
      ),
    );
  }
}

// ============================================================
//  SORT SHEET
// ============================================================
class _SortSheet extends StatelessWidget {
  final _SortBy current;
  final void Function(_SortBy) onSelected;

  const _SortSheet({required this.current, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.navyLightC,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 40, height: 4,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
              color: context.divC,
              borderRadius: BorderRadius.circular(2)),
        ),
        Text(context.tr('sort_by'),
            style: TextStyle(
                color: context.textP, fontSize: 15,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        ..._SortBy.values.map((s) {
          final sel = s == current;
          return GestureDetector(
            onTap: () => onSelected(s),
            child: Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(
                  horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: sel
                    ? AppTheme.accent.withOpacity(0.1)
                    : context.cardC,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: sel
                        ? AppTheme.accent.withOpacity(0.4)
                        : context.divC),
              ),
              child: Row(children: [
                Icon(
                  sel
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: sel ? AppTheme.accent : context.textS,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Text(s.label(context),
                    style: TextStyle(
                        color: sel ? AppTheme.accent : context.textP,
                        fontSize: 14,
                        fontWeight: sel
                            ? FontWeight.w600
                            : FontWeight.w400)),
                if (sel) ...[
                  const Spacer(),
                  const Icon(Icons.check_rounded,
                      color: AppTheme.accent, size: 16),
                ],
              ]),
            ),
          );
        }),
      ]),
    );
  }
}

// ============================================================
//  SMALL WIDGETS
// ============================================================

class _HeaderBtn extends StatelessWidget {
  final IconData     icon;
  final Color        color;
  final VoidCallback onTap;

  const _HeaderBtn({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: context.surfaceC,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: context.divC),
        ),
        child: Icon(icon, color: color, size: 18),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String   title;
  final IconData icon;
  final Color    color;
  final Widget   child;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.cardC,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.divC),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.07),
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(13)),
            border: Border(
                bottom: BorderSide(color: color.withOpacity(0.15))),
          ),
          child: Row(children: [
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 6),
            Text(title,
                style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
          ]),
        ),
        Padding(padding: const EdgeInsets.all(12), child: child),
      ]),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String  label;
  final String  value;
  final IconData icon;
  final bool    mono;
  final Color?  valueColor;

  const _DetailRow({
    required this.label,
    required this.value,
    required this.icon,
    this.mono = false,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Icon(icon, color: context.textS, size: 14),
        const SizedBox(width: 8),
        Text(label,
            style: TextStyle(color: context.textS, fontSize: 12)),
        const Spacer(),
        Flexible(
          child: Text(value,
              style: TextStyle(
                  color: valueColor ?? context.textP,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFamily: mono ? 'monospace' : null),
              textAlign: TextAlign.end,
              maxLines: 2),
        ),
      ]),
    );
  }
}

class _MiniCountdown extends StatefulWidget {
  final DateTime deadline;
  const _MiniCountdown({required this.deadline});

  @override
  State<_MiniCountdown> createState() => _MiniCountdownState();
}

class _MiniCountdownState extends State<_MiniCountdown> {
  late Duration _rem;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _update();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(_update);
    });
  }

  void _update() {
    _rem = widget.deadline.difference(DateTime.now());
    if (_rem.isNegative) _rem = Duration.zero;
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final expired = _rem.inSeconds == 0;
    final urgent  = _rem.inSeconds < 30 && !expired;
    final color   = expired ? AppTheme.danger
        : urgent  ? AppTheme.danger
        : AppTheme.warning;
    final mm = (_rem.inSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (_rem.inSeconds % 60).toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(children: [
        Icon(expired ? Icons.timer_off_rounded : Icons.timer_rounded,
            color: color, size: 13),
        const SizedBox(width: 6),
        Text(
          expired ? context.tr('deadline_expired') : '$mm:$ss',
          style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              fontFamily: 'monospace'),
        ),
        if (!expired) ...[
          const Spacer(),
          SizedBox(
            width: 50,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (_rem.inSeconds / 120).clamp(0, 1),
                backgroundColor: color.withOpacity(0.15),
                valueColor: AlwaysStoppedAnimation(color),
                minHeight: 3,
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

class _BonBtn extends StatelessWidget {
  final IconData     icon;
  final String       label;
  final Color        color;
  final VoidCallback onTap;

  const _BonBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(label,
              style: TextStyle(
                  color: color,
                  fontSize: 11,
                  fontWeight: FontWeight.w700)),
        ]),
      ),
    );
  }
}
