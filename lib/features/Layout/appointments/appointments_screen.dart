// ============================================================
//  appointments_screen.dart
//  Smart Port — شاشة إدارة المواعيد
//  ✅ يدعم: ThemeProvider | Responsive | العربية والفرنسية
// ============================================================

import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

// ── تعديل المسارات حسب هيكل مشروعك ──────────────────────
import '../../../core/config/themeprovider.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/services/appointments_service.dart';
import '../../../shared/responsive/responsive.dart';


// ============================================================
//  _Pal — ألوان ديناميكية حسب الثيم
// ============================================================
class _Pal {
  final bool dark;
  const _Pal(this.dark);

  static _Pal of(BuildContext ctx) =>
      _Pal(Provider.of<ThemeProvider>(ctx, listen: false).isDarkMode);

  // ── خلفيات ──────────────────────────────────────────────
// ── خلفيات وأسطح (Deep Emerald Noir)
  Color get bg         => dark ? const Color(0xFF080F0F) : const Color(0xFFF9FBFB);
  Color get surface    => dark ? const Color(0xFF0D1A1A) : const Color(0xFFFFFFFF);
  Color get card       => dark ? const Color(0xFF112020) : const Color(0xFFFFFFFF);
  Color get cardBorder => dark ? const Color(0xFF1A3030) : const Color(0xFFE5E7EB);

// ── نصوص (تدرج الزمرد الفاخر)
  Color get textPrim  => dark ? const Color(0xFFF0FDF4) : const Color(0xFF080F0F);
  Color get textSec   => dark ? const Color(0xFF6B7280) : const Color(0xFF6B7280);
  Color get textMuted => dark ? const Color(0xFF4B5563) : const Color(0xFF9CA3AF);

// ── ألوان التميز (Accent System)
  Color get accent     => const Color(0xFF10B981); // الزمرد الأساسي
  Color get accentGlow => const Color(0x3310B981); // توهج زمردي شفاف (20%)
}

// ============================================================
//  ألوان الحالات — ثابتة دائماً
// ============================================================
class _SC {
// ── ألوان الحالات (Status Colors) المتوافقة مع الهوية الزمردية
  static const Color pending    = Color(0xFFF59E0B); // Amber - للانتظار
  static const Color confirmed  = Color(0xFF10B981); // Emerald - للتأكيد
  static const Color rejected   = Color(0xFFEF4444); // Red - للرفض
  static const Color noResponse = Color(0xFF8B5CF6); // Purple - لعدم الرد
  static const Color completed  = Color(0xFF34D399); // Emerald Light - للإكمال (درجة أزهى)
  static const Color cancelled  = Color(0xFF6B7280); // Gray - للإلغاء
}

// ============================================================
//  StatusConfig — بدون label (اللابل يأتي من _T)
// ============================================================
class StatusConfig {
  final Color    color;
  final IconData icon;
  const StatusConfig(this.color, this.icon);
}

const Map<String, StatusConfig> kStatus = {
  'pending':     StatusConfig(_SC.pending,    Icons.hourglass_top_rounded),
  'confirmed':   StatusConfig(_SC.confirmed,  Icons.check_circle_rounded),
  'rejected':    StatusConfig(_SC.rejected,   Icons.cancel_rounded),
  'no_response': StatusConfig(_SC.noResponse, Icons.notifications_off_rounded),
  'completed':   StatusConfig(_SC.completed,  Icons.task_alt_rounded),
  'cancelled':   StatusConfig(_SC.cancelled,  Icons.block_rounded),
};

// ============================================================
//  _T — ترجمة عربي / فرنسي
// ============================================================
class _T {
  static String s(BuildContext ctx, String key, [Map<String, String>? p]) {
    final lang =
        Provider.of<LocaleProvider>(ctx, listen: false).locale.languageCode;
    String val = (_m[lang] ?? _m['ar']!)[key] ?? key;
    p?.forEach((k, v) => val = val.replaceAll('{$k}', v));
    return val;
  }

  /// تسمية حالة الموعد
  static String statusLabel(BuildContext ctx, String status) =>
      s(ctx, 'status_$status', {}) == 'status_$status'
          ? status
          : s(ctx, 'status_$status');

  static const Map<String, Map<String, String>> _m = {
    // ─── العربية ──────────────────────────────────────────
    'ar': {
      // حالات الموعد
      'status_pending'     : 'انتظار',
      'status_confirmed'   : 'مؤكد',
      'status_rejected'    : 'مرفوض',
      'status_no_response' : 'لا استجابة',
      'status_completed'   : 'مكتمل',
      'status_cancelled'   : 'ملغي',

      // Header
      'appTitle'           : 'إدارة المواعيد',

      // Stats bar
      'statAll'            : 'الكل',
      'statPending'        : 'انتظار',
      'statConfirmed'      : 'مؤكد',
      'statCompleted'      : 'مكتمل',
      'statRejected'       : 'مرفوض',
      'statNoResponse'     : 'لا استجابة',

      // Search
      'searchHint'         : 'بحث بالسائق، الوكيل، رقم الحاوية، QR...',

      // Filter chips
      'filterAll'          : 'الكل ({n})',

      // Cards
      'driver'             : 'السائق',
      'agent'              : 'الوكيل',
      'container'          : 'الحاوية',
      'containerUnset'     : 'غير محددة',
      'assignedTime'       : 'التعيين',
      'ratingLabel'        : 'تقييم: {n}',

      // Countdown
      'expired'            : 'منتهية',

      // Cancel
      'cancelAppt'         : 'إلغاء الموعد',
      'cancelConfirmTitle' : 'إلغاء الموعد',
      'cancelConfirmMsg'   : 'هل أنت متأكد من إلغاء هذا الموعد؟ لا يمكن التراجع.',
      'cancelSuccess'      : 'تم إلغاء الموعد بنجاح',
      'cancelFail'         : 'فشل الإلغاء: {e}',
      'cancel'             : 'إلغاء',
      'confirm'            : 'تأكيد',

      // States
      'loading'            : 'جارٍ تحميل المواعيد...',
      'loadError'          : 'حدث خطأ في التحميل',
      'retry'              : 'إعادة المحاولة',
      'noAppts'            : 'لا توجد مواعيد',
      'noApptsToday'       : 'لا توجد مواعيد لهذا اليوم',
      'noApptsStatus'      : 'لا توجد مواعيد بحالة "{s}"',

      // Details sheet
      'apptDetails'        : 'تفاصيل الموعد',
      'secApptData'        : 'بيانات الموعد',
      'secDriverAgent'     : 'السائق والوكيل',
      'secContainer'       : 'الحاوية',
      'secQr'              : 'رمز QR للبوابة',
      'secRejection'       : 'سبب الرفض',
      'fieldId'            : 'الرقم المرجعي',
      'fieldDate'          : 'التاريخ',
      'fieldAssignedAt'    : 'وقت التعيين',
      'fieldDeadline'      : 'مهلة التأكيد',
      'fieldDriver'        : 'السائق',
      'fieldDriverPhone'   : 'هاتف السائق',
      'fieldDriverScore'   : 'تقييم السائق',
      'fieldDriverScoreVal': '{n} / 100',
      'fieldAgentCompany'  : 'شركة الوكيل',
      'fieldContainerNo'   : 'رقم الحاوية',
      'fieldContainerSize' : 'الحجم',
      'fieldContainerStatus': 'حالة الحاوية',
      'fieldQrToken'       : 'QR Token',
      'fieldRejectionReason': 'السبب',
      'qrCopied'           : 'تم نسخ رمز QR',
      'na'                 : '—',
    },

    // ─── الفرنسية ─────────────────────────────────────────
    'fr': {
      // حالات الموعد
      'status_pending'     : 'En attente',
      'status_confirmed'   : 'Confirmé',
      'status_rejected'    : 'Rejeté',
      'status_no_response' : 'Sans réponse',
      'status_completed'   : 'Terminé',
      'status_cancelled'   : 'Annulé',

      // Header
      'appTitle'           : 'Gestion des RDV',

      // Stats bar
      'statAll'            : 'Tous',
      'statPending'        : 'Attente',
      'statConfirmed'      : 'Confirmé',
      'statCompleted'      : 'Terminé',
      'statRejected'       : 'Rejeté',
      'statNoResponse'     : 'Sans rép.',

      // Search
      'searchHint'         : 'Chercher chauffeur, agent, conteneur, QR...',

      // Filter chips
      'filterAll'          : 'Tous ({n})',

      // Cards
      'driver'             : 'Chauffeur',
      'agent'              : 'Agent',
      'container'          : 'Conteneur',
      'containerUnset'     : 'Non défini',
      'assignedTime'       : 'Assigné à',
      'ratingLabel'        : 'Score: {n}',

      // Countdown
      'expired'            : 'Expiré',

      // Cancel
      'cancelAppt'         : 'Annuler le RDV',
      'cancelConfirmTitle' : 'Annuler le rendez-vous',
      'cancelConfirmMsg'   : 'Confirmer l\'annulation de ce RDV ? Action irréversible.',
      'cancelSuccess'      : 'RDV annulé avec succès',
      'cancelFail'         : 'Échec de l\'annulation: {e}',
      'cancel'             : 'Annuler',
      'confirm'            : 'Confirmer',

      // States
      'loading'            : 'Chargement des RDV...',
      'loadError'          : 'Erreur de chargement',
      'retry'              : 'Réessayer',
      'noAppts'            : 'Aucun rendez-vous',
      'noApptsToday'       : 'Aucun rendez-vous pour ce jour',
      'noApptsStatus'      : 'Aucun RDV avec le statut "{s}"',

      // Details sheet
      'apptDetails'        : 'Détails du RDV',
      'secApptData'        : 'Données du RDV',
      'secDriverAgent'     : 'Chauffeur & Agent',
      'secContainer'       : 'Conteneur',
      'secQr'              : 'Code QR portail',
      'secRejection'       : 'Motif du rejet',
      'fieldId'            : 'Référence',
      'fieldDate'          : 'Date',
      'fieldAssignedAt'    : 'Heure d\'assignation',
      'fieldDeadline'      : 'Délai de confirmation',
      'fieldDriver'        : 'Chauffeur',
      'fieldDriverPhone'   : 'Tél. chauffeur',
      'fieldDriverScore'   : 'Score chauffeur',
      'fieldDriverScoreVal': '{n} / 100',
      'fieldAgentCompany'  : 'Société agent',
      'fieldContainerNo'   : 'N° conteneur',
      'fieldContainerSize' : 'Taille',
      'fieldContainerStatus': 'État conteneur',
      'fieldQrToken'       : 'QR Token',
      'fieldRejectionReason': 'Motif',
      'qrCopied'           : 'Code QR copié',
      'na'                 : '—',
    },
  };
}

// ============================================================
//  SCREEN
// ============================================================
class AppointmentsScreen extends StatefulWidget {
  const AppointmentsScreen({super.key});

  @override
  State<AppointmentsScreen> createState() => _AppointmentsScreenState();
}

class _AppointmentsScreenState extends State<AppointmentsScreen>
    with TickerProviderStateMixin {

  final _service    = AppointmentsService();
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();

  List<Map<String, dynamic>> _all      = [];
  List<Map<String, dynamic>> _filtered = [];
  String   _selectedStatus = 'all';
  bool     _loading        = true;
  String?  _error;
  DateTime _selectedDate   = DateTime.now();

  Map<String, int>   _stats = {};
  StreamSubscription? _realtimeSub;
  Timer?              _countdownTimer;

  late AnimationController _pulseCtrl;
  late Animation<double>   _pulseAnim;

  @override
  void initState() {
    super.initState();

    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(seconds: 2))
      ..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.4, end: 1.0).animate(
        CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));

    _loadAppointments();
    _subscribeRealtime();
    _startCountdown();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    _realtimeSub?.cancel();
    _countdownTimer?.cancel();
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _service.dispose();
    super.dispose();
  }

  // ── Data ──────────────────────────────────────────────────
  Future<void> _loadAppointments() async {
    setState(() { _loading = true; _error = null; });
    try {
      final data = await _service.fetchAppointments(date: _selectedDate);
      _computeStats(data);
      setState(() { _all = data; _loading = false; });
      _applyFilters();
    } catch (e) {
      setState(() { _error = e.toString(); _loading = false; });
    }
  }

  void _computeStats(List<Map<String, dynamic>> data) {
    final s = <String, int>{};
    for (final a in data) {
      final st = a['status'] as String? ?? 'unknown';
      s[st] = (s[st] ?? 0) + 1;
    }
    setState(() => _stats = s);
  }

  void _subscribeRealtime() {
    _realtimeSub = _service.listenAppointments().listen((data) {
      _computeStats(data);
      setState(() => _all = data);
      _applyFilters();
    });
  }

  void _startCountdown() {
    _countdownTimer =
        Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  void _applyFilters() {
    final q = _searchCtrl.text.trim().toLowerCase();
    setState(() {
      _filtered = _all.where((a) {
        final matchStatus = _selectedStatus == 'all' ||
            a['status'] == _selectedStatus;
        final matchSearch = q.isEmpty ||
            (a['driver_name']   ?? '').toLowerCase().contains(q) ||
            (a['agent_company'] ?? '').toLowerCase().contains(q) ||
            (a['container_no']  ?? '').toLowerCase().contains(q) ||
            (a['qr_token']      ?? '').toLowerCase().contains(q);
        return matchStatus && matchSearch;
      }).toList();
    });
  }

  Future<void> _pickDate() async {
    final locale = context.read<LocaleProvider>().locale.languageCode;
    final pal    = _Pal.of(context);

    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      locale: Locale(locale),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.dark(
            primary: pal.accent,
            surface: pal.card,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      _selectedDate = picked;
      _loadAppointments();
    }
  }

  Future<void> _cancelAppointment(String id) async {
    final confirm = await _showConfirmDialog(
      _T.s(context, 'cancelConfirmTitle'),
      _T.s(context, 'cancelConfirmMsg'),
      Icons.cancel_rounded,
      _SC.rejected,
    );
    if (!confirm) return;
    try {
      await _service.cancelAppointment(id);
      _showSnack(_T.s(context, 'cancelSuccess'), _SC.confirmed);
    } catch (e) {
      _showSnack(_T.s(context, 'cancelFail', {'e': '$e'}), _SC.rejected);
    }
  }

  Future<bool> _showConfirmDialog(
      String title, String msg, IconData icon, Color color) async {
    final pal = _Pal.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: pal.card,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
            title: Row(children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 8),
              Text(title,
                  style:
                      TextStyle(color: pal.textPrim, fontSize: 16)),
            ]),
            content: Text(msg,
                style: TextStyle(color: pal.textSec, fontSize: 14)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(_T.s(context, 'cancel'),
                    style: TextStyle(color: pal.textSec)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: color),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(_T.s(context, 'confirm'),
                    style: const TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ) ??
        false;
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: const TextStyle(color: Colors.white)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));
  }

  void _showAppointmentDetails(Map<String, dynamic> appt) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AppointmentDetailsSheet(
        appointment: appt,
        onCancel: () {
          Navigator.pop(context);
          _cancelAppointment(appt['id']);
        },
      ),
    );
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark  = context.watch<ThemeProvider>().isDarkMode;
    final locale  = context.watch<LocaleProvider>().locale.languageCode;
    final isRtl   = locale == 'ar';
    final pal     = _Pal(isDark);

    final isMobile  = Responsive.isMobile(context);
    final isTablet  = Responsive.isTablet(context);

    return Directionality(
      textDirection: isRtl ? ui.TextDirection.rtl : ui.TextDirection.ltr,
      child: Scaffold(
        backgroundColor: pal.bg,
        body: SafeArea(
          child: Column(children: [
            _buildHeader(pal, locale, isDark, isMobile),
            _buildStatsBar(pal, locale, isMobile),
            _buildFilters(pal, locale, isMobile, isTablet),
            Expanded(child: _buildBody(pal, locale, isMobile, isTablet)),
          ]),
        ),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────
  Widget _buildHeader(
      _Pal pal, String locale, bool isDark, bool isMobile) {
    final hPad = isMobile ? 12.0 : 20.0;

    return Container(
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 12),
      decoration: BoxDecoration(
        color: pal.surface,
        border: Border(
            bottom: BorderSide(color: pal.cardBorder)),
      ),
      child: Row(children: [
        // Back
        IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: pal.textSec, size: 20),
          onPressed: () => Navigator.maybePop(context),
        ),
        const SizedBox(width: 4),
        // Title + date
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_T.s(context, 'appTitle'),
                  style: TextStyle(
                      color: pal.textPrim,
                      fontSize: isMobile ? 18 : 22,
                      fontWeight: FontWeight.bold)),
              Text(
                DateFormat(
                  locale == 'ar'
                      ? 'EEEE، d MMMM yyyy'
                      : 'EEEE d MMMM yyyy',
                  locale,
                ).format(_selectedDate),
                style: TextStyle(color: pal.textSec, fontSize: 12),
              ),
            ],
          ),
        ),
        // Lang toggle
        _IconBtn(
          icon: Icons.translate_rounded,
          onTap: () => context.read<LocaleProvider>().toggleLanguage(),
          color: pal.textSec,
        ),
        const SizedBox(width: 6),
        // Theme toggle
        _IconBtn(
          icon: isDark
              ? Icons.light_mode_rounded
              : Icons.dark_mode_rounded,
          onTap: () => context.read<ThemeProvider>().toggleTheme(),
          color: pal.textSec,
        ),
        const SizedBox(width: 6),
        // Date picker
        _IconBtn(
          icon: Icons.calendar_month_rounded,
          onTap: _pickDate,
          color: pal.accent,
        ),
        const SizedBox(width: 6),
        // Refresh
        _IconBtn(
          icon: Icons.refresh_rounded,
          onTap: _loadAppointments,
          color: pal.textSec,
        ),
        const SizedBox(width: 6),
        // Realtime dot
        AnimatedBuilder(
          animation: _pulseAnim,
          builder: (_, __) => Container(
            width: 8, height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _SC.confirmed.withOpacity(_pulseAnim.value),
            ),
          ),
        ),
      ]),
    );
  }

  // ── Stats Bar ─────────────────────────────────────────────
  Widget _buildStatsBar(_Pal pal, String locale, bool isMobile) {
    final total     = _all.length;
    final statItems = [
      (_T.s(context, 'statAll'),        total,                       pal.accent),
      (_T.s(context, 'statPending'),    _stats['pending']     ?? 0,  _SC.pending),
      (_T.s(context, 'statConfirmed'),  _stats['confirmed']   ?? 0,  _SC.confirmed),
      (_T.s(context, 'statCompleted'),  _stats['completed']   ?? 0,  _SC.completed),
      (_T.s(context, 'statRejected'),   _stats['rejected']    ?? 0,  _SC.rejected),
      (_T.s(context, 'statNoResponse'), _stats['no_response'] ?? 0,  _SC.noResponse),
    ];

    return Container(
      height: 68,
      color: pal.surface,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        itemCount: statItems.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (label, count, color) = statItems[i];
          return _StatChip(label: label, count: count, color: color);
        },
      ),
    );
  }

  // ── Filters ───────────────────────────────────────────────
  Widget _buildFilters(
      _Pal pal, String locale, bool isMobile, bool isTablet) {
    final hPad = isMobile ? 16.0 : isTablet ? 24.0 : 32.0;

    return Container(
      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 10),
      decoration: BoxDecoration(
        color: pal.surface,
        border: Border(bottom: BorderSide(color: pal.cardBorder)),
      ),
      child: Column(children: [
        // Search field
        TextField(
          controller: _searchCtrl,
          onChanged: (_) => _applyFilters(),
          style: TextStyle(color: pal.textPrim, fontSize: 14),
          decoration: InputDecoration(
            hintText: _T.s(context, 'searchHint'),
            hintStyle:
                TextStyle(color: pal.textMuted, fontSize: 13),
            prefixIcon: Icon(Icons.search_rounded,
                color: pal.textMuted, size: 20),
            suffixIcon: _searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: Icon(Icons.clear_rounded,
                        color: pal.textMuted, size: 18),
                    onPressed: () {
                      _searchCtrl.clear();
                      _applyFilters();
                    },
                  )
                : null,
            filled: true,
            fillColor: pal.card,
            contentPadding: const EdgeInsets.symmetric(
                vertical: 10, horizontal: 16),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pal.cardBorder)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: pal.cardBorder)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide:
                    BorderSide(color: pal.accent, width: 1.5)),
          ),
        ),
        const SizedBox(height: 10),
        // Status filter tabs
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              _FilterTab(
                label: _T.s(context, 'filterAll',
                    {'n': '${_all.length}'}),
                value: 'all',
                selected: _selectedStatus == 'all',
                color: pal.accent,
                onTap: () {
                  setState(() => _selectedStatus = 'all');
                  _applyFilters();
                },
              ),
              ...kStatus.entries.map((e) => _FilterTab(
                    label:
                        '${_T.statusLabel(context, e.key)} (${_stats[e.key] ?? 0})',
                    value: e.key,
                    selected: _selectedStatus == e.key,
                    color: e.value.color,
                    onTap: () {
                      setState(
                          () => _selectedStatus = e.key);
                      _applyFilters();
                    },
                  )),
            ],
          ),
        ),
      ]),
    );
  }

  // ── Body ──────────────────────────────────────────────────
  Widget _buildBody(
      _Pal pal, String locale, bool isMobile, bool isTablet) {
    if (_loading) return _buildLoading(pal);
    if (_error != null) return _buildError(pal);
    if (_filtered.isEmpty) return _buildEmpty(pal);
    return _buildList(pal, isMobile, isTablet);
  }

  Widget _buildLoading(_Pal pal) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircularProgressIndicator(color: pal.accent),
          const SizedBox(height: 16),
          Text(_T.s(context, 'loading'),
              style: TextStyle(color: pal.textSec)),
        ]),
      );

  Widget _buildError(_Pal pal) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.error_outline_rounded,
              color: _SC.rejected, size: 52),
          const SizedBox(height: 16),
          Text(_T.s(context, 'loadError'),
              style: TextStyle(
                  color: pal.textPrim, fontSize: 16)),
          const SizedBox(height: 8),
          Text(_error!,
              style: TextStyle(color: pal.textSec, fontSize: 12),
              textAlign: TextAlign.center),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: pal.accent),
            icon: const Icon(Icons.refresh_rounded,
                color: Colors.white),
            label: Text(_T.s(context, 'retry'),
                style: const TextStyle(color: Colors.white)),
            onPressed: _loadAppointments,
          ),
        ]),
      );

  Widget _buildEmpty(_Pal pal) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.event_busy_rounded,
              color: pal.textMuted.withOpacity(0.4), size: 72),
          const SizedBox(height: 16),
          Text(_T.s(context, 'noAppts'),
              style: TextStyle(
                  color: pal.textSec,
                  fontSize: 16,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            _selectedStatus != 'all'
                ? _T.s(context, 'noApptsStatus', {
                    's': _T.statusLabel(context, _selectedStatus)
                  })
                : _T.s(context, 'noApptsToday'),
            style: TextStyle(color: pal.textMuted, fontSize: 13),
          ),
        ]),
      );

  Widget _buildList(_Pal pal, bool isMobile, bool isTablet) {
    final hPad = isMobile ? 16.0 : isTablet ? 24.0 : 40.0;

    // On desktop: show list centered with max width
    final list = RefreshIndicator(
      color: pal.accent,
      backgroundColor: pal.card,
      onRefresh: _loadAppointments,
      child: Responsive.isDesktop(context)
          ? ListView.builder(
              controller: _scrollCtrl,
              padding:
                  EdgeInsets.fromLTRB(hPad, 12, hPad, 80),
              itemCount: _filtered.length,
              itemBuilder: (_, i) => Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: _AppointmentCard(
                    appointment: _filtered[i],
                    onTap: () =>
                        _showAppointmentDetails(_filtered[i]),
                    onCancel: () =>
                        _cancelAppointment(_filtered[i]['id']),
                  ),
                ),
              ),
            )
          : ListView.builder(
              controller: _scrollCtrl,
              padding:
                  EdgeInsets.fromLTRB(hPad, 12, hPad, 80),
              itemCount: _filtered.length,
              itemBuilder: (_, i) => _AppointmentCard(
                appointment: _filtered[i],
                onTap: () => _showAppointmentDetails(_filtered[i]),
                onCancel: () =>
                    _cancelAppointment(_filtered[i]['id']),
              ),
            ),
    );

    return list;
  }
}

// ============================================================
//  APPOINTMENT CARD
// ============================================================
class _AppointmentCard extends StatelessWidget {
  final Map<String, dynamic> appointment;
  final VoidCallback          onTap;
  final VoidCallback          onCancel;

  const _AppointmentCard({
    required this.appointment,
    required this.onTap,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final pal    = _Pal.of(context);
    final a      = appointment;
    final status = a['status'] as String? ?? 'pending';
    final cfg    = kStatus[status] ?? kStatus['pending']!;

    final deadline  = a['confirm_deadline'] != null
        ? DateTime.tryParse(a['confirm_deadline'])
        : null;
    final isPending  = status == 'pending';
    final remaining  =
        deadline != null ? deadline.difference(DateTime.now()) : Duration.zero;
    final isExpiring = isPending &&
        remaining.inSeconds < 30 &&
        remaining.inSeconds > 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: pal.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isExpiring
                ? _SC.rejected.withOpacity(0.6)
                : cfg.color.withOpacity(0.25),
            width: isExpiring ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: cfg.color.withOpacity(0.06),
              blurRadius: 12, offset: const Offset(0, 4),
            )
          ],
        ),
        child: Column(children: [
          // ── Top bar ──
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cfg.color.withOpacity(0.08),
              borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(13)),
              border: Border(
                  bottom:
                      BorderSide(color: cfg.color.withOpacity(0.15))),
            ),
            child: Row(children: [
              Icon(cfg.icon, color: cfg.color, size: 16),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                    color: cfg.color.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(
                    _T.statusLabel(context, status),
                    style: TextStyle(
                        color: cfg.color,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
              ),
              const Spacer(),
              if (isPending && deadline != null)
                _CountdownBadge(remaining: remaining),
              const SizedBox(width: 8),
              Text(
                '#${(a['id'] as String).substring(0, 6).toUpperCase()}',
                style: TextStyle(
                    color: pal.textMuted, fontSize: 11),
              ),
            ]),
          ),

          // ── Content ──
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Expanded(
                  child: _InfoBlock(
                    icon: Icons.person_rounded,
                    label: _T.s(context, 'driver'),
                    value: a['driver_name'] ?? _T.s(context, 'na'),
                    sub: _T.s(context, 'ratingLabel',
                        {'n': '${a['driver_score'] ?? _T.s(context, 'na')}'}),
                    color: pal.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _InfoBlock(
                    icon: Icons.business_rounded,
                    label: _T.s(context, 'agent'),
                    value: a['agent_company'] ?? _T.s(context, 'na'),
                    color: _SC.confirmed,
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: _InfoBlock(
                    icon: Icons.inventory_2_rounded,
                    label: _T.s(context, 'container'),
                    value: a['container_no'] ??
                        _T.s(context, 'containerUnset'),
                    sub: a['container_size'] ?? '',
                    color: _SC.pending,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _InfoBlock(
                    icon: Icons.schedule_rounded,
                    label: _T.s(context, 'assignedTime'),
                    value: a['assigned_at'] != null
                        ? DateFormat('HH:mm:ss').format(
                            DateTime.parse(a['assigned_at'])
                                .toLocal())
                        : _T.s(context, 'na'),
                    color: _SC.noResponse,
                  ),
                ),
              ]),

              // QR Token
              if (status == 'confirmed' &&
                  a['qr_token'] != null) ...[
                const SizedBox(height: 10),
                _QrTokenRow(token: a['qr_token']),
              ],

              // Rejection reason
              if (status == 'rejected' &&
                  a['rejection_reason'] != null) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: _SC.rejected.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: _SC.rejected.withOpacity(0.2)),
                  ),
                  child: Row(children: [
                    const Icon(Icons.info_outline_rounded,
                        color: _SC.rejected, size: 14),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(a['rejection_reason'],
                          style: const TextStyle(
                              color: _SC.rejected, fontSize: 12)),
                    ),
                  ]),
                ),
              ],
            ]),
          ),

          // ── Cancel action ──
          if (status == 'pending' || status == 'confirmed')
            Padding(
              padding:
                  const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Row(children: [
                const Spacer(),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: _SC.rejected,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(
                          color: _SC.rejected.withOpacity(0.3)),
                    ),
                  ),
                  icon: const Icon(Icons.cancel_outlined, size: 16),
                  label: Text(_T.s(context, 'cancel'),
                      style: const TextStyle(fontSize: 14)),
                  onPressed: onCancel,
                ),
              ]),
            ),
        ]),
      ),
    );
  }
}

// ============================================================
//  COUNTDOWN BADGE
// ============================================================
class _CountdownBadge extends StatelessWidget {
  final Duration remaining;
  const _CountdownBadge({required this.remaining});

  @override
  Widget build(BuildContext context) {
    final isRed     = remaining.inSeconds < 30;
    final isExpired = remaining.isNegative;
    final color = isExpired
        ? _SC.cancelled
        : isRed
            ? _SC.rejected
            : _SC.pending;

    final text = isExpired
        ? _T.s(context, 'expired')
        : '${remaining.inMinutes.toString().padLeft(2, '0')}:'
            '${(remaining.inSeconds % 60).toString().padLeft(2, '0')}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.4)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.timer_outlined, color: color, size: 12),
        const SizedBox(width: 4),
        Text(text,
            style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                fontFeatures: const [FontFeature.tabularFigures()])),
      ]),
    );
  }
}

// ============================================================
//  INFO BLOCK
// ============================================================
class _InfoBlock extends StatelessWidget {
  final IconData icon;
  final String   label;
  final String   value;
  final String?  sub;
  final Color    color;

  const _InfoBlock({
    required this.icon,
    required this.label,
    required this.value,
    this.sub,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final pal = _Pal.of(context);
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8)),
        child: Icon(icon, color: color, size: 14),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(
                    color: pal.textMuted, fontSize: 10)),
            Text(value,
                style: TextStyle(
                    color: pal.textPrim,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
            if (sub != null && sub!.isNotEmpty)
              Text(sub!,
                  style: TextStyle(
                      color: pal.textSec, fontSize: 11)),
          ],
        ),
      ),
    ]);
  }
}

// ============================================================
//  QR TOKEN ROW
// ============================================================
class _QrTokenRow extends StatelessWidget {
  final String token;
  const _QrTokenRow({required this.token});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Clipboard.setData(ClipboardData(text: token));
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(_T.s(context, 'qrCopied')),
          backgroundColor: _SC.confirmed,
          duration: const Duration(seconds: 2),
        ));
      },
      child: Container(
        padding: const EdgeInsets.symmetric(
            horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: _SC.confirmed.withOpacity(0.07),
          borderRadius: BorderRadius.circular(8),
          border:
              Border.all(color: _SC.confirmed.withOpacity(0.2)),
        ),
        child: Row(children: [
          const Icon(Icons.qr_code_rounded,
              color: _SC.confirmed, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(token,
                style: const TextStyle(
                    color: _SC.confirmed,
                    fontSize: 11,
                    fontFamily: 'monospace'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          const Icon(Icons.copy_rounded,
              color: _SC.confirmed, size: 14),
        ]),
      ),
    );
  }
}

// ============================================================
//  APPOINTMENT DETAILS BOTTOM SHEET
// ============================================================
class _AppointmentDetailsSheet extends StatelessWidget {
  final Map<String, dynamic> appointment;
  final VoidCallback          onCancel;

  const _AppointmentDetailsSheet({
    required this.appointment,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final pal    = _Pal.of(context);
    final a      = appointment;
    final status = a['status'] as String? ?? 'pending';
    final cfg    = kStatus[status] ?? kStatus['pending']!;

    return DraggableScrollableSheet(
      initialChildSize: 0.65,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      builder: (_, ctrl) => Container(
        decoration: BoxDecoration(
          color: pal.surface,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(children: [
          // Handle
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 4),
            width: 40, height: 4,
            decoration: BoxDecoration(
                color: pal.cardBorder,
                borderRadius: BorderRadius.circular(2)),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Row(children: [
              Icon(cfg.icon, color: cfg.color, size: 20),
              const SizedBox(width: 10),
              Text(_T.s(context, 'apptDetails'),
                  style: TextStyle(
                      color: pal.textPrim,
                      fontSize: 17,
                      fontWeight: FontWeight.bold)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                    color: cfg.color.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(_T.statusLabel(context, status),
                    style: TextStyle(
                        color: cfg.color,
                        fontSize: 12,
                        fontWeight: FontWeight.bold)),
              ),
            ]),
          ),
          Divider(height: 1, color: pal.cardBorder),
          // Details list
          Expanded(
            child: ListView(
              controller: ctrl,
              padding: const EdgeInsets.all(20),
              children: [
                _DetailSection(title: _T.s(context, 'secApptData'), items: [
                  (_T.s(context, 'fieldId'),
                      a['id'] ?? _T.s(context, 'na'),
                      Icons.tag_rounded),
                  (_T.s(context, 'fieldDate'),
                      a['slot_date'] ?? _T.s(context, 'na'),
                      Icons.calendar_today_rounded),
                  (_T.s(context, 'fieldAssignedAt'),
                      _fmt(a['assigned_at']),
                      Icons.schedule_rounded),
                  (_T.s(context, 'fieldDeadline'),
                      _fmt(a['confirm_deadline']),
                      Icons.timer_rounded),
                ]),
                const SizedBox(height: 16),
                _DetailSection(title: _T.s(context, 'secDriverAgent'), items: [
                  (_T.s(context, 'fieldDriver'),
                      a['driver_name'] ?? _T.s(context, 'na'),
                      Icons.person_rounded),
                  (_T.s(context, 'fieldDriverPhone'),
                      a['driver_phone'] ?? _T.s(context, 'na'),
                      Icons.phone_rounded),
                  (_T.s(context, 'fieldDriverScore'),
                      _T.s(context, 'fieldDriverScoreVal',
                          {'n': '${a['driver_score'] ?? _T.s(context, 'na')}'}),
                      Icons.star_rounded),
                  (_T.s(context, 'fieldAgentCompany'),
                      a['agent_company'] ?? _T.s(context, 'na'),
                      Icons.business_rounded),
                ]),
                const SizedBox(height: 16),
                _DetailSection(title: _T.s(context, 'secContainer'), items: [
                  (_T.s(context, 'fieldContainerNo'),
                      a['container_no'] ??
                          _T.s(context, 'containerUnset'),
                      Icons.inventory_2_rounded),
                  (_T.s(context, 'fieldContainerSize'),
                      a['container_size'] ?? _T.s(context, 'na'),
                      Icons.straighten_rounded),
                  (_T.s(context, 'fieldContainerStatus'),
                      a['container_status'] ?? _T.s(context, 'na'),
                      Icons.info_rounded),
                ]),
                if (a['qr_token'] != null) ...[
                  const SizedBox(height: 16),
                  _DetailSection(title: _T.s(context, 'secQr'), items: [
                    (_T.s(context, 'fieldQrToken'),
                        a['qr_token'],
                        Icons.qr_code_rounded),
                  ]),
                ],
                if (a['rejection_reason'] != null) ...[
                  const SizedBox(height: 16),
                  _DetailSection(title: _T.s(context, 'secRejection'), items: [
                    (_T.s(context, 'fieldRejectionReason'),
                        a['rejection_reason'],
                        Icons.info_outline_rounded),
                  ]),
                ],
                const SizedBox(height: 20),
                if (status == 'pending' || status == 'confirmed')
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor:
                            _SC.rejected.withOpacity(0.15),
                        foregroundColor: _SC.rejected,
                        padding: const EdgeInsets.symmetric(
                            vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                              color: _SC.rejected.withOpacity(0.3)),
                        ),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.cancel_outlined,
                          size: 18),
                      label: Text(_T.s(context, 'cancelAppt'),
                          style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15)),
                      onPressed: onCancel,
                    ),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
  }

  String _fmt(dynamic val) {
    if (val == null) return '—';
    try {
      return DateFormat('yyyy-MM-dd  HH:mm:ss')
          .format(DateTime.parse(val.toString()).toLocal());
    } catch (_) {
      return val.toString();
    }
  }
}

// ============================================================
//  DETAIL SECTION
// ============================================================
class _DetailSection extends StatelessWidget {
  final String                       title;
  final List<(String, String, IconData)> items;
  const _DetailSection({required this.title, required this.items});

  @override
  Widget build(BuildContext context) {
    final pal = _Pal.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title,
          style: TextStyle(
              color: pal.accent,
              fontSize: 13,
              fontWeight: FontWeight.bold)),
      const SizedBox(height: 8),
      Container(
        decoration: BoxDecoration(
          color: pal.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: pal.cardBorder),
        ),
        child: Column(
          children: items.asMap().entries.map((entry) {
            final (label, value, icon) = entry.value;
            final isLast = entry.key == items.length - 1;
            return Column(children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 11),
                child: Row(children: [
                  Icon(icon, color: pal.textMuted, size: 16),
                  const SizedBox(width: 10),
                  Text(label,
                      style: TextStyle(
                          color: pal.textMuted, fontSize: 13)),
                  const Spacer(),
                  Flexible(
                    child: Text(value,
                        style: TextStyle(
                            color: pal.textPrim,
                            fontSize: 13,
                            fontWeight: FontWeight.w600),
                        textAlign: TextAlign.end,
                        maxLines: 2),
                  ),
                ]),
              ),
              if (!isLast)
                Divider(
                    height: 1,
                    indent: 14,
                    color: pal.cardBorder),
            ]);
          }).toList(),
        ),
      ),
    ]);
  }
}

// ============================================================
//  SMALL WIDGETS
// ============================================================

class _StatChip extends StatelessWidget {
  final String label;
  final int    count;
  final Color  color;
  const _StatChip(
      {required this.label, required this.count, required this.color});

  @override
  Widget build(BuildContext context) {
    final pal = _Pal.of(context);
    return Container(
      padding:
          const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$count',
            style: TextStyle(
                color: color, fontSize: 15, fontWeight: FontWeight.bold)),
        const SizedBox(width: 5),
        Text(label,
            style: TextStyle(color: pal.textSec, fontSize: 11)),
      ]),
    );
  }
}

class _FilterTab extends StatelessWidget {
  final String     label;
  final String     value;
  final bool       selected;
  final Color      color;
  final VoidCallback onTap;
  const _FilterTab({
    required this.label, required this.value,
    required this.selected, required this.color, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pal = _Pal.of(context);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        margin: const EdgeInsets.only(left: 8),
        padding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.2) : pal.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: selected ? color : pal.cardBorder,
              width: selected ? 1.5 : 1),
        ),
        child: Text(label,
            style: TextStyle(
                color: selected ? color : pal.textSec,
                fontSize: 12,
                fontWeight: selected
                    ? FontWeight.bold
                    : FontWeight.normal)),
      ),
    );
  }
}

class _IconBtn extends StatelessWidget {
  final IconData     icon;
  final VoidCallback onTap;
  final Color        color;
  const _IconBtn(
      {required this.icon, required this.onTap, required this.color});

  @override
  Widget build(BuildContext context) {
    final pal = _Pal.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: pal.card,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: pal.cardBorder),
        ),
        child: Icon(icon, color: color, size: 20),
      ),
    );
  }
}
