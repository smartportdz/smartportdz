// ============================================================
//  admin_screen.dart — لوحة تحكم الـ Admin الكاملة
//  Smart Port v1.0.0
//  ✅ يدعم: ThemeProvider | Responsive | العربية والفرنسية
// ============================================================

import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
// ── تعديل المسارات حسب هيكل مشروعك ──────────────────────
import '../../../core/config/themeprovider.dart';
import '../../../core/localization/langadmin.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/services/admin_service.dart';
import '../../../core/services/location_service.dart';
import '../../../shared/responsive/responsive.dart';
import '../drivers/driver_location_patch.dart';

final supabase = Supabase.instance.client;

// ============================================================
//  AdT — ألوان الـ Accent الثابتة (لا تتغير بين الثيمات)
// ============================================================
class AdT {
  // Emerald Core (تم تعيينها للمتغيرات التي تحمل اسم violet لخدمة الهوية)
  static const Color violet   = Color(0xFF10B981); // الزمردي الأساسي (Emerald)
  static const Color violetLt = Color(0xFF34D399); // الزمردي الفاتح (Emerald Light)
  static const Color violetDk = Color(0xFF059669); // الزمردي الداكن (Emerald Dark)

  // Semantic & Brand Colors
  static const Color indigo   = Color(0xFFF59E0B); // Amber/Warning (متوازن مع الزمردي)
  static const Color green    = Color(0xFF10B981); // نفس اللون الأساسي للاتساق
  static const Color amber    = Color(0xFFEF4444); // Red/Danger (تباين عالي مع الخلفية الداكنة)
  static const Color red      = Color(0xFF3B82F6); // Blue/Info (أزرق نقي للروابط والمعلومات)

  // Neutral & Typography (تم تعيينها لأسماء الألوان الباردة)
  static const Color blue     = Color(0xFF6B7280); // Secondary Text (رمادي هادئ)
  static const Color cyan     = Color(0xFF9CA3AF); // Muted Text (رمادي متوسط)
}


// ============================================================
//  Palette — ألوان ديناميكية حسب الثيم
// ============================================================

class Palette {
  final BuildContext context;
  final ThemeData theme;
  final ColorScheme colorScheme;

  Palette(this.context)
      : theme = Theme.of(context),
        colorScheme = Theme.of(context).colorScheme;

  /// الوصول السريع للباليت من خلال context
  static Palette of(BuildContext ctx) => Palette(ctx);

  // 1. الألوان الأساسية من الـ ThemeProvider
  Color get primary      => colorScheme.primary;      // Emerald
  Color get bg           => theme.scaffoldBackgroundColor; // bgDark أو F9FAFB
  Color get surface      => colorScheme.surface;      // surfaceDark أو White

  // 2. البطاقات والعناصر (تستخدم لون الـ Surface مع تلميحات من الـ Theme)
  Color get card         => theme.cardTheme.color ?? surface;

  // 3. التحديد (Selection) 
  // نستخدم لون البريماري مع شفافية بسيطة ليعطي خلفية مناسبة للعنصر المختار
  Color get card2        => theme.cardTheme.color  ?? surface;

  // 4. الحدود (Borders)
  // نستخدم لون الـ OnSurface (الذي يعاكس الخلفية) مع شفافية منخفضة جداً
  Color get border       => colorScheme.onSurface.withOpacity(0.12);

  // 5. النصوص (Typography)
  // نستخدم الألوان المعرفة تلقائياً في الثيم (تكون بيضاء في الغامق وسوداء في الفاتح)
  Color get textPrim     => colorScheme.onSurface;
  Color get textSec      => colorScheme.onSurface.withOpacity(0.7);
  Color get textMid      => colorScheme.onSurface.withOpacity(0.5);

  // 6. الشبكة والخطوط المساعدة
  Color get gridLine     => colorScheme.onSurface.withOpacity(0.05);

  // 7. التدرجات (Gradients)
  List<Color> get appBarGradient => [
    theme.appBarTheme.backgroundColor ?? surface,
    bg,
  ];
}

// ============================================================
//  ADMIN SCREEN
// ============================================================
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();

}

class _AdminScreenState extends State<AdminScreen>
    with TickerProviderStateMixin {

  // ── State ─────────────────────────────────────────────────
  PortStatus?           _port;
  List<AgentStats>      _agents   = [];
  List<DriverStats>     _drivers  = [];
  List<LoadingActivity> _loadings = [];
  List<GateActivity>    _gate     = [];
  Map<String, dynamic>? _settings;

  bool _loading  = true;
  bool _hasError = false;
  int  _currentTab = 0;

  // ← FIX: Guard ضد التحميل المتزامن
  bool _isLoadingAll = false;

  // ← FIX: قنوات Realtime منفصلة
  RealtimeChannel? _portCh;
  RealtimeChannel? _apptCh;   // ← جديد
  RealtimeChannel? _gateCh;
  RealtimeChannel? _loadCh;

  // ← FIX: Debounce timers
  Timer? _portDebounce;
  Timer? _apptDebounce;
  Timer? _gateDebounce;

  // Animations
  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;
  late final AnimationController _pulseCtrl;
  late final Animation<double>   _pulseAnim;
  late final AnimationController _scanCtrl;

  // Settings controllers
  late TextEditingController _capacityCtrl;
  final TextEditingController _confirmMinutesCtrl  = TextEditingController();
  final TextEditingController _avgServiceMinutes   = TextEditingController();
  final TextEditingController _entryDelay  = TextEditingController();


  /////////////

  final _locationService = LocationService();
  bool   _locationLoading = false;
  String _locationStatus  = 'لم يُحدَّث بعد';
  bool   _locationError   = false;

  Future<void> _updateLocationOnce({bool silent = false}) async {
    if (!silent) setState(() => _locationLoading = true);

    final result = await _locationService.fetchAndSaveadmin();

    if (!mounted) return;
    setState(() {
      _locationLoading = false;
      _locationError   = !result.isSuccess;
      _locationStatus  = result.isSuccess
          ? _locationService.lastUpdateText
          : result.error ?? 'خطأ';
    });

    if (!silent && !result.isSuccess) {
      _showSnack(result.error ?? 'فشل تحديث الموقع', DT.danger);
    }
    if (!silent && result.isSuccess) {
      _showSnack('تم تحديث موقعك بنجاح', DT.emerald);
    }
  }

  bool _autoOpen = true;

  @override
  void initState() {
    super.initState();

    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700))
      ..forward();
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);

    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _pulseAnim = CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut);

    _scanCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 3))
      ..repeat();

    _capacityCtrl = TextEditingController(text: '50');

    // ← FIX: bootstrap أولاً، ثم subscribe بعد اكتمال البيانات
    _bootstrap();
    // _subscribeRealtime() تُستدعى الآن من داخل _bootstrap

  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _pulseCtrl.dispose();
    _scanCtrl.dispose();
    _capacityCtrl.dispose();
    _confirmMinutesCtrl.dispose();
    _avgServiceMinutes.dispose();
    _entryDelay.dispose();

    // ← FIX: إلغاء الـ Debounce timers
    _portDebounce?.cancel();
    _apptDebounce?.cancel();
    _gateDebounce?.cancel();

    // ← FIX: إلغاء كل القنوات
    _portCh?.unsubscribe();
    _apptCh?.unsubscribe();   // ← جديد
    _gateCh?.unsubscribe();
    _loadCh?.unsubscribe();

    _locationService.dispose();

    super.dispose();
  }

  // ── تحميل البيانات ────────────────────────────────────────
  Future<void> _bootstrap() async {
    setState(() { _loading = true; _hasError = false; });
    await _loadAll();
    setState(() => _loading = false);

    // ← FIX: subscribe فقط بعد اكتمال البيانات الأولى
    _subscribeRealtime();

    _updateLocationOnce(silent: true);

  }

  Future<void> _loadAll() async {
    _isLoadingAll = true;

    try {
      final results = await Future.wait([
        AdminService.fetchPortStatus(),
        AdminService.fetchAgentStats(),
        AdminService.fetchDriverStats(),
        AdminService.fetchRecentLoadings(),
        AdminService.fetchGateActivity(),
        AdminService.fetchSettings(),
      ]);

      if (!mounted) return;
      setState(() {
        _port     = results[0] as PortStatus;
        _agents   = results[1] as List<AgentStats>;
        _drivers  = results[2] as List<DriverStats>;
        _loadings = results[3] as List<LoadingActivity>;
        _gate     = results[4] as List<GateActivity>;
        _settings = results[5] as Map<String, dynamic>?;

        if (_settings != null) {
          _capacityCtrl.text    = '${_settings!['daily_capacity']    ?? 50}';
          _confirmMinutesCtrl.text = '${_settings!['confirm_minutes'] ?? 2}';
          _avgServiceMinutes.text  = '${_settings!['avg_service_minutes'] ?? 3}';
          _entryDelay.text         = '${_settings!['buffer_minutes']  ?? 10}';
          _autoOpen = _settings!['auto_open_slots'] as bool? ?? true;
        }
      });
    } catch (_) {
      if (mounted) setState(() => _hasError = true);
    } finally {
      // ← FIX: دائماً حرر الـ Guard
      _isLoadingAll = false;
    }
  }

  // ── Realtime ──────────────────────────────────────────────
  void _subscribeRealtime() {

    // ── port_capacity: يُحدّث بطاقة الميناء فقط ──────────
    // ← FIX: بدون appointments (كانت تُطلق _loadAll كل دقيقتين)
    _portCh = AdminService.listenPortStatus(() {
      if (!mounted) return;
      // Debounce 500ms — لو جاءت تغييرات متتالية خذ آخرها فقط
      _portDebounce?.cancel();
      _portDebounce = Timer(const Duration(milliseconds: 500), () {
        if (mounted) {
          AdminService.fetchPortStatus()
              .then((p) { if (mounted) setState(() => _port = p); });
        }
      });
    });

    // ── appointments: يُحدّث الـ KPIs و agents فقط ────────
    // ← FIX: channel منفصل بـ Debounce 2 ثانية
    _apptCh = AdminService.listenAppointments(() {
      if (!mounted) return;
      _apptDebounce?.cancel();
      _apptDebounce = Timer(const Duration(seconds: 2), () {
        if (!mounted) return;
        // تحديث جزئي فقط — بدون _loadAll الثقيل
        Future.wait([
          AdminService.fetchPortStatus(),
          AdminService.fetchAgentStats(),
          AdminService.fetchDriverStats(),
        ]).then((results) {
          if (!mounted) return;
          setState(() {
            _port    = results[0] as PortStatus;
            _agents  = results[1] as List<AgentStats>;
            _drivers = results[2] as List<DriverStats>;
          });
        });
      });
    });

    // ── gate_logs: يُحدّث البوابة والـ port ───────────────
    _gateCh = AdminService.listenGate(() {
      if (!mounted) return;
      _gateDebounce?.cancel();
      _gateDebounce = Timer(const Duration(milliseconds: 800), () {
        if (!mounted) return;
        Future.wait([
          AdminService.fetchGateActivity(),
          AdminService.fetchPortStatus(),
        ]).then((results) {
          if (!mounted) return;
          setState(() {
            _gate = results[0] as List<GateActivity>;
            _port = results[1] as PortStatus;
          });
        });
      });
    });

    // ── container_loadings: يُحدّث التحميلات فقط ──────────
    _loadCh = AdminService.listenLoadings(() {
      if (!mounted) return;
      AdminService.fetchRecentLoadings().then((l) {
        if (!mounted) return;
        setState(() => _loadings = l);
        HapticFeedback.lightImpact();
      });
    });
  }

  // ── Actions ───────────────────────────────────────────────
  Future<void> _addSlots(int count) async {
    final res = await AdminService.addSlots(count);
    if (!mounted) return;
    _snack(
      res.ok
          ? Langadmin.s(context, 'slotsAdded', {'n': '${res.added}'})
          : Langadmin.s(context, 'errorPrefix', {'e': res.error ?? ''}),
      res.ok ? AdT.green : AdT.red,
    );
    if (res.ok) _loadAll();
  }

  Future<void> LangadminriggerReset() async {
    final ok = await AdminService.triggerDailyReset();
    if (!mounted) return;
    _snack(
      Langadmin.s(context, ok ? 'resetSuccess' : 'resetFail'),
      ok ? AdT.green : AdT.red,
    );
    if (ok) _loadAll();
  }

  Future<void> _saveSettings() async {
    final capacity           = int.tryParse(_capacityCtrl.text) ?? 50;
    final confirmMinutes     = int.tryParse(_confirmMinutesCtrl.text) ?? 25;
    final entryDelay     = int.tryParse(_entryDelay.text) ?? 10;
    final avgServiceMinutes  = int.tryParse(_avgServiceMinutes.text) ?? 3;

    final ok = await AdminService.updateSettings(
      dailyCapacity:       capacity,
      autoOpenSlots:       _autoOpen,
      confirmMinutes:      confirmMinutes,
      avg_service_minutes: avgServiceMinutes,
      entryDelay: entryDelay,
    );
    if (!mounted) return;
    _snack(
      Langadmin.s(context, ok ? 'settingsSaved' : 'settingsFail'),
      ok ? AdT.green : AdT.red,
    );
  }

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

  // ── Helpers ───────────────────────────────────────────────
  Widget _sectionLabel(String label, Color color, Palette pal) =>
      Row(children: [
        Container(
            width: 4, height: 14,
            decoration: BoxDecoration(
                color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Text(label,
            style: TextStyle(
                color: pal.textPrim,
                fontSize: 14,
                fontWeight: FontWeight.w700)),
      ]);

  Widget _empty(IconData icon, String label, Palette pal) => Center(
        child: Padding(
          padding: const EdgeInsets.all(48),
          child: Column(children: [
            Icon(icon, color: pal.textSec.withOpacity(0.3), size: 48),
            const SizedBox(height: 12),
            Text(label,
                style: TextStyle(color: pal.textSec, fontSize: 14)),
          ]),
        ),
      );

  String LangadminodayFull() {
    final n = DateTime.now();
    return '${n.day}/${n.month}/${n.year}';
  }

  String LangadminimeAgo(DateTime? t) {
    if (t == null) return Langadmin.s(context, 'unknown');
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return Langadmin.s(context, 'now');
    if (d.inMinutes < 60)
      return Langadmin.s(context, 'agoMin', {'n': '${d.inMinutes}'});
    return Langadmin.s(context, 'agoHour', {'n': '${d.inHours}'});
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    // ── قراءة الـ Providers ─────────────────────────────────
    final isDark = context.watch<ThemeProvider>().isDarkMode;
    final locale = context.watch<LocaleProvider>().locale.languageCode;
    final isRtl  = locale == 'ar';
    final pal    = Palette(context);

    // ── Responsive ──────────────────────────────────────────
    final isMobile  = Responsive.isMobile(context);
    final isTablet  = Responsive.isTablet(context);
    final isDesktop = Responsive.isDesktop(context);


    if (_loading) return _LoadingScreen();
    if (_hasError) return _ErrorScreen(onRetry: _bootstrap);

    return Directionality(
      textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: pal.bg,
        body: FadeTransition(
          opacity: _fadeAnim,
          child: RefreshIndicator(
            onRefresh:  () async {
              await _loadAll();
            },
            color: AdT.violet,
            backgroundColor: pal.card,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                _buildAppBar(pal, locale, isDark, isMobile),
                SliverToBoxAdapter(
                    child: _buildPortCard(pal, locale, isMobile, isTablet)),
                SliverToBoxAdapter(
                    child: _buildQuickActions(pal, locale, isMobile, isTablet)),
                SliverToBoxAdapter(
                    child: _buildTabBar(pal, locale, isMobile)),
                SliverToBoxAdapter(
                    child: _buildTabContent(
                        pal, locale, isMobile, isTablet, isDesktop)),
                const SliverToBoxAdapter(child: SizedBox(height: 40)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Horizontal Padding helper ─────────────────────────────
  double _hPad(bool isMobile, bool isTablet) =>
      isMobile ? 20.0 : isTablet ? 28.0 : 40.0;

  // ── AppBar ────────────────────────────────────────────────
  SliverAppBar _buildAppBar(
      Palette pal, String locale, bool isDark, bool isMobile) {
    return SliverAppBar(
      expandedHeight: isMobile ? 155 : 175,
      pinned: true,
      backgroundColor: pal.bg,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(children: [
          // خلفية متدرجة
          Container(
              decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: pal.appBarGradient))),
          // نقاط شبكية
          CustomPaint(
              painter: _GridPainter(lineColor: pal.gridLine),
              size: Size.infinite),
          // دائرة بنفسجية
          Positioned(
            left: -60, bottom: -60,
            child: Container(
                width: 250, height: 250,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [
                      AdT.violet.withOpacity(0.12), Colors.transparent
                    ]))),
          ),
          // المحتوى
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 52, 20, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Row(children: [
                  // Badge مدير النظام
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                        gradient: const LinearGradient(
                            colors: [AdT.violet, AdT.indigo]),
                        borderRadius: BorderRadius.circular(6)),
                    child: Row(children: [
                      const Icon(Icons.shield_rounded,
                          color: Colors.white, size: 12),
                      const SizedBox(width: 5),
                      Text(Langadmin.s(context, 'adminBadge'),
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  const SizedBox(width: 10),
                  // Realtime indicator
                  AnimatedBuilder(
                    animation: _pulseAnim,
                    builder: (_, __) => Row(children: [
                      Container(
                          width: 7, height: 7,
                          decoration: BoxDecoration(
                              color: AdT.green
                                  .withOpacity(0.5 + _pulseAnim.value * 0.5),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                    color: AdT.green
                                        .withOpacity(_pulseAnim.value * 0.5),
                                    blurRadius: 6)
                              ])),
                      const SizedBox(width: 4),
                      Text(Langadmin.s(context, 'live'),
                          style: TextStyle(
                              color: AdT.green.withOpacity(0.8),
                              fontSize: 10,
                              fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 8),
                Text(Langadmin.s(context, 'dashboard'),
                    style: TextStyle(
                        color: pal.textPrim,
                        fontSize: isMobile ? 22 : 26,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.5)),
                Text(
                  '${Langadmin.s(context, 'portAlgiers')} — ${LangadminodayFull()}',
                  style: TextStyle(color: pal.textSec, fontSize: 12),
                ),
              ],
            ),
          ),
        ]),
      ),
      actions: [
        // تبديل اللغة
        IconButton(
          icon: Icon(Icons.translate_rounded, color: pal.textMid, size: 20),
          tooltip: locale == 'ar' ? 'Français' : 'العربية',
          onPressed: () =>
              context.read<LocaleProvider>().toggleLanguage(),
        ),
        // تبديل الثيم
        IconButton(
          icon: Icon(
              isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
              color: pal.textMid, size: 20),
          onPressed: () => context.read<ThemeProvider>().toggleTheme(),
        ),
        IconButton(
          icon: Icon(Icons.refresh_rounded, color: pal.textMid, size: 22),
          onPressed: _loadAll,
        ),
        IconButton(
          icon: Icon(Icons.logout_rounded, color: pal.textMid, size: 20),
          onPressed: () => supabase.auth.signOut(),
        ),
      ],
    );
  }

  // ── Port Status Card ──────────────────────────────────────
  Widget _buildPortCard(
      Palette pal, String locale, bool isMobile, bool isTablet) {
    final p        = _port ?? PortStatus.empty();
    final isActive = p.status == 'active';
    final hPad     = _hPad(isMobile, isTablet);

    return Container(
      margin: EdgeInsets.fromLTRB(hPad, 18, hPad, 0),
      decoration: BoxDecoration(
          color: pal.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pal.border)),
      child: Column(children: [
        // Header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Row(children: [
            // أيقونة الرادار
            AnimatedBuilder(
              animation: _scanCtrl,
              builder: (_, __) => Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                      width: 52, height: 52,
                      child: CustomPaint(
                          painter: _RadarPainter(
                              progress: _scanCtrl.value,
                              color: isActive ? AdT.violet : pal.textSec))),
                  Icon(Icons.anchor_rounded,
                      color: isActive ? AdT.violetLt : pal.textSec, size: 22),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    Langadmin.s(context, isActive ? 'portActive' : 'noSlots'),
                    style: TextStyle(
                        color: isActive ? AdT.violetLt : pal.textSec,
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${Langadmin.s(context, 'lastUpdate')}: ${LangadminimeAgo(p.updatedAt)}',
                    style: TextStyle(color: pal.textSec, fontSize: 11),
                  ),
                ],
              ),
            ),
            // Slots count
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${p.availableSlots}',
                  style: TextStyle(
                      color: isActive ? AdT.violetLt : pal.textSec,
                      fontSize: 46, fontWeight: FontWeight.w900, height: 1)),
              Text(Langadmin.s(context, 'slotAvailable'),
                  style: TextStyle(color: pal.textSec, fontSize: 11)),
            ]),
          ]),
        ),

        const SizedBox(height: 16),

        // KPI boxes — responsive: 2 rows on mobile, 1 row on tablet+
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: _buildKPIRow(p, pal, isMobile),
        ),
      ]),
    );
  }

  Widget _buildKPIRow(PortStatus p, Palette pal, bool isMobile) {
    final kpis = [
      (Langadmin.s(context, 'exits'),       '${p.totalExits}',              AdT.cyan),
      (Langadmin.s(context, 'appointments'),'${p.totalAppointments}',       AdT.violet),
      (Langadmin.s(context, 'completed'),   '${p.completedAppointments}',   AdT.green),
      (Langadmin.s(context, 'waiting'),     '${p.pendingAppointments}',     AdT.amber),
      (Langadmin.s(context, 'containers'),  '${p.containersAvailable}',     AdT.blue),
      (Langadmin.s(context, 'drivers'),     '${p.driversAvailable}',        AdT.green),
    ];

    if (isMobile) {
      return Column(children: [
        Row(children: kpis
            .sublist(0, 3)
            .map((k) => _MiniKPI(k.$1, k.$2, k.$3))
            .toList()),
        const SizedBox(height: 6),
        Row(children: kpis
            .sublist(3, 6)
            .map((k) => _MiniKPI(k.$1, k.$2, k.$3))
            .toList()),
      ]);
    }
    return Row(
        children: kpis.map((k) => _MiniKPI(k.$1, k.$2, k.$3)).toList());
  }

  // ── Quick Actions ─────────────────────────────────────────
  Widget _buildQuickActions(
      Palette pal, String locale, bool isMobile, bool isTablet) {
    final hPad = _hPad(isMobile, isTablet);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionLabel(Langadmin.s(context, 'quickActions'), AdT.violet, pal),
          const SizedBox(height: 10),
          Row(children: [
            _ActionBtn(
              icon:  Icons.play_circle_rounded,
              label: Langadmin.s(context, 'morningOpen'),
              sub:   Langadmin.s(context, 'manualRun'),
              color: AdT.violet,
              onTap: _showResetConfirm,
            ),
            const SizedBox(width: 10),
            _ActionBtn(
              icon:  Icons.add_circle_rounded,
              label: Langadmin.s(context, 'addSlots'),
              sub:   Langadmin.s(context, 'openNewSlots'),
              color: AdT.green,
              onTap: _showAddSlotsSheet,
            ),
            const SizedBox(width: 10),
            _ActionBtn(
              icon:  Icons.settings_rounded,
              label: Langadmin.s(context, 'settings'),
              sub:   Langadmin.s(context, 'portCapacity'),
              color: AdT.amber,
              onTap: _showSettingsSheet,
            ),
          ]),
        ],
      ),
    );
  }

  // ── Tab Bar ───────────────────────────────────────────────
  Widget _buildTabBar(Palette pal, String locale, bool isMobile) {
    final tabs = [
      (Langadmin.s(context, 'agentsTab'),   Icons.business_rounded,    _agents.length),
      (Langadmin.s(context, 'driversTab'),  Icons.person_rounded,      _drivers.length),
      (Langadmin.s(context, 'loadingsTab'), Icons.inventory_2_rounded, _loadings.length),
      (Langadmin.s(context, 'gateTab'),     Icons.sensor_door_rounded, _gate.length),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(isMobile ? 20 : 28, 16, isMobile ? 20 : 28, 0),
      child: Container(
        height: 46,
        decoration: BoxDecoration(
            color: pal.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: pal.border)),
        child: Row(
          children: List.generate(tabs.length, (i) {
            final sel = _currentTab == i;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _currentTab = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                      color: sel
                          ? AdT.violet.withOpacity(0.15)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(tabs[i].$2,
                          color: sel ? AdT.violetLt : pal.textSec, size: 16),
                      const SizedBox(height: 1),
                      Text(tabs[i].$1,
                          style: TextStyle(
                              color: sel ? AdT.violetLt : pal.textSec,
                              fontSize: 9,
                              fontWeight: sel
                                  ? FontWeight.w700
                                  : FontWeight.w500)),
                    ],
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  // ── Tab Content ───────────────────────────────────────────
  Widget _buildTabContent(Palette pal, String locale, bool isMobile,
      bool isTablet, bool isDesktop) {
    Widget content;
    switch (_currentTab) {
      case 0:
        content = _buildAgentsTab(pal, locale, isMobile, isTablet, isDesktop);
        break;
      case 1:
        content = _buildDriversTab(pal, locale, isMobile, isTablet, isDesktop);
        break;
      case 2:
        content = _buildLoadingsTab(pal, locale, isMobile, isTablet);
        break;
      case 3:
        content = _buildGateTab(pal, locale, isMobile, isTablet);
        break;
      default:
        content = const SizedBox.shrink();
    }

    // On desktop: center with max width
    if (isDesktop) {
      return Center(
          child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: content));
    }
    return content;
  }

  // ── Agents Tab ────────────────────────────────────────────
  Widget _buildAgentsTab(Palette pal, String locale, bool isMobile,
      bool isTablet, bool isDesktop) {
    if (_agents.isEmpty)
      return _empty(Icons.business_rounded, Langadmin.s(context, 'noAgents'), pal);

    final hPad = _hPad(isMobile, isTablet);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
      child: Column(children: [
        _sectionLabel(Langadmin.s(context, 'agentsPerf'), AdT.cyan, pal),
        const SizedBox(height: 10),
        if (isDesktop)
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10, crossAxisSpacing: 10,
            childAspectRatio: 3.2,
            children: _agents.map((a) => _AgentCard(agent: a)).toList(),
          )
        else
          ..._agents.map((a) => _AgentCard(agent: a)),
      ]),
    );
  }

  // ── Drivers Tab ───────────────────────────────────────────
  Widget _buildDriversTab(Palette pal, String locale, bool isMobile,
      bool isTablet, bool isDesktop) {
    if (_drivers.isEmpty)
      return _empty(Icons.person_rounded, Langadmin.s(context, 'noDrivers'), pal);

    final hPad = _hPad(isMobile, isTablet);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
      child: Column(children: [
        _sectionLabel(Langadmin.s(context, 'driversPerf'), AdT.green, pal),
        const SizedBox(height: 10),
        if (isDesktop)
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8, crossAxisSpacing: 10,
            childAspectRatio: 4.0,
            children:
                _drivers.map((d) => _DriverCard(driver: d)).toList(),
          )
        else
          ..._drivers.map((d) => _DriverCard(driver: d)),
      ]),
    );
  }

  // ── Loadings Tab ──────────────────────────────────────────
  Widget _buildLoadingsTab(Palette pal, String locale, bool isMobile,
      bool isTablet) {
    if (_loadings.isEmpty)
      return _empty(Icons.inventory_2_rounded,
          Langadmin.s(context, 'noLoadings'), pal);

    final hPad = _hPad(isMobile, isTablet);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
      child: Column(children: [
        Row(children: [
          _sectionLabel(Langadmin.s(context, 'loadingsLog'), AdT.amber, pal),
          const Spacer(),
          Text(
              '${_loadings.length} ${Langadmin.s(context, 'containerUnit')}',
              style: TextStyle(color: pal.textSec, fontSize: 12)),
        ]),
        const SizedBox(height: 10),
        ..._loadings.map((l) => _LoadingRow(loading: l)),
      ]),
    );
  }

  // ── Gate Tab ──────────────────────────────────────────────
  Widget _buildGateTab(Palette pal, String locale, bool isMobile,
      bool isTablet) {
    if (_gate.isEmpty)
      return _empty(Icons.sensor_door_rounded,
          Langadmin.s(context, 'noGateActivity'), pal);

    final hPad = _hPad(isMobile, isTablet);
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
      child: Column(children: [
        Row(children: [
          _sectionLabel(Langadmin.s(context, 'gateActivity'), AdT.blue, pal),
          const Spacer(),
          Text(
              '${_gate.length} ${Langadmin.s(context, 'movementUnit')}',
              style: TextStyle(color: pal.textSec, fontSize: 12)),
        ]),
        const SizedBox(height: 10),
        ..._gate.map((g) => _GateRow(gate: g)),
      ]),
    );
  }

  // ── Dialogs & Sheets ──────────────────────────────────────
  void _showResetConfirm() {
    final title  = Langadmin.s(context, 'confirmMorning');
    final body   = Langadmin.s(context, 'confirmMorningBody');
    final cancel = Langadmin.s(context, 'cancel');
    final run    = Langadmin.s(context, 'run');
    final pal    = Palette.of(context);

    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: pal.card2,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          const Icon(Icons.play_circle_rounded, color: AdT.violet, size: 22),
          const SizedBox(width: 10),
          Text(title,
              style: TextStyle(
                  color: pal.textPrim,
                  fontSize: 16, fontWeight: FontWeight.w700)),
        ]),
        content: Text(body,
            style: TextStyle(color: pal.textMid, fontSize: 13)),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(cancel,
                  style: TextStyle(color: pal.textSec))),
          ElevatedButton(
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              LangadminriggerReset();
            },
            style: ElevatedButton.styleFrom(
                backgroundColor: AdT.violet,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: Text(run,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  void _showAddSlotsSheet() {
    int selected = 5;
    final pal    = Palette.of(context);
    final title  = Langadmin.s(context, 'addSlots');
    final sub    = Langadmin.s(context, 'slotsDistributed');
    final cancel = Langadmin.s(context, 'cancel');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => Container(
          decoration: BoxDecoration(
              color: pal.card2,
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24))),
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                    color: pal.border,
                    borderRadius: BorderRadius.circular(2))),
            Text(title,
                style: TextStyle(
                    color: pal.textPrim,
                    fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(sub,
                style: TextStyle(color: pal.textSec, fontSize: 12),
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            // اختيار العدد
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [1, 5, 10, 20].map((n) => GestureDetector(
                onTap: () => setS(() => selected = n),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  width: 60, height: 60,
                  decoration: BoxDecoration(
                      color: selected == n
                          ? AdT.green.withOpacity(0.15)
                          : pal.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          color: selected == n
                              ? AdT.green.withOpacity(0.5)
                              : pal.border,
                          width: selected == n ? 1.5 : 1)),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('+$n',
                          style: TextStyle(
                              color: selected == n
                                  ? AdT.green
                                  : pal.textMid,
                              fontSize: 18,
                              fontWeight: FontWeight.w800)),
                      Text('slot',
                          style: TextStyle(
                              color: selected == n
                                  ? AdT.green.withOpacity(0.7)
                                  : pal.textSec,
                              fontSize: 9)),
                    ],
                  ),
                ),
              )).toList(),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  _addSlots(selected);
                },
                icon: const Icon(Icons.add_circle_rounded, size: 20),
                label: Text(
                    Langadmin.s(context, 'addNSlots', {'n': '$selected'})),
                style: ElevatedButton.styleFrom(
                    backgroundColor: AdT.green,
                    foregroundColor: Colors.white,
                    padding:
                        const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  void _showSettingsSheet() {
    final pal = Palette.of(context);



    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(
          builder: (ctx, setS) => Container(
            decoration: BoxDecoration(
                color: pal.card2,
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(24))),
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                    child: Container(
                        width: 40, height: 4,
                        margin: const EdgeInsets.only(bottom: 20),
                        decoration: BoxDecoration(
                            color: pal.border,
                            borderRadius: BorderRadius.circular(2)))),
                Text(Langadmin.s(context, 'portSettings'),
                    style: TextStyle(
                        color: pal.textPrim,
                        fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 20),

                /////
                LocationCard(
                  status:  _locationStatus,
                  loading: _locationLoading,
                  hasError: _locationError,
                  onRefresh: () => _updateLocationOnce(silent: false),
                ),

                // الطاقة اليومية
                Text(Langadmin.s(context, 'dailyCapacity'),
                    style:
                        TextStyle(color: pal.textMid, fontSize: 13)),
                const SizedBox(height: 8),
                _settingsTextField(
                    controller: _capacityCtrl,
                    prefixIcon: Icons.grid_view_rounded,
                    suffix: Langadmin.s(context, 'slotPerDay'),
                    pal: pal),
                const SizedBox(height: 16),

                // مهلة التأكيد
                Text(Langadmin.s(context, 'confirmDelay'),
                    style:
                        TextStyle(color: pal.textMid, fontSize: 13)),
                const SizedBox(height: 8),
                _settingsTextField(
                    controller: _confirmMinutesCtrl,
                    prefixIcon: Icons.timer_rounded,
                    suffix: Langadmin.s(context, 'minuteUnit'),
                    pal: pal),
                const SizedBox(height: 16),

                // مهلة التأكيد
                Text(Langadmin.s(context, 'EntryDelay'),
                    style:
                    TextStyle(color: pal.textMid, fontSize: 13)),
                const SizedBox(height: 8),
                _settingsTextField(
                    controller: _entryDelay,
                    prefixIcon: Icons.timer_rounded,
                    suffix: Langadmin.s(context, 'minuteUnit'),
                    pal: pal),
                const SizedBox(height: 16),

                // معدل وقت التحميل
                Text(Langadmin.s(context, 'avgLoadTime'),
                    style:
                        TextStyle(color: pal.textMid, fontSize: 13)),
                const SizedBox(height: 8),
                _settingsTextField(
                    controller: _avgServiceMinutes,
                    prefixIcon: Icons.timer_rounded,
                    suffix: Langadmin.s(context, 'minuteUnit'),
                    pal: pal),
                const SizedBox(height: 16),

                // الفتح التلقائي
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                      color: pal.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: pal.border)),
                  child: Row(children: [
                    const Icon(Icons.schedule_rounded,
                        color: AdT.amber, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(Langadmin.s(context, 'autoMorningOpen'),
                              style: TextStyle(
                                  color: pal.textPrim,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600)),
                          Text(Langadmin.s(context, 'dailyAt6'),
                              style: TextStyle(
                                  color: pal.textSec, fontSize: 11)),
                        ],
                      ),
                    ),
                    Switch(
                      value: _autoOpen,
                      onChanged: (v) {
                        setS(() => _autoOpen = v);
                        setState(() => _autoOpen = v);
                      },
                      activeColor: AdT.violet,
                    ),
                  ]),
                ),
                const SizedBox(height: 20),

                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _saveSettings();
                    },
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: Text(Langadmin.s(context, 'saveSettings')),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: AdT.amber,
                        foregroundColor: pal.bg,
                        padding:
                            const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        textStyle: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  void _showSnack(String msg, Color color) {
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

  /// حقل إدخال موحّد لشاشة الإعدادات
  Widget _settingsTextField({
    required TextEditingController controller,
    required IconData prefixIcon,
    required String suffix,
    required Palette pal,
  }) {
    return Container(
      decoration: BoxDecoration(
          color: pal.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pal.border)),
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        style: TextStyle(
            color: pal.textPrim, fontSize: 16, fontWeight: FontWeight.w700),
        decoration: InputDecoration(
          prefixIcon: Icon(prefixIcon, color: AdT.violet, size: 18),
          suffix:
              Text(suffix, style: TextStyle(color: pal.textSec, fontSize: 12)),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        ),
      ),
    );
  }
}

// ============================================================
//  CARD WIDGETS
// ============================================================

class _AgentCard extends StatelessWidget {
  final AgentStats agent;
  const _AgentCard({required this.agent});

  @override
  Widget build(BuildContext context) {
    final pal   = Palette.of(context);
    final pct   = agent.usagePercent;
    final color = pct >= 0.8
        ? AdT.red
        : pct >= 0.5
            ? AdT.amber
            : AdT.green;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: pal.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: pal.border)),
      child: Column(children: [
        Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  AdT.cyan.withOpacity(0.2), AdT.cyan.withOpacity(0.05)
                ]),
                borderRadius: BorderRadius.circular(11)),
            child: Center(
                child: Text(
              agent.companyName.isNotEmpty
                  ? agent.companyName[0]
                  : 'و',
              style: const TextStyle(
                  color: AdT.cyan,
                  fontSize: 16,
                  fontWeight: FontWeight.w700),
            )),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(agent.companyName,
                    style: TextStyle(
                        color: pal.textPrim,
                        fontSize: 14, fontWeight: FontWeight.w600)),
                Text(
                    Langadmin.s(context, 'appointmentInfo', {
                      'a': '${agent.totalAppointments}',
                      'c': '${agent.completedToday}'
                    }),
                    style:
                        TextStyle(color: pal.textSec, fontSize: 11)),
              ],
            ),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${agent.usedSlots}/${agent.allocatedSlots}',
                style: TextStyle(
                    color: color,
                    fontSize: 15, fontWeight: FontWeight.w800)),
            Text('slots',
                style: TextStyle(color: pal.textSec, fontSize: 10)),
          ]),
        ]),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
              value: pct,
              backgroundColor: pal.border,
              valueColor: AlwaysStoppedAnimation(color),
              minHeight: 5),
        ),
        const SizedBox(height: 6),
        Row(children: [
          _chip(
              Langadmin.s(context, 'readyContainers',
                  {'n': '${agent.containersReady}'}),
              AdT.blue),
          const Spacer(),
          _chip(
              Langadmin.s(context, 'usedPct', {'n': '${(pct * 100).toInt()}'}),
              color),
        ]),
      ]),
    );
  }

  Widget _chip(String l, Color c) => Container(
        padding:
            const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
            color: c.withOpacity(0.1),
            borderRadius: BorderRadius.circular(6)),
        child: Text(l,
            style:
                TextStyle(color: c, fontSize: 10, fontWeight: FontWeight.w600)),
      );
}

class _DriverCard extends StatelessWidget {
  final DriverStats driver;
  const _DriverCard({required this.driver});

  @override
  Widget build(BuildContext context) {
    final pal = Palette.of(context);
    final statusColor = driver.status == 'available'
        ? AdT.green
        : driver.status == 'busy'
            ? AdT.amber
            : pal.textSec;
    final scoreColor  = driver.score >= 85
        ? AdT.green
        : driver.score >= 65
            ? AdT.amber
            : AdT.red;

    final statusLabel = driver.status == 'available'
        ? Langadmin.s(context, 'driverAvailable')
        : driver.status == 'busy'
            ? Langadmin.s(context, 'driverBusy')
            : Langadmin.s(context, 'driverInactive');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: pal.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pal.border)),
      child: Row(children: [
        // Score Ring
        SizedBox(
          width: 44, height: 44,
          child: CustomPaint(
            painter: _MiniRingPainter(
                progress: driver.score / 100, color: scoreColor),
            child: Center(
                child: Text('${driver.score.toInt()}',
                    style: TextStyle(
                        color: scoreColor,
                        fontSize: 11, fontWeight: FontWeight.w800))),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(driver.name,
                  style: TextStyle(
                      color: pal.textPrim,
                      fontSize: 13, fontWeight: FontWeight.w600)),
              Text(driver.phone,
                  style:
                      TextStyle(color: pal.textSec, fontSize: 11)),
            ],
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6)),
            child: Text(statusLabel,
                style: TextStyle(
                    color: statusColor,
                    fontSize: 10, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 4),
          Text(
              Langadmin.s(context, 'completedCount',
                  {'n': '${driver.completedToday}'}),
              style: TextStyle(color: pal.textSec, fontSize: 10)),
        ]),
      ]),
    );
  }
}

class _LoadingRow extends StatelessWidget {
  final LoadingActivity loading;
  const _LoadingRow({required this.loading});

  @override
  Widget build(BuildContext context) {
    final pal = Palette.of(context);
    final h   = loading.loadedAt.hour.toString().padLeft(2, '0');
    final m   = loading.loadedAt.minute.toString().padLeft(2, '0');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: pal.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pal.border)),
      child: Row(children: [
        Container(
          width: 36, height: 36,
          decoration: BoxDecoration(
              color: AdT.amber.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.inventory_2_rounded,
              color: AdT.amber, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(loading.containerNo,
                  style: TextStyle(
                      color: pal.textPrim,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace')),
              Row(children: [
                Icon(Icons.person_outline_rounded,
                    color: pal.textSec, size: 11),
                const SizedBox(width: 3),
                Text(loading.driverName,
                    style: TextStyle(color: pal.textSec, fontSize: 10)),
                const SizedBox(width: 8),
                Icon(Icons.business_outlined, color: pal.textSec, size: 11),
                const SizedBox(width: 3),
                Text(loading.agentCompany,
                    style: TextStyle(color: pal.textSec, fontSize: 10)),
              ]),
            ],
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$h:$m',
              style: const TextStyle(
                  color: AdT.amber,
                  fontSize: 12, fontWeight: FontWeight.w700)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
                color: AdT.cyan.withOpacity(0.1),
                borderRadius: BorderRadius.circular(4)),
            child: Text(loading.containerSize,
                style: const TextStyle(
                    color: AdT.cyan,
                    fontSize: 9, fontWeight: FontWeight.w700)),
          ),
        ]),
      ]),
    );
  }
}

class _GateRow extends StatelessWidget {
  final GateActivity gate;
  const _GateRow({required this.gate});

  @override
  Widget build(BuildContext context) {
    final pal     = Palette.of(context);
    final isEntry = gate.eventType == 'entry';
    final color   = isEntry ? AdT.green : AdT.red;
    final h       = gate.eventTime.hour.toString().padLeft(2, '0');
    final m       = gate.eventTime.minute.toString().padLeft(2, '0');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
          color: pal.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pal.border)),
      child: Row(children: [
        Container(
          width: 32, height: 32,
          decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(9)),
          child: Icon(
              isEntry ? Icons.login_rounded : Icons.logout_rounded,
              color: color, size: 16),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(gate.truckPlate,
                  style: TextStyle(
                      color: pal.textPrim,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace')),
              Text(gate.driverName,
                  style: TextStyle(color: pal.textSec, fontSize: 11)),
            ],
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(Langadmin.s(context, isEntry ? 'entry' : 'exit'),
              style: TextStyle(
                  color: color, fontSize: 11, fontWeight: FontWeight.w600)),
          Text('$h:$m',
              style: TextStyle(color: pal.textSec, fontSize: 10)),
        ]),
      ]),
    );
  }
}

// ============================================================
//  SMALL WIDGETS
// ============================================================

class _MiniKPI extends StatelessWidget {
  final String label;
  final String value;
  final Color  color;
  const _MiniKPI(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) {
    final pal = Palette.of(context);
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
            color: color.withOpacity(0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withOpacity(0.15))),
        child: Column(children: [
          Text(value,
              style: TextStyle(
                  color: color, fontSize: 18, fontWeight: FontWeight.w900)),
          Text(label,
              style: TextStyle(color: pal.textSec, fontSize: 9),
              textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData   icon;
  final String     label;
  final String     sub;
  final Color      color;
  final VoidCallback onTap;
  const _ActionBtn({
    required this.icon, required this.label,
    required this.sub,  required this.color, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = Palette.of(context);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: color.withOpacity(0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: color.withOpacity(0.25))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 8),
              Text(label,
                  style: TextStyle(
                      color: color, fontSize: 12, fontWeight: FontWeight.w700)),
              Text(sub,
                  style: TextStyle(color: pal.textSec, fontSize: 10)),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================
//  PAINTERS
// ============================================================

class _GridPainter extends CustomPainter {
  final Color lineColor;
  const _GridPainter({required this.lineColor});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = lineColor
      ..strokeWidth = 0.5;
    const step = 40.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_GridPainter o) => o.lineColor != lineColor;
}

class _RadarPainter extends CustomPainter {
  final double progress;
  final Color  color;
  const _RadarPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 3;

    canvas.drawCircle(c, r, Paint()
      ..color = color.withOpacity(0.1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1);

    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2 + 2 * math.pi * progress,
      math.pi / 3,
      false,
      Paint()
        ..color = color.withOpacity(0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RadarPainter o) => o.progress != progress;
}

class _MiniRingPainter extends CustomPainter {
  final double progress;
  final Color  color;
  const _MiniRingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const borderColor = Color(0xFF1E2138);
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 4;
    canvas.drawCircle(c, r, Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2, 2 * math.pi * progress, false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_MiniRingPainter o) => o.progress != progress;
}

// ============================================================
//  LOADING / ERROR
// ============================================================

class _LoadingScreen extends StatelessWidget {
  const _LoadingScreen();

  @override
  Widget build(BuildContext context) {
    final pal = Palette.of(context);
    return Scaffold(
      backgroundColor: pal.bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(
                color: AdT.violet, strokeWidth: 2),
            const SizedBox(height: 16),
            Text(Langadmin.s(context, 'loadingDashboard'),
                style: TextStyle(color: pal.textSec, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _ErrorScreen extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorScreen({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final pal = Palette.of(context);
    return Scaffold(
      backgroundColor: pal.bg,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off_rounded, color: AdT.red, size: 52),
            const SizedBox(height: 16),
            Text(Langadmin.s(context, 'connectionFailed'),
                style: TextStyle(
                    color: pal.textPrim,
                    fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(Langadmin.s(context, 'retry')),
              style: ElevatedButton.styleFrom(
                  backgroundColor: AdT.violet,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 12)),
            ),
          ],
        ),
      ),
    );
  }
}
