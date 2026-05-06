// ============================================================
//  gate_screen_supa.dart — بوابة الميناء
//  ✅ ThemeProvider  — وضع فاتح / غامق
//  ✅ Responsive     — موبايل / تابلت / ديسكتوب
//  ✅ i18n           — العربية (RTL) / الفرنسية (LTR)
//  ✅ Camera QR Scan — mobile_scanner (موبايل + ويب + ديسكتوب)
//  Smart Port v2.0.0
// ============================================================
//
//  📦 pubspec.yaml — أضف هذه التبعية:
//      mobile_scanner: ^6.0.0
//
//  📱 Android — android/app/src/main/AndroidManifest.xml:
//      <uses-permission android:name="android.permission.CAMERA"/>
//
//  🍎 iOS — ios/Runner/Info.plist:
//      <key>NSCameraUsageDescription</key>
//      <string>مطلوب للمسح الضوئي لرموز QR</string>
//
//  🌐 Web — لا يحتاج إعداد إضافي
// ============================================================

import 'package:app_settings/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'dart:math' as math;

import '../../../core/config/themeprovider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/services/supabase_service.dart';
import '../../../shared/responsive/responsive.dart';
import '../../auth/AuthProvider.dart';


// ============================================================
//  COLORS — يتكيف مع الثيم
// ============================================================
class GT {
  final bool dark;
  const GT(this.dark);

// ── خلفيات وأسطح (Deep Emerald Noir Logic)
  Color get bg      => dark ? const Color(0xFF080F0F) : const Color(0xFFF9FBFB);
  Color get surface => dark ? const Color(0xFF0D1A1A) : const Color(0xFFFFFFFF);
  Color get card    => dark ? const Color(0xFF112020) : const Color(0xFFF1F5F5);
  Color get border  => dark ? const Color(0xFF1A3030) : const Color(0xFFE5E7EB);

// ── نصوص (تدرج الزمرد المريح)
  Color get textPrim => dark ? const Color(0xFFF0FDF4) : const Color(0xFF080F0F);
  Color get textSec  => dark ? const Color(0xFF6B7280) : const Color(0xFF6B7280);
  Color get textMid  => dark ? const Color(0xFF9CA3AF) : const Color(0xFF4B5563);

// ── ألوان ثابتة (Accent System)
  static const Color amber  = Color(0xFFF59E0B); // Amber متوازن
  static const Color green  = Color(0xFF10B981); // الزمرد الأساسي
  static const Color red    = Color(0xFFEF4444); // Red/Danger
  static const Color blue   = Color(0xFF34D399); // تم تحويل الأزرق إلى زمرد فاتح لخدمة الهوية
}

// ============================================================
//  ENUMS
// ============================================================
enum VerifyStatus  { idle, scanning, success, failed }
enum GateEventType { entry, exit }

// ============================================================
//  GATE SCREEN
// ============================================================
class GateScreen extends StatefulWidget {
  const GateScreen({super.key});
  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen>
    with TickerProviderStateMixin {

  VerifyStatus  _verifyStatus  = VerifyStatus.idle;
  VerifyResult? _verifyResult;
  GateEventType _selectedEvent = GateEventType.entry;

  PortCapacity?      _capacity;
  List<GateLogEntry> _logs      = [];
  bool _loadingLogs  = true;
  bool _isSubmitting = false;

  RealtimeChannel? _logsChannel;
  RealtimeChannel? _capacityChannel;

  late final AnimationController _scanCtrl;
  late final AnimationController _resultCtrl;
  late final Animation<double>   _resultAnim;
  late final AnimationController _pulseCtrl;
  late final Animation<double>   _pulseAnim;

  // ── QR / Camera ───────────────────────────────────────────
  /// الرمز الممسوح (يُستخدم بدلاً من _idController.text)
  String _scannedToken = '';

  /// وضع الإدخال: كاميرا أم يدوي
  bool _manualMode = false;
  final _manualController = TextEditingController();

  /// مشغّل الكاميرا
  late final MobileScannerController _cameraCtrl;

  /// حماية من المسح المتعدد
  bool _scanProcessing = false;

  // ── Helpers ───────────────────────────────────────────────
  GT get _c => GT(Provider.of<ThemeProvider>(context, listen: false).isDarkMode);

  String _tr(String key) {
    final lang = Provider.of<LocaleProvider>(context, listen: false)
        .locale.languageCode;
    return AppStrings.values[lang]?[key] ?? key;
  }

  // ── Init ──────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _initAnimations();
    _initCamera();
    _loadInitialData();
    _subscribeRealtime();
  }

  void _initAnimations() {
    _scanCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))..repeat();

    _resultCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 400));
    _resultAnim = CurvedAnimation(
        parent: _resultCtrl, curve: Curves.easeOut);

    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _pulseAnim = CurvedAnimation(
        parent: _pulseCtrl, curve: Curves.easeInOut);
  }

  void _initCamera() {
    _cameraCtrl = MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
      torchEnabled: false,
    );
  }

  Future<void> _loadInitialData() async {
    setState(() => _loadingLogs = true);
    final results = await Future.wait([
      GateService.fetchCapacity(),
      GateService.fetchTodayLogs(),
    ]);
    if (!mounted) return;
    setState(() {
      _capacity    = results[0] as PortCapacity?;
      _logs        = results[1] as List<GateLogEntry>;
      _loadingLogs = false;
    });
  }

  void _subscribeRealtime() {
    _logsChannel = GateService.listenToGateLogs((newEntry) {
      if (!mounted) return;
      setState(() => _logs.insert(0, newEntry));
    });
    _capacityChannel = GateService.listenToCapacity((newCap) {
      if (!mounted) return;
      setState(() => _capacity = newCap);
    });
  }

  @override
  void dispose() {
    _scanCtrl.dispose();
    _resultCtrl.dispose();
    _pulseCtrl.dispose();
    _manualController.dispose();
    _cameraCtrl.dispose();
    _logsChannel?.unsubscribe();
    _capacityChannel?.unsubscribe();
    super.dispose();
  }

  // ── On QR Detected (callback من mobile_scanner) ───────────
  void _onDetect(BarcodeCapture capture) async {
    if (_scanProcessing) return;
    final barcode = capture.barcodes.firstOrNull;
    final raw = barcode?.rawValue;
    if (raw == null || raw.trim().isEmpty) return;

    _scanProcessing = true;
    HapticFeedback.mediumImpact();          // اهتزاز عند الكشف
    await _cameraCtrl.stop();               // أوقف الكاميرا فوراً

    await _verifyScan(raw.trim());
    _scanProcessing = false;
  }

  // ── Verify QR ─────────────────────────────────────────────
  Future<void> _verifyScan(String token) async {
    if (token.trim().isEmpty) return;
    setState(() {
      _scannedToken = token.trim();
      _verifyStatus = VerifyStatus.scanning;
      _verifyResult = null;
    });
    _resultCtrl.reset();

    final result = await GateService.verifyQrToken(token.trim());
    if (!mounted) return;
    setState(() {
      _verifyResult = result;
      _verifyStatus = result.isValid
          ? VerifyStatus.success : VerifyStatus.failed;
    });
    _resultCtrl.forward();
  }

  // ── Confirm Event ─────────────────────────────────────────
  Future<void> _confirmEvent() async {
    if (_verifyResult == null || !_verifyResult!.isValid) return;
    setState(() => _isSubmitting = true);

    final success = await GateService.logGateEvent(
      appointmentId: _verifyResult!.appointmentId,
      eventType: _selectedEvent == GateEventType.entry ? 'entry' : 'exit',
      qrToken: _scannedToken,               // ← استخدام التوكن الممسوح
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (success) {
      _resetScan();
      _showSnackbar(
        _selectedEvent == GateEventType.entry
            ? _tr('gate_snack_entry_ok')
            : _tr('gate_snack_exit_ok'),
        GT.green,
        _selectedEvent == GateEventType.entry
            ? Icons.login_rounded : Icons.logout_rounded,
      );
    } else {
      _showSnackbar(_tr('gate_snack_fail'), GT.red,
          Icons.error_outline_rounded);
    }
  }

  void _resetScan() {
    setState(() {
      _verifyStatus  = VerifyStatus.idle;
      _verifyResult  = null;
      _scannedToken  = '';
      _manualMode    = false;
      _scanProcessing = false;
    });
    _resultCtrl.reset();
    _manualController.clear();
    // أعد تشغيل الكاميرا
    _cameraCtrl.start();
  }

  void _showSnackbar(String msg, Color color, IconData icon) {
    final c = _c;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(icon, color: c.bg, size: 18),
        const SizedBox(width: 8),
        Text(msg, style: TextStyle(
            color: c.bg, fontWeight: FontWeight.w700)),
      ]),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 3),
    ));
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  @override
  Widget build(BuildContext context) {
    final isDark   = context.watch<ThemeProvider>().isDarkMode;
    final isArabic = context.watch<LocaleProvider>().locale.languageCode == 'ar';
    final isDesk   = Responsive.isDesktop(context);
    final isTablet = Responsive.isTablet(context);
    final locale   = context.watch<LocaleProvider>().locale.languageCode;

    final c = GT(isDark);

    /// 🔹 محتوى أساسي (Mobile)
    Widget body = Column(
      children: [
        _buildLiveStats(c),
        _buildEventToggle(c),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: _verifyStatus == VerifyStatus.idle
                ? _buildIdleView(c)
                : _verifyStatus == VerifyStatus.scanning
                ? _buildScanningView(c)
                : _buildResultView(c),
          ),
        ),
      ],
    );

    /// 🔹 Tablet / Desktop layout
    if (isDesk || isTablet) {
      body = Row(
        children: [

          /// LEFT SIDE
          Expanded(
            flex: isDesk ? 3 : 2,
            child: Column(
              children: [
                _buildLiveStats(c),
                _buildEventToggle(c),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _verifyStatus == VerifyStatus.idle
                        ? _buildIdleView(c)
                        : _verifyStatus == VerifyStatus.scanning
                        ? _buildScanningView(c)
                        : _buildResultView(c),
                  ),
                ),
              ],
            ),
          ),

          /// Divider
          Container(width: 1, color: c.border),

          /// RIGHT SIDE (Logs)
          Expanded(
            flex: 2,
            child: Column(
              children: [
                const SizedBox(height: 16),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: _buildTodayLog(c),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    /// 🔥 Scaffold واحد فقط
    return Directionality(
      textDirection:
      isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: c.bg,

        /// ✅ AppBar الجديد
        appBar: buildAppBar(c, locale),

        body: SafeArea(child: body),
      ),
    );
  }
  // ── Header ────────────────────────────────────────────────
  PreferredSizeWidget buildAppBar(GT c, String locale) {
    final auth   = context.watch<AuthProvider>();
    final isDesk = Responsive.isDesktop(context);

    return AppBar(
      backgroundColor: c.surface,
      elevation: 0,
      toolbarHeight: isDesk ? 72 : 64,

      /// 🔹 يسار (Icon + Title)
      titleSpacing: 16,
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: GT.amber.withOpacity(0.15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: GT.amber.withOpacity(0.3)),
            ),
            child: const Icon(
              Icons.sensor_door_rounded,
              color: GT.amber,
              size: 20,
            ),
          ),

          const SizedBox(width: 10),

          /// نص مرن
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr('gate_title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: c.textPrim,
                    fontSize: isDesk ? 16 : 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    AnimatedBuilder(
                      animation: _pulseAnim,
                      builder: (_, __) => Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: GT.green.withOpacity(
                              0.5 + _pulseAnim.value * 0.5),
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        _tr('gate_realtime'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.textSec,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),

      /// 🔹 يمين (Actions)
      actions: [

        /// الساعة
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Center(
            child: _LiveClock(c: c),
          ),
        ),

        _iconBtn(
          icon: Icons.translate_rounded,
          color: c.textMid,
          tooltip: locale == 'ar' ? 'Français' : 'العربية',
          onTap: () =>
              context.read<LocaleProvider>().toggleLanguage(),
        ),

        _iconBtn(
          icon: isDesk
              ? Icons.light_mode_rounded
              : Icons.dark_mode_rounded,
          color: c.textMid,
          onTap: () =>
              context.read<ThemeProvider>().toggleTheme(),
        ),

        _iconBtn(
          icon: Icons.refresh_rounded,
          color: c.textMid,
          onTap: _loadInitialData,
        ),

        _iconBtn(
          icon: Icons.logout_rounded,
          color: c.textMid,
          onTap: () => auth.logout(),
        ),

        const SizedBox(width: 8),
      ],
    );
  }
  Widget _iconBtn({
    required IconData icon,
    required Color color,
    VoidCallback? onTap,
    String? tooltip,
  }) {
    return IconButton(
      icon: Icon(icon, size: 20, color: color),
      tooltip: tooltip,
      splashRadius: 20,
      onPressed: onTap,
    );
  }
  // ── Live Stats ────────────────────────────────────────────
  Widget _buildLiveStats(GT c) {
    final inside = (_capacity?.totalExits != null)
        ? (_logs.where((l) => l.eventType == 'entry').length -
           _logs.where((l) => l.eventType == 'exit').length)
        : 0;
    final available = _capacity?.availableSlots ?? 0;
    final total     = _logs.length;
    final hPad      = Responsive.isDesktop(context) ? 16.0 : 16.0;

    return Container(
      margin: EdgeInsets.fromLTRB(hPad, 14, hPad, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border)),
      child: Row(children: [
        _LiveStatItem(icon: Icons.local_shipping_rounded,
            label: _tr('gate_stat_inside'),
            value: '$inside', color: GT.blue),
        _GTDivider(c: c),
        _LiveStatItem(icon: Icons.grid_view_rounded,
            label: _tr('gate_stat_slots'),
            value: '$available', color: GT.amber),
        _GTDivider(c: c),
        _LiveStatItem(icon: Icons.swap_horiz_rounded,
            label: _tr('gate_stat_movement'),
            value: '$total', color: GT.green),
      ]),
    );
  }

  // ── Event Toggle ──────────────────────────────────────────
  Widget _buildEventToggle(GT c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border)),
        child: Row(children: [
          _ToggleBtn(
            label:    _tr('gate_entry'),
            icon:     Icons.login_rounded,
            selected: _selectedEvent == GateEventType.entry,
            color:    GT.green, c: c,
            onTap: () => setState(() =>
                _selectedEvent = GateEventType.entry)),
          _ToggleBtn(
            label:    _tr('gate_exit'),
            icon:     Icons.logout_rounded,
            selected: _selectedEvent == GateEventType.exit,
            color:    GT.red, c: c,
            onTap: () => setState(() =>
                _selectedEvent = GateEventType.exit)),
        ]),
      ),
    );
  }

  // ── Idle View — الكاميرا الحقيقية ─────────────────────────
  Widget _buildIdleView(GT c) {
    return SingleChildScrollView(
      key: const ValueKey('idle'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(children: [

        // ══════════════════════════════════════════════════════
        //  منطقة المسح بالكاميرا الحقيقية
        // ══════════════════════════════════════════════════════
        _CameraQrWidget(
          controller:  _cameraCtrl,
          onDetect:    _onDetect,
          scanCtrl:    _scanCtrl,
          c:           c,
          manualMode:  _manualMode,
          onToggleManual: () => setState(() => _manualMode = !_manualMode),
        ),

        const SizedBox(height: 12),

        // ══════════════════════════════════════════════════════
        //  الإدخال اليدوي — يظهر/يختفي بضغطة
        // ══════════════════════════════════════════════════════
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          child: _manualMode
              ? _buildManualInput(c)
              : const SizedBox.shrink(),
        ),

        const SizedBox(height: 18),

        // سجل اليوم (موبايل فقط)
        if (!Responsive.isTablet(context) && !Responsive.isDesktop(context))
          _buildTodayLog(c),
      ]),
    );
  }

  // ── Manual Input (Fallback) ───────────────────────────────
  Widget _buildManualInput(GT c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(_tr('gate_scan_manual'),
              style: TextStyle(color: c.textSec, fontSize: 12)),
        ),
        Row(children: [
          Expanded(child: Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.border)),
            child: TextField(
              controller: _manualController,
              style: TextStyle(color: c.textPrim,
                  fontSize: 14, fontFamily: 'monospace'),
              onSubmitted: _verifyScan,
              decoration: InputDecoration(
                hintText: _tr('gate_scan_hint'),
                hintStyle: TextStyle(color: c.textSec, fontSize: 13),
                prefixIcon: Icon(Icons.keyboard_rounded,
                    color: c.textSec, size: 18),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 14))))),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () => _verifyScan(_manualController.text),
            child: Container(
              width: 50, height: 50,
              decoration: BoxDecoration(
                color: GT.amber,
                borderRadius: BorderRadius.circular(12)),
              child: Icon(Icons.search_rounded,
                  color: _c.bg, size: 22))),
        ]),
      ],
    );
  }

  // ── Scanning View ─────────────────────────────────────────
  Widget _buildScanningView(GT c) {
    return Center(
      key: const ValueKey('scanning'),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        AnimatedBuilder(
          animation: _scanCtrl,
          builder: (_, __) => SizedBox(
            width: 130, height: 130,
            child: CustomPaint(
                painter: _SpinnerPainter(
                    progress: _scanCtrl.value, color: GT.amber),
                child: const Center(child: Icon(Icons.qr_code_2_rounded,
                    color: GT.amber, size: 48))))),
        const SizedBox(height: 24),
        Text(_tr('gate_scanning'),
            style: TextStyle(color: c.textPrim,
                fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Text(_tr('gate_wait'),
            style: TextStyle(color: c.textSec, fontSize: 13)),
      ]),
    );
  }

  // ── Result View ───────────────────────────────────────────
  Widget _buildResultView(GT c) {
    final r       = _verifyResult!;
    final isEntry = _selectedEvent == GateEventType.entry;

    return FadeTransition(
      key: const ValueKey('result'),
      opacity: _resultAnim,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.08), end: Offset.zero)
            .animate(_resultAnim),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          child: Column(children: [
            // بطاقة النتيجة
            Container(
              decoration: BoxDecoration(
                color: c.card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: (r.isValid ? GT.green : GT.red).withOpacity(0.4),
                  width: 1.5),
                boxShadow: [BoxShadow(
                  color: (r.isValid ? GT.green : GT.red).withOpacity(0.1),
                  blurRadius: 20, offset: const Offset(0, 6))]),
              child: Column(children: [
                // رأس
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: (r.isValid ? GT.green : GT.red).withOpacity(0.08),
                    borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(20))),
                  child: Row(children: [
                    Container(width: 50, height: 50,
                      decoration: BoxDecoration(
                        color: (r.isValid ? GT.green : GT.red)
                            .withOpacity(0.15),
                        shape: BoxShape.circle),
                      child: Icon(
                        r.isValid
                            ? Icons.verified_rounded
                            : Icons.cancel_rounded,
                        color: r.isValid ? GT.green : GT.red, size: 26)),
                    const SizedBox(width: 14),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.isValid
                              ? _tr('gate_valid')
                              : _tr('gate_invalid'),
                          style: TextStyle(
                            color: r.isValid ? GT.green : GT.red,
                            fontSize: 17, fontWeight: FontWeight.w800)),
                        if (!r.isValid && r.invalidReason != null)
                          Text(r.invalidReason!,
                              style: TextStyle(
                                  color: c.textSec, fontSize: 12)),
                      ])),
                  ])),

                // تفاصيل (فقط للمصرّح)
                if (r.isValid) ...[
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(children: [
                      _GTInfoRow(icon: Icons.person_rounded,
                          label: _tr('gate_row_driver'),
                          value: r.driverName, bold: true,
                          trailing: _ScoreChip(score: r.driverScore), c: c),
                      const SizedBox(height: 8),
                      _GTInfoRow(icon: Icons.phone_rounded,
                          label: _tr('gate_row_phone'),
                          value: r.driverPhone, c: c),
                      Divider(color: c.border, height: 20),
                      _GTInfoRow(icon: Icons.local_shipping_rounded,
                          label: _tr('gate_row_truck'),
                          value: r.truckPlate, amber: true, c: c),
                      const SizedBox(height: 8),
                      _GTInfoRow(icon: Icons.inventory_2_rounded,
                          label: _tr('gate_row_container'),
                          value: r.containerNo,
                          trailing: _SizeBadge(size: r.containerSize), c: c),
                      Divider(color: c.border, height: 20),
                      _GTInfoRow(icon: Icons.business_rounded,
                          label: _tr('gate_row_agent'),
                          value: r.agentCompany, c: c),
                    ])),

                  // نوع الحركة
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: (isEntry ? GT.green : GT.red).withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (isEntry ? GT.green : GT.red).withOpacity(0.2))),
                    child: Row(children: [
                      Icon(isEntry
                          ? Icons.login_rounded
                          : Icons.logout_rounded,
                          color: isEntry ? GT.green : GT.red, size: 18),
                      const SizedBox(width: 10),
                      Text(
                        isEntry
                            ? _tr('gate_truck_entry')
                            : _tr('gate_truck_exit'),
                        style: TextStyle(
                          color: isEntry ? GT.green : GT.red,
                          fontWeight: FontWeight.w600, fontSize: 13)),
                      const Spacer(),
                      Text(
                        isEntry
                            ? _tr('gate_slot_entry')
                            : _tr('gate_slot_exit'),
                        style: TextStyle(
                          color: isEntry ? c.textSec : GT.green,
                          fontSize: 11, fontWeight: FontWeight.w600)),
                    ])),
                ],
              ]),
            ),

            const SizedBox(height: 12),

            // أزرار
            if (r.isValid) ...[
              SizedBox(width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _confirmEvent,
                  icon: _isSubmitting
                      ? const SizedBox(width: 18, height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : Icon(isEntry
                          ? Icons.login_rounded
                          : Icons.logout_rounded, size: 20),
                  label: Text(
                    _isSubmitting
                        ? _tr('gate_saving')
                        : isEntry
                            ? _tr('gate_confirm_entry')
                            : _tr('gate_confirm_exit'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isEntry ? GT.green : GT.red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 0))),
              const SizedBox(height: 10),
            ],

            SizedBox(width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _resetScan,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(_tr('gate_new_scan')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: _c.textMid,
                  side: BorderSide(color: _c.border),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14))))),
          ]),
        ),
      ),
    );
  }

  // ── Today Log ─────────────────────────────────────────────
  Widget _buildTodayLog(GT c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(width: 4, height: 16,
            decoration: BoxDecoration(
              color: GT.amber, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Text(_tr('gate_log_title'),
              style: TextStyle(color: c.textPrim,
                  fontSize: 15, fontWeight: FontWeight.w700)),
          const Spacer(),
          GestureDetector(
            onTap: _loadInitialData,
            child: Icon(Icons.refresh_rounded,
                color: c.textSec, size: 18)),
        ]),
        const SizedBox(height: 10),
        if (_loadingLogs)
          Center(child: Padding(
            padding: const EdgeInsets.all(20),
            child: CircularProgressIndicator(
                color: GT.amber, strokeWidth: 2)))
        else if (_logs.isEmpty)
          Center(child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_tr('gate_no_logs'),
                style: TextStyle(color: c.textSec, fontSize: 13))))
        else
          ..._logs.map((log) => _LogItem(log: log)),
      ],
    );
  }

  // ── Nav item helper (GoRouter) ─────────────────────────────
  Widget _item(BuildContext context, String title,
      IconData icon, String route) {
    final isSelected =
        GoRouterState.of(context).matchedLocation == route;
    return InkWell(
      onTap: () => context.go(route),
      child: Container(
        color: isSelected
            ? Colors.blue.shade700 : Colors.transparent,
        padding: const EdgeInsets.symmetric(
            horizontal: 20, vertical: 15),
        child: Row(children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(width: 15),
          Text(title, style: const TextStyle(
              color: Colors.white, fontSize: 14)),
        ]),
      ),
    );
  }
}

// ============================================================
//  CAMERA QR WIDGET — قلب الشاشة الجديدة
// ============================================================
class _CameraQrWidget extends StatefulWidget {
  final MobileScannerController controller;
  final void Function(BarcodeCapture) onDetect;
  final AnimationController scanCtrl;
  final GT    c;
  final bool  manualMode;
  final VoidCallback onToggleManual;

  const _CameraQrWidget({
    required this.controller,
    required this.onDetect,
    required this.scanCtrl,
    required this.c,
    required this.manualMode,
    required this.onToggleManual,
  });

  @override
  State<_CameraQrWidget> createState() => _CameraQrWidgetState();
}

class _CameraQrWidgetState extends State<_CameraQrWidget> {
  bool _torchOn = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;

    return Container(
      width: double.infinity,
      height: 240,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: GT.amber.withOpacity(0.5), width: 1.5)),
      clipBehavior: Clip.hardEdge,
      child: Stack(children: [

        // ── معاينة الكاميرا الحقيقية ────────────────────────
        MobileScanner(
          controller: widget.controller,
          onDetect: widget.onDetect,
          errorBuilder: (context, error) =>
              _CameraErrorWidget(error: error, c: c),
        ),

        // ── خط المسح المتحرك ────────────────────────────────
        AnimatedBuilder(
          animation: widget.scanCtrl,
          builder: (_, __) => CustomPaint(
            size: const Size(double.infinity, 240),
            painter: _ScanBgPainter(progress: widget.scanCtrl.value)),
        ),

        // ── إطار التركيز ────────────────────────────────────
        Center(child: _ScanFrame()),

        // ── شريط أدوات الكاميرا (مصباح + تبديل الكاميرا) ───
        Positioned(
          top: 10, right: 10,
          child: Row(children: [
            // زر المصباح
            _CamBtn(
              icon: _torchOn
                  ? Icons.flashlight_off_rounded
                  : Icons.flashlight_on_rounded,
              color: _torchOn ? GT.amber : Colors.white70,
              onTap: () {
                widget.controller.toggleTorch();
                setState(() => _torchOn = !_torchOn);
              },
            ),
            const SizedBox(width: 8),
            // تبديل الكاميرا الأمامية/الخلفية
            _CamBtn(
              icon: Icons.flip_camera_ios_rounded,
              color: Colors.white70,
              onTap: () => widget.controller.switchCamera(),
            ),
          ]),
        ),

        // ── نص إرشادي ───────────────────────────────────────
        Positioned(
          bottom: 10, left: 0, right: 0,
          child: Column(children: [
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20)),
              child: Text(
                'وجّه الكاميرا نحو رمز QR',
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w500),
                textAlign: TextAlign.center)),
          ]),
        ),

        // ── زر الإدخال اليدوي (أسفل اليسار) ────────────────
        Positioned(
          bottom: 10, left: 10,
          child: GestureDetector(
            onTap: widget.onToggleManual,
            child: Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: widget.manualMode
                    ? GT.amber.withOpacity(0.9)
                    : Colors.black54,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                    color: widget.manualMode
                        ? GT.amber
                        : Colors.white30)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.keyboard_rounded, size: 14,
                    color: widget.manualMode
                        ? Colors.black : Colors.white70),
                const SizedBox(width: 5),
                Text('يدوي',
                    style: TextStyle(
                        fontSize: 11,
                        color: widget.manualMode
                            ? Colors.black : Colors.white70,
                        fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

// ── زر أداة الكاميرا ──────────────────────────────────────
class _CamBtn extends StatelessWidget {
  final IconData   icon;
  final Color      color;
  final VoidCallback onTap;
  const _CamBtn({required this.icon, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      width: 36, height: 36,
      decoration: BoxDecoration(
        color: Colors.black54,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white24)),
      child: Icon(icon, color: color, size: 18)));
}

// ── واجهة خطأ الكاميرا ────────────────────────────────────
class _CameraErrorWidget extends StatelessWidget {
  final MobileScannerException error;
  final GT c;
  const _CameraErrorWidget({required this.error, required this.c});


  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(Icons.videocam_off_rounded,
            color: GT.red, size: 40),
        const SizedBox(height: 12),
        Text(
          error.errorCode == MobileScannerErrorCode.permissionDenied
              ? 'لم يُمنح إذن الكاميرا\nافتح الإعدادات وامنح الإذن'
              : 'تعذّر تشغيل الكاميرا',
          style: const TextStyle(color: Colors.white70, fontSize: 13),
          textAlign: TextAlign.center),
        if (error.errorCode == MobileScannerErrorCode.permissionDenied) ...[
          const SizedBox(height: 12),
          TextButton(
            onPressed: () => AppSettings.openAppSettings(), // ← open_settings أو permission_handler
            child: const Text('فتح الإعدادات',
                style: TextStyle(color: GT.amber))),
        ],
      ])));
}

// ============================================================
//  REUSABLE WIDGETS  (بدون تغيير)
// ============================================================

class _LiveStatItem extends StatelessWidget {
  final IconData icon;
  final String   label;
  final String   value;
  final Color    color;
  const _LiveStatItem({
    required this.icon, required this.label,
    required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final c = GT(context.watch<ThemeProvider>().isDarkMode);
    return Expanded(child: Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: color, size: 13),
        const SizedBox(width: 4),
        Text(value, style: TextStyle(
            color: color, fontSize: 22, fontWeight: FontWeight.w800)),
      ]),
      const SizedBox(height: 2),
      Text(label, style: TextStyle(color: c.textSec, fontSize: 10),
          textAlign: TextAlign.center),
    ]));
  }
}

class _GTDivider extends StatelessWidget {
  final GT c;
  const _GTDivider({required this.c});
  @override
  Widget build(BuildContext context) =>
      Container(width: 1, height: 34, color: c.border);
}

class _ToggleBtn extends StatelessWidget {
  final String     label;
  final IconData   icon;
  final bool       selected;
  final Color      color;
  final GT         c;
  final VoidCallback onTap;

  const _ToggleBtn({
    required this.label,    required this.icon,
    required this.selected, required this.color,
    required this.c,        required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
    child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : Colors.transparent,
          borderRadius: BorderRadius.circular(11)),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon,
              color: selected ? color : c.textSec, size: 17),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(
            color: selected ? color : c.textSec,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            fontSize: 14)),
        ]))));
}

class _GTInfoRow extends StatelessWidget {
  final IconData icon;
  final String   label;
  final String   value;
  final GT       c;
  final bool     bold;
  final bool     amber;
  final Widget?  trailing;

  const _GTInfoRow({
    required this.icon, required this.label,
    required this.value, required this.c,
    this.bold = false, this.amber = false, this.trailing});

  @override
  Widget build(BuildContext context) => Row(children: [
    Icon(icon, color: c.textSec, size: 15),
    const SizedBox(width: 7),
    Text(label, style: TextStyle(color: c.textSec, fontSize: 12)),
    const SizedBox(width: 8),
    Expanded(child: Text(value,
      textAlign: TextAlign.end,
      style: TextStyle(
        color: amber ? GT.amber : c.textMid,
        fontSize: bold ? 15 : 13,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        fontFamily: amber ? 'monospace' : null))),
    if (trailing != null) ...[
      const SizedBox(width: 8), trailing!],
  ]);
}

class _ScoreChip extends StatelessWidget {
  final double score;
  const _ScoreChip({required this.score});
  @override
  Widget build(BuildContext context) {
    final color = score >= 85 ? GT.green
        : score >= 65 ? GT.amber : GT.red;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(6)),
      child: Text('${score.toInt()} ★', style: TextStyle(
          color: color, fontSize: 11, fontWeight: FontWeight.w700)));
  }
}

class _SizeBadge extends StatelessWidget {
  final String size;
  const _SizeBadge({required this.size});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: GT.amber.withOpacity(0.1),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: GT.amber.withOpacity(0.3))),
    child: Text(size, style: const TextStyle(
        color: GT.amber, fontSize: 11, fontWeight: FontWeight.w600)));
}

class _LogItem extends StatelessWidget {
  final GateLogEntry log;
  const _LogItem({required this.log});

  @override
  Widget build(BuildContext context) {
    final c       = GT(context.watch<ThemeProvider>().isDarkMode);
    final isEntry = log.eventType == 'entry';
    final color   = isEntry ? GT.green : GT.red;
    final h = log.eventTime.hour.toString().padLeft(2, '0');
    final m = log.eventTime.minute.toString().padLeft(2, '0');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border)),
      child: Row(children: [
        Container(width: 34, height: 34,
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(9)),
          child: Icon(
            isEntry ? Icons.login_rounded : Icons.logout_rounded,
            color: color, size: 16)),
        const SizedBox(width: 10),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(log.truckPlate, style: const TextStyle(
                color: GT.amber, fontSize: 13,
                fontWeight: FontWeight.w700, fontFamily: 'monospace')),
            Text(log.driverName,
                style: TextStyle(color: c.textSec, fontSize: 11)),
          ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$h:$m',
              style: TextStyle(color: c.textSec, fontSize: 11)),
          Text(isEntry
              ? context.tr('gate_log_entry')
              : context.tr('gate_log_exit'),
              style: TextStyle(
                  color: color, fontSize: 11,
                  fontWeight: FontWeight.w600)),
        ]),
      ]),
    );
  }
}

// ── Live Clock ─────────────────────────────────────────────
class _LiveClock extends StatefulWidget {
  final GT c;
  const _LiveClock({required this.c});
  @override
  State<_LiveClock> createState() => _LiveClockState();
}

class _LiveClockState extends State<_LiveClock> {
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      setState(() => _now = DateTime.now());
      return true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final h = _now.hour.toString().padLeft(2, '0');
    final m = _now.minute.toString().padLeft(2, '0');
    final s = _now.second.toString().padLeft(2, '0');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: widget.c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: widget.c.border)),
      child: Text('$h:$m:$s', style: const TextStyle(
          color: GT.amber, fontSize: 14,
          fontWeight: FontWeight.w700,
          fontFamily: 'monospace', letterSpacing: 1)));
  }
}

// ── Custom Painters ────────────────────────────────────────
class _ScanFrame extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 130, height: 130,
          child: CustomPaint(painter: _FramePainter()));
}

class _FramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = GT.amber ..strokeWidth = 3
      ..style = PaintingStyle.stroke ..strokeCap = StrokeCap.round;
    const l = 20.0;
    for (final pts in [
      [Offset(0, l), Offset.zero, Offset(l, 0)],
      [Offset(size.width - l, 0), Offset(size.width, 0),
        Offset(size.width, l)],
      [Offset(0, size.height - l), Offset(0, size.height),
        Offset(l, size.height)],
      [Offset(size.width - l, size.height),
        Offset(size.width, size.height),
        Offset(size.width, size.height - l)],
    ]) {
      canvas.drawPath(
        Path()..moveTo(pts[0].dx, pts[0].dy)
          ..lineTo(pts[1].dx, pts[1].dy)
          ..lineTo(pts[2].dx, pts[2].dy), p);
    }
  }
  @override bool shouldRepaint(_) => false;
}

class _ScanBgPainter extends CustomPainter {
  final double progress;
  const _ScanBgPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * progress;
    canvas.drawRect(
      Rect.fromLTWH(0, y - 40, size.width, 80),
      Paint()..shader = LinearGradient(
        begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [
          GT.amber.withOpacity(0),
          GT.amber.withOpacity(0.07),
          GT.amber.withOpacity(0),
        ]).createShader(
          Rect.fromLTWH(0, y - 40, size.width, 80)));
    canvas.drawLine(
      Offset(20, y), Offset(size.width - 20, y),
      Paint()..color = GT.amber.withOpacity(0.5)..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(_ScanBgPainter old) => old.progress != progress;
}

class _SpinnerPainter extends CustomPainter {
  final double progress;
  final Color  color;
  const _SpinnerPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 8;
    canvas.drawCircle(c, r, Paint()
      ..color = color.withOpacity(0.1)
      ..style = PaintingStyle.stroke ..strokeWidth = 4);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2 + 2 * math.pi * progress,
      math.pi * 0.7, false,
      Paint()..color = color..style = PaintingStyle.stroke
        ..strokeWidth = 4..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_SpinnerPainter o) => o.progress != progress;
}
