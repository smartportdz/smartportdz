// ============================================================
//  agent_dashboard_screen.dart — Smart Port v2.0.0
//  ✅ ThemeProvider  (Dark / Light)
//  ✅ Responsive     (Mobile / Tablet / Desktop)
//  ✅ i18n           (العربية / Français)
// ============================================================

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:math' as math;

import '../../../core/config/themeprovider.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/services/bon_pdf_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../shared/responsive/responsive.dart';

// ============================================================
//  COLOR CONSTANTS
// ============================================================
class AppTheme {
  // ── Accent (ثابتة في الوضعين) ────────────────────────────
// ── Accent Colors (Emerald System) ────────────────────────
  static const Color accent    = Color(0xFF10B981); // Emerald Primary
  static const Color accentAlt = Color(0xFF059669); // Emerald Deep
  static const Color success   = Color(0xFF34D399); // Emerald Light
  static const Color warning   = Color(0xFFF59E0B); // Amber
  static const Color danger    = Color(0xFFEF4444); // Red

// ── Dark palette (Deep Emerald Noir) ─────────────────────
  static const Color _navyD      = Color(0xFF080F0F); // bg الأساسي
  static const Color _navyLightD = Color(0xFF0D1A1A); // surface
  static const Color _surfaceD   = Color(0xFF112020); // card
  static const Color _cardD      = Color(0xFF152A2A); // elevated card
  static const Color _textPrimD  = Color(0xFFF0FDF4); // textPrim (أبيض مخضر)
  static const Color _textSecD   = Color(0xFF9CA3AF); // textMid
  static const Color _dividerD   = Color(0xFF1A3030); // border

// ── Light palette (Soft Mint / White) ────────────────────
  static const Color _bgL        = Color(0xFFF9FBFB); // خلفية فاتحة باردة
  static const Color _navyLightL = Color(0xFFF0F4F4); // درجات الرمادي المخضر
  static const Color _surfaceL   = Color(0xFFE8F0F0); // أسطح فاتحة
  static const Color _cardL      = Color(0xFFFFFFFF); // بطاقات بيضاء صريحة
  static const Color _textPrimL  = Color(0xFF080F0F); // نصوص داكنة جداً (من الهوية)
  static const Color _textSecL   = Color(0xFF6B7280); // textSec
  static const Color _dividerL   = Color(0xFFE5E7EB); // حدود فاتحة

  // ── Getters ───────────────────────────────────────────────
  static Color bg(bool d)        => d ? _navyD      : _bgL;
  static Color navyLight(bool d) => d ? _navyLightD : _navyLightL;
  static Color surface(bool d)   => d ? _surfaceD   : _surfaceL;
  static Color card(bool d)      => d ? _cardD      : _cardL;
  static Color textPrim(bool d)  => d ? _textPrimD  : _textPrimL;
  static Color textSec(bool d)   => d ? _textSecD   : _textSecL;
  static Color divider(bool d)   => d ? _dividerD   : _dividerL;
}

// ============================================================
//  CONTEXT EXTENSIONS
// ============================================================

/// ألوان + مساعدات Responsive مرتبطة بالسياق
extension AppContextX on BuildContext {
  // Theme
  bool get isDark    => watch<ThemeProvider>().isDarkMode;
  Color get bgC      => AppTheme.bg(isDark);
  Color get cardC    => AppTheme.card(isDark);
  Color get surfaceC => AppTheme.surface(isDark);
  Color get textP    => AppTheme.textPrim(isDark);
  Color get textS    => AppTheme.textSec(isDark);
  Color get divC     => AppTheme.divider(isDark);
  Color get navyLightC => AppTheme.navyLight(isDark);

  // Responsive padding
  double get hPad =>
      Responsive.isDesktop(this) ? 48 : Responsive.isTablet(this) ? 32 : 20;

  // Parametrized translation  ({n} placeholder)
  String trN(String key, int n) => tr(key).replaceAll('{n}', '$n');
}

// ============================================================
//  AGENT DASHBOARD SCREEN
// ============================================================
class AgentDashboardScreen extends StatefulWidget {
  const AgentDashboardScreen({super.key});

  @override
  State<AgentDashboardScreen> createState() => _AgentDashboardScreenState();
}

class _AgentDashboardScreenState extends State<AgentDashboardScreen>
    with TickerProviderStateMixin {

  // ── State ─────────────────────────────────────────────────
  List<AppointmentModel> _appointments = [];
  Map<String, int>       _slots        = {};
  bool   _loading   = true;
  bool   _hasError  = false;
  String? _filterStatus;

  // Realtime channels
  RealtimeChannel? _apptChannel;
  RealtimeChannel? _slotsChannel;

  // Animations
  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _loadData();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _apptChannel?.unsubscribe();
    _slotsChannel?.unsubscribe();
    super.dispose();
  }

  // ── Supabase: تحميل البيانات ──────────────────────────────
  Future<void> _loadData() async {
    setState(() { _loading = true; _hasError = false; });
    _fadeCtrl.reset();
    try {
      print("LOAD DATA FILTER => $_filterStatus");
      final results = await Future.wait([
        AgentService.fetchAppointments(statusFilter: _filterStatus),
        AgentService.fetchSlotAllocation(),
      ]);
      if (!mounted) return;
      setState(() {
        _appointments = results[0] as List<AppointmentModel>;
        _slots        = results[1] as Map<String, int>;
        _loading      = false;
      });
      _fadeCtrl.forward();
    } catch (_) {
      if (!mounted) return;
      setState(() { _loading = false; _hasError = true; });
    }
  }

  // ── Supabase Realtime ─────────────────────────────────────
  void _subscribeRealtime() {
    _apptChannel = AgentService.listenToAppointments(() {
      if (mounted) _loadData();
    });
    _slotsChannel = AgentService.listenToSlots(() {
      if (mounted) {
        AgentService.fetchSlotAllocation().then((s) {
          if (mounted) setState(() => _slots = s);
        });
      }
    });
  }

  List<AppointmentModel> get _filtered {
    if (_filterStatus == null || _filterStatus == 'all') {
      return _appointments;
    }

    return _appointments.where((a) => a.status == _filterStatus).toList();
  }


  // ── تأكيد تسليم الـ Bon ───────────────────────────────────


  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    // ── تسجيل الاعتمادية لإعادة البناء عند تغيير الثيم أو اللغة ──
    context.watch<ThemeProvider>();
    context.watch<LocaleProvider>();

    // ── تغليف المحتوى بعرض أقصى على الشاشات الكبيرة ───────────
    Widget body = RefreshIndicator(
      onRefresh: _loadData,
      color: AppTheme.accent,
      backgroundColor: context.cardC,
      child: FadeTransition(
        opacity: _fadeAnim,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            _buildAppBar(context),
            if (_loading)
              const SliverFillRemaining(child: _LoadingView())
            else if (_hasError)
              SliverFillRemaining(child: _ErrorView(onRetry: _loadData))
            else ...[
              SliverToBoxAdapter(child: _buildSlotCard(context)),
              SliverToBoxAdapter(child: _buildStatsRow(context)),
              SliverToBoxAdapter(child: _buildSectionHeader(context)),
              SliverToBoxAdapter(child: _buildFilterChips(context)),
              _buildAppointmentsList(context),
              const SliverToBoxAdapter(child: SizedBox(height: 80)),
            ],
          ],
        ),
      ),
    );

    // على Desktop: نحدد عرضاً أقصى للمحتوى
    return Scaffold(
      backgroundColor: context.bgC,
      body: body,
      floatingActionButton: _buildFAB(context),
    );
  }

  // ── App Bar ───────────────────────────────────────────────
  Widget _buildAppBar(BuildContext context) {
    final user   = supabase.auth.currentUser;
    final isDark = context.isDark;
    final locale = context.watch<LocaleProvider>().locale.languageCode;

    // ألوان الـ gradient حسب الوضع
    final gradientColors = isDark
        ?  [context.cardC, context.bgC]
        :  [context.cardC, context.bgC];

    return SliverAppBar(
      expandedHeight: Responsive.isMobile(context) ? 140 : 160,
      pinned: true,
      backgroundColor: context.bgC,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradientColors,
                ),
              ),
            ),
            Positioned(
              right: -40, top: -40,
              child: _GeoCircle(
                size: 200,
                color: AppTheme.accent.withOpacity(isDark ? 0.04 : 0.08),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(context.hPad, 56, context.hPad, 16),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppTheme.accent.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                      color: AppTheme.accent.withOpacity(0.3)),
                                ),
                                child: Text(
                                  context.tr('agent_transit'),
                                  style: const TextStyle(
                                    color: AppTheme.accent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // مؤشر Realtime
                              Container(
                                width: 6, height: 6,
                                decoration: const BoxDecoration(
                                  color: AppTheme.success,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                context.tr('realtime'),
                                style: const TextStyle(
                                    color: AppTheme.success, fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Text(
                            user?.email ?? context.tr('port_agent'),
                            style: TextStyle(
                              color: context.textP,
                              fontSize: Responsive.isMobile(context) ? 17 : 20,
                              fontWeight: FontWeight.w700,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${context.tr('port_name')} — ${_todayDate()}',
                            style: TextStyle(
                                color: context.textS, fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: Responsive.isMobile(context) ? 50 : 58,
                    height: Responsive.isMobile(context) ? 50 : 58,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                          colors: [AppTheme.accent, AppTheme.accentAlt]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(Icons.business_center_rounded,
                        color: Colors.white, size: 22),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        // ── تبديل اللغة ──────────────────────────────────
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => context.read<LocaleProvider>().toggleLanguage(),
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.accent.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppTheme.accent.withOpacity(0.25)),
            ),
            child: Text(
              locale == 'ar' ? 'FR' : 'ع',
              style: const TextStyle(
                color: AppTheme.accent,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        // ── تبديل الثيم ──────────────────────────────────
        IconButton(
          icon: Icon(
            isDark ? Icons.wb_sunny_rounded : Icons.nightlight_round,
            color: context.textS,
            size: 20,
          ),
          tooltip: isDark ? 'وضع فاتح' : 'وضع غامق',
          onPressed: () => context.read<ThemeProvider>().toggleTheme(),
        ),
        // ── تحديث ────────────────────────────────────────
        IconButton(
          icon: Icon(Icons.refresh_rounded, color: context.textS),
          onPressed: _loadData,
        ),
        // ── تسجيل خروج ───────────────────────────────────
        IconButton(
          icon: Icon(Icons.logout_rounded, color: context.textS),
          tooltip: context.tr('logout'),
          onPressed: () async => await supabase.auth.signOut(),
        ),
        SizedBox(width: context.hPad - 16),
      ],
    );
  }

  // ── Slot Card ─────────────────────────────────────────────
  Widget _buildSlotCard(BuildContext context) {
    final allocated = _slots['allocated'] ?? 0;
    final used      = _slots['used']      ?? 0;
    final available = _slots['available'] ?? 0;
    final pct       = allocated == 0 ? 0.0 : used / allocated;

    return Container(
      margin: EdgeInsets.fromLTRB(context.hPad, 20, context.hPad, 0),
      padding: EdgeInsets.all(Responsive.isMobile(context) ? 20 : 24),
      decoration: BoxDecoration(
        gradient:  LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.accent, AppTheme.accentAlt],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.accent.withOpacity(0.2),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.grid_view_rounded,
                  color: Colors.white70, size: 15),
              const SizedBox(width: 6),
              Text(
                context.tr('daily_capacity'),
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${(pct * 100).toInt()}${context.tr('used_pct')}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$available',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 50,
                  fontWeight: FontWeight.w800,
                  height: 1,
                ),
              ),
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Text(
                  '/ $allocated ${context.tr('slot_suffix')}',
                  style: const TextStyle(
                      color: Colors.white60, fontSize: 15),
                ),
              ),
              const Spacer(),
              _SlotRadialProgress(progress: 1 - pct, size: 60),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: pct,
              backgroundColor: Colors.white.withOpacity(0.2),
              valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              minHeight: 5,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _SlotLegend(
                  color: Colors.white,
                  label: context.tr('slot_available'),
                  value: '$available'),
              const SizedBox(width: 18),
              _SlotLegend(
                  color: Colors.white60,
                  label: context.tr('slot_used'),
                  value: '$used'),
              const SizedBox(width: 18),
              _SlotLegend(
                  color: Colors.white30,
                  label: context.tr('slot_total'),
                  value: '$allocated'),
            ],
          ),
        ],
      ),
    );
  }

  // ── Stats Row ─────────────────────────────────────────────
  Widget _buildStatsRow(BuildContext context) {
    final confirmed = _appointments
        .where((a) => a.status == 'confirmed').length;
    final pending   = _appointments
        .where((a) => a.status == 'pending').length;
    final completed = _appointments
        .where((a) => a.status == 'completed').length;

    return Padding(
      padding: EdgeInsets.fromLTRB(context.hPad, 14, context.hPad, 0),
      child: Row(
        children: [
          _StatCard(
              label: context.tr('stat_confirmed'),
              value: '$confirmed',
              color: AppTheme.success,
              icon: Icons.check_circle_outline_rounded),
          const SizedBox(width: 10),
          _StatCard(
              label: context.tr('stat_pending'),
              value: '$pending',
              color: AppTheme.warning,
              icon: Icons.hourglass_empty_rounded),
          const SizedBox(width: 10),
          _StatCard(
              label: context.tr('stat_completed'),
              value: '$completed',
              color: AppTheme.accent,
              icon: Icons.local_shipping_rounded),
        ],
      ),
    );
  }

  // ── Section Header ────────────────────────────────────────
  Widget _buildSectionHeader(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(context.hPad, 22, context.hPad, 0),
      child: Row(
        children: [
          Container(
            width: 4, height: 17,
            decoration: BoxDecoration(
              color: AppTheme.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            context.tr('appointments'),
            style: TextStyle(
              color: context.textP,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          Text(
            '${_filtered.length} ${context.tr('appt_count')}',
            style: TextStyle(color: context.textS, fontSize: 13),
          ),
        ],
      ),
    );
  }

  // ── Filter Chips ──────────────────────────────────────────
  Widget _buildFilterChips(BuildContext context) {
    final filters = [
      ('all',          'filter_all'),
      ('pending',     'filter_pending'),
      ('confirmed',   'filter_confirmed'),
      ('completed',   'filter_completed'),
      ('no_response', 'filter_no_response'),
    ];

    // على Desktop/Tablet: عرض كل الـ chips بدون تمرير
    if (!Responsive.isMobile(context)) {
      return Padding(
        padding: EdgeInsets.fromLTRB(context.hPad, 12, context.hPad, 0),
        child: Wrap(
          spacing: 8,
          children: filters.map((f) {
            final selected = _filterStatus == f.$1;
            print("selected => ${f.$1}");

            return _FilterChip(
              label: context.tr(f.$2),
              selected: selected,
                onTap: () {
                  setState(() {
                    _filterStatus = f.$1;
                  });

                  _loadData();
                }      );
          }).toList(),
        ),
      );
    }

    // على Mobile: قائمة أفقية قابلة للتمرير
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.fromLTRB(context.hPad, 10, context.hPad, 0),
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemCount: filters.length,
        itemBuilder: (ctx, i) {
          final selected = _filterStatus == filters[i].$1;
          return _FilterChip(
            label: context.tr(filters[i].$2),
            selected: selected,
              onTap: () {
                setState(() {
                  _filterStatus = filters[i].$1;
                });

                _loadData();
              }
          );
        },
      ),
    );
  }

  // ── Appointments List ─────────────────────────────────────
  Widget _buildAppointmentsList(BuildContext context) {
    if (_filtered.isEmpty) {
      return SliverToBoxAdapter(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Column(
              children: [
                Icon(Icons.inbox_rounded,
                    color: context.textS.withOpacity(0.4), size: 48),
                const SizedBox(height: 12),
                Text(
                  context.tr('no_appointments'),
                  style: TextStyle(color: context.textS, fontSize: 14),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Desktop: شبكة عمودين
    if (Responsive.isDesktop(context)) {
      return SliverPadding(
        padding: EdgeInsets.fromLTRB(context.hPad, 12, context.hPad, 0),
        sliver: SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 1.4,
          ),
          delegate: SliverChildBuilderDelegate(
            (ctx, i) => _AppointmentCard(
              appt: _filtered[i],
              onConfirmBon: () => _showBonSheet(_filtered[i]),
            ),
            childCount: _filtered.length,
          ),
        ),
      );
    }

    // Mobile / Tablet: قائمة عمود واحد
    return SliverPadding(
      padding: EdgeInsets.fromLTRB(context.hPad, 12, context.hPad, 0),
      sliver: SliverList(
        delegate: SliverChildBuilderDelegate(
          (ctx, i) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _AppointmentCard(
              appt: _filtered[i],
              onConfirmBon: () => _showBonSheet(_filtered[i]),
            ),
          ),
          childCount: _filtered.length,
        ),
      ),
    );
  }

  // ── FAB ───────────────────────────────────────────────────
  Widget _buildFAB(BuildContext context) {
    return FloatingActionButton.extended(
      onPressed: _loadData,
      backgroundColor: AppTheme.accent,
      foregroundColor: AppTheme.bg(true),
      icon: const Icon(Icons.sync_rounded, size: 20),
      label: Text(
        context.tr('refresh'),
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
    );
  }

  // ── Bon Bottom Sheet ──────────────────────────────────────
  void _showBonSheet(AppointmentModel appt) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _BonSheet(
        appt: appt,
        onConfirm: () {
          _BonSheetState()._preview();
        },
      ),
    );
  }

  String _todayDate() {
    final n = DateTime.now();
    return '${n.day}/${n.month}/${n.year}';
  }
}

// ============================================================
//  REUSABLE WIDGETS
// ============================================================

// ── Filter Chip (مستقل لإعادة الاستخدام) ──────────────────
class _FilterChip extends StatelessWidget {
  final String       label;
  final bool         selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? AppTheme.accent : context.cardC,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppTheme.accent : context.divC,
          ),
          boxShadow: selected
              ? [BoxShadow(
                  color: AppTheme.accent.withOpacity(0.25),
                  blurRadius: 8, offset: const Offset(0, 2))]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppTheme.bg(true) : context.textS,
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

// ── Loading View ──────────────────────────────────────────
class _LoadingView extends StatelessWidget {
  const _LoadingView();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const CircularProgressIndicator(
              color: AppTheme.accent, strokeWidth: 2),
          const SizedBox(height: 16),
          Text(
            context.tr('loading_data'),
            style: TextStyle(color: context.textS, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

// ── Error View ────────────────────────────────────────────
class _ErrorView extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorView({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: context.hPad),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off_rounded,
                color: AppTheme.danger, size: 48),
            const SizedBox(height: 12),
            Text(
              context.tr('supabase_error'),
              style: TextStyle(
                  color: context.textP,
                  fontSize: 15,
                  fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              context.tr('check_connection'),
              style: TextStyle(color: context.textS, fontSize: 13),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(context.tr('retry')),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: AppTheme.bg(true),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Stat Card ─────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  final String  label;
  final String  value;
  final Color   color;
  final IconData icon;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.all(Responsive.isMobile(context) ? 13 : 16),
        decoration: BoxDecoration(
          color: context.cardC,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.divC),
          boxShadow: context.isDark
              ? null
              : [BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 8, offset: const Offset(0, 2))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color,
                size: Responsive.isMobile(context) ? 17 : 20),
            const SizedBox(height: 7),
            Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: Responsive.isMobile(context) ? 22 : 26,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              label,
              style: TextStyle(
                  color: context.textS,
                  fontSize: Responsive.isMobile(context) ? 11 : 12),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Appointment Card ──────────────────────────────────────
class _AppointmentCard extends StatelessWidget {
  final AppointmentModel appt;
  final VoidCallback     onConfirmBon;

  const _AppointmentCard({
    required this.appt,
    required this.onConfirmBon,
  });

  @override
  Widget build(BuildContext context) {
    final cfg = _statusConfig(context, appt.status);
    print(appt.status);

    return Container(
      decoration: BoxDecoration(
        color: context.cardC,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: context.divC),
        boxShadow: context.isDark
            ? null
            : [BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 10, offset: const Offset(0, 3))],
      ),
      child: Column(
        children: [
          // ── Header ──────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: cfg.color.withOpacity(0.06),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(16)),
              border: Border(
                  bottom: BorderSide(color: context.divC)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: cfg.color.withOpacity(0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(cfg.icon, color: cfg.color, size: 13),
                ),
                const SizedBox(width: 7),
                Text(
                  cfg.label,
                  style: TextStyle(
                    color: cfg.color,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  _timeAgo(context, appt.assignedAt),
                  style: TextStyle(
                      color: context.textS, fontSize: 11),
                ),
              ],
            ),
          ),
          // ── Body ────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [
                          cfg.color.withOpacity(0.3),
                          cfg.color.withOpacity(0.1),
                        ]),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Center(
                        child: Text(
                          appt.driverName.isNotEmpty
                              ? appt.driverName[0]
                              : '?',
                          style: TextStyle(
                            color: cfg.color,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            appt.driverName,
                            style: TextStyle(
                              color: context.textP,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            appt.driverPhone,
                            style: TextStyle(
                              color: context.textS,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _ScoreBadge(score: appt.driverScore),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: context.surfaceC,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.inventory_2_outlined,
                          color: context.textS, size: 15),
                      const SizedBox(width: 7),
                      Text(
                        appt.containerNo,
                        style: TextStyle(
                          color: context.textP,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace',
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.accent.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          appt.containerSize,
                          style: const TextStyle(
                            color: AppTheme.accent,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (appt.status == 'confirmed') ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: onConfirmBon,
                      icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                      label: Text(context.tr('show_qr_bon')),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.success,
                        foregroundColor: AppTheme.bg(true),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ],
                if (appt.status == 'pending') ...[
                  const SizedBox(height: 8),
                  _CountdownTimer(deadline: appt.confirmDeadline),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  _StatusConfig _statusConfig(BuildContext context, String s) {
    switch (s) {
      case 'confirmed':
        return _StatusConfig(AppTheme.success,
            Icons.check_circle_rounded, context.tr('status_confirmed'));
      case 'pending':
        return _StatusConfig(AppTheme.warning,
            Icons.hourglass_empty_rounded, context.tr('status_pending'));
      case 'completed':
        return _StatusConfig(AppTheme.accent,
            Icons.local_shipping_rounded, context.tr('status_completed'));
      case 'no_response':
        return _StatusConfig(AppTheme.danger,
            Icons.cancel_rounded, context.tr('status_no_response'));
      default:
        return _StatusConfig(AppTheme.danger,
            Icons.do_not_disturb_rounded, context.tr('status_rejected'));
    }
  }

  String _timeAgo(BuildContext context, DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1)  return context.tr('time_now');
    if (d.inMinutes < 60) return context.trN('time_minutes', d.inMinutes);
    if (d.inHours < 24)   return context.trN('time_hours',   d.inHours);
    return                       context.trN('time_days',    d.inDays);
  }
}

// ── Status Config ─────────────────────────────────────────
class _StatusConfig {
  final Color   color;
  final IconData icon;
  final String  label;
  const _StatusConfig(this.color, this.icon, this.label);
}

// ── Score Badge ───────────────────────────────────────────
class _ScoreBadge extends StatelessWidget {
  final double score;
  const _ScoreBadge({required this.score});

  @override
  Widget build(BuildContext context) {
    final c = score >= 85
        ? AppTheme.success
        : score >= 65
            ? AppTheme.warning
            : AppTheme.danger;
    return Column(
      children: [
        Text(
          '${score.toInt()}',
          style: TextStyle(
              color: c, fontSize: 19, fontWeight: FontWeight.w800),
        ),
        Text('score',
            style: TextStyle(color: c.withOpacity(0.7), fontSize: 10)),
      ],
    );
  }
}

// ── Slot Legend ───────────────────────────────────────────
class _SlotLegend extends StatelessWidget {
  final Color  color;
  final String label;
  final String value;

  const _SlotLegend({
    required this.color,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 7, height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text('$label: $value',
            style: TextStyle(color: color, fontSize: 11)),
      ],
    );
  }
}

// ── Slot Radial Progress ──────────────────────────────────
class _SlotRadialProgress extends StatelessWidget {
  final double progress;
  final double size;
  const _SlotRadialProgress(
      {required this.progress, required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RadialPainter(progress: progress),
        child: Center(
          child: Text(
            '${(progress * 100).toInt()}%',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

class _RadialPainter extends CustomPainter {
  final double progress;
  const _RadialPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 5;
    canvas.drawCircle(c, r,
        Paint()
          ..color = Colors.white.withOpacity(0.15)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2, 2 * math.pi * progress, false,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RadialPainter o) => o.progress != progress;
}

// ── Geo Circle (decoration) ───────────────────────────────
class _GeoCircle extends StatelessWidget {
  final double size;
  final Color  color;
  const _GeoCircle({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1.5),
      ),
    );
  }
}

// ── Countdown Timer ───────────────────────────────────────
class _CountdownTimer extends StatefulWidget {
  final DateTime deadline;
  const _CountdownTimer({required this.deadline});

  @override
  State<_CountdownTimer> createState() => _CountdownTimerState();
}

class _CountdownTimerState extends State<_CountdownTimer> {
  late Duration _remaining;

  @override
  void initState() {
    super.initState();
    _update();
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      setState(_update);
      return _remaining.inSeconds > 0;
    });
  }

  void _update() {
    _remaining = widget.deadline.difference(DateTime.now());
    if (_remaining.isNegative) _remaining = Duration.zero;
  }

  @override
  Widget build(BuildContext context) {
    final expired = _remaining.inSeconds == 0;
    final seconds = _remaining.inSeconds;
    final pct     = (seconds / 120).clamp(0.0, 1.0);
    final clr     = expired ? AppTheme.danger : AppTheme.warning;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: clr.withOpacity(0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: clr.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(
            expired ? Icons.timer_off_rounded : Icons.timer_rounded,
            color: clr, size: 15,
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              expired
                  ? context.tr('deadline_expired')
                  : '${context.tr('deadline_prefix')} '
                    '${seconds ~/ 60}:'
                    '${(seconds % 60).toString().padLeft(2, '0')}',
              style: TextStyle(
                color: clr,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (!expired)
            SizedBox(
              width: 55,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: pct,
                  backgroundColor: clr.withOpacity(0.2),
                  valueColor: AlwaysStoppedAnimation(clr),
                  minHeight: 4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Bon Bottom Sheet ──────────────────────────────────────

class _BonSheet extends StatefulWidget {
  final AppointmentModel appt;
  final VoidCallback     onConfirm;

  const _BonSheet({required this.appt, required this.onConfirm});

  @override
  State<_BonSheet> createState() => _BonSheetState();
}

class _BonSheetState extends State<_BonSheet> {

  bool _pdfLoading = false;

  // ── بناء BonData من AppointmentModel ─────────────────────
  BonData _toBonData(BuildContext context,{
    required String port_agent,
    required String portName,
    required String agentLabel,
  }) => BonData(
    id:            widget.appt.id,
    qrToken:       widget.appt.qrToken,
    driverName:    widget.appt.driverName,
    driverPhone:   widget.appt.driverPhone,
    driverScore:   widget.appt.driverScore,
    containerNo:   widget.appt.containerNo,
    containerSize: widget.appt.containerSize,
    status:        widget.appt.status,
    assignedAt:    widget.appt.assignedAt,
    agentEmail:    supabase.auth.currentUser?.email ?? port_agent,
    portName:      portName,
    agentLabel:    agentLabel,
  );

  // ── طباعة مباشرة ────────────────────────────────────────
  Future<void> _print() async {
    final port_agent   = context.tr('port_agent',listen: false);      // ✅ داخل build context
    final portName   = context.tr('port_name',listen: false);      // ✅ داخل build context
    final agentLabel = context.tr('agent_transit',listen: false);
    setState(() => _pdfLoading = true);
    try {
      final bytes = await BonPdfService.generateBon(_toBonData(context,agentLabel:agentLabel ,port_agent:port_agent ,portName:portName ));

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => bytes,
      );

    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('pdf_error')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _pdfLoading = false);
    }
  }
  // ── مشاركة ───────────────────────────────────────────────
  Future<void> _share() async {
    final port_agent   = context.tr('port_agent',listen: false);      // ✅ داخل build context
    final portName   = context.tr('port_name',listen: false);      // ✅ داخل build context
    final agentLabel = context.tr('agent_transit',listen: false);
    setState(() => _pdfLoading = true);
    try {
      await BonPdfService.shareBon(_toBonData(context,agentLabel:agentLabel ,port_agent:port_agent ,portName:portName ));
    } catch (_) {
    } finally {
      if (mounted) setState(() => _pdfLoading = false);
    }
  }

  // ── معاينة داخل التطبيق ──────────────────────────────────
  void _preview() {
    final port_agent   = context.tr('port_agent',listen: false);      // ✅ داخل build context
    final portName   = context.tr('port_name',listen: false);      // ✅ داخل build context
    final agentLabel = context.tr('agent_transit',listen: false);
    Navigator.pop(context); // أغلق الـ sheet
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => _BonPdfPreviewScreen(
          appt:    widget.appt,
          bonData: _toBonData(context,agentLabel:agentLabel ,port_agent:port_agent ,portName:portName ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.navyLightC,
        borderRadius:
        const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          context.hPad, 12, context.hPad, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [

          // ── Handle ────────────────────────────────────
          Container(
            width: 40, height: 4,
            margin: const EdgeInsets.only(bottom: 20),
            decoration: BoxDecoration(
              color: context.divC,
              borderRadius: BorderRadius.circular(2),
            ),
          ),

          // ── Title ─────────────────────────────────────
          Text(
            context.tr('bon_delivery'),
            style: TextStyle(
              color: context.textP,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.appt.driverName,
            style: TextStyle(color: context.textS, fontSize: 13),
          ),
          const SizedBox(height: 20),

          // ── QR Code ───────────────────────────────────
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
                  return widget.appt.qrToken.isNotEmpty
                      ? QrImageView(
                    data: widget.appt.qrToken,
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
              )),          const SizedBox(height: 16),

          // ── Container Info ────────────────────────────
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: context.cardC,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.divC),
            ),
            child: Row(
              children: [
                const Icon(Icons.inventory_2_outlined,
                    color: AppTheme.accent, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.appt.containerNo,
                    style: TextStyle(
                      color: context.textP,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.success.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    context.tr('confirmed_check'),
                    style: const TextStyle(
                      color: AppTheme.success,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // ── PDF Action Buttons (3 أزرار) ──────────────
          if (_pdfLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: CircularProgressIndicator(
                  color: AppTheme.accent, strokeWidth: 2),
            )
          else
            Row(
              children: [
                // معاينة
                Expanded(
                  child: _PdfActionButton(
                    icon:  Icons.visibility_rounded,
                    label: context.tr('pdf_preview'),
                    color: AppTheme.accent,
                    onTap: _preview,
                  ),
                ),
                const SizedBox(width: 8),
                // طباعة
                Expanded(
                  child: _PdfActionButton(
                    icon:  Icons.print_rounded,
                    label: context.tr('pdf_print'),
                    color: AppTheme.warning,
                    onTap: _print,
                  ),
                ),
                const SizedBox(width: 8),
                // مشاركة
                Expanded(
                  child: _PdfActionButton(
                    icon:  Icons.share_rounded,
                    label: context.tr('pdf_share'),
                    color: AppTheme.success,
                    onTap: _share,
                  ),
                ),
              ],
            ),

          const SizedBox(height: 12),

          // ── Confirm Button ────────────────────────────
          /*SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: widget.onConfirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.success,
                foregroundColor: AppTheme.bg(true),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              child: Text(
                context.tr('confirm_bon'),
                style: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ),
          ),*/
        ],
      ),
    );
  }
}

class _PdfActionButton extends StatelessWidget {
  final IconData icon;
  final String   label;
  final Color    color;
  final VoidCallback onTap;

  const _PdfActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── شاشة معاينة PDF ───────────────────────────────────────
class _BonPdfPreviewScreen extends StatelessWidget {
  final AppointmentModel appt;
  final BonData          bonData;

  const _BonPdfPreviewScreen({
    required this.appt,
    required this.bonData,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;

    return Scaffold(
      backgroundColor: context.bgC,
      appBar: AppBar(
        backgroundColor: context.bgC,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('pdf_preview_title'),
              style: TextStyle(
                color: context.textP,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              appt.containerNo,
              style: TextStyle(color: context.textS, fontSize: 11),
            ),
          ],
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: context.textS),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          // زر طباعة في الـ AppBar
          IconButton(
            icon: const Icon(Icons.print_rounded, color: AppTheme.accent),
            tooltip: context.tr('pdf_print'),
            onPressed: () async {
              final bytes = await BonPdfService.generateBon(bonData);
              await Printing.layoutPdf(onLayout: (_) => bytes);
            },
          ),
          // زر مشاركة في الـ AppBar
          IconButton(
            icon: const Icon(Icons.share_rounded, color: AppTheme.warning),
            tooltip: context.tr('pdf_share'),
            onPressed: () => BonPdfService.shareBon(bonData),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: PdfPreview(
        build: (format) async {
          return await BonPdfService.generateBon(bonData);
        },

        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: false,
        allowSharing: false,

        pdfFileName: 'Bon_${appt.containerNo}.pdf',

        loadingWidget: const Center(
          child: CircularProgressIndicator(
            color: AppTheme.accent,
            strokeWidth: 2,
          ),
        ),

        previewPageMargin: const EdgeInsets.all(12),

        scrollViewDecoration: BoxDecoration(
          color: isDark ? const Color(0xFF080F0F) : const Color(0xFFE8EFF8),
        ),
      ),    );
  }
}
