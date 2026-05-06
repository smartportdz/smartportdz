// ============================================================
//  user_management_screen.dart
//  شاشة إدارة المستخدمين — السائقون والوكلاء
//  ✅ ThemeProvider  — وضع فاتح / غامق
//  ✅ Responsive     — موبايل / تابلت / ديسكتوب
//  ✅ i18n           — العربية (RTL) / الفرنسية (LTR)
//  Smart Port v1.0.0
// ============================================================

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/themeprovider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/l10n.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../core/services/user_management_service.dart';
import '../../../shared/responsive/responsive.dart';


// ============================================================
//  COLORS — يتكيف مع الوضع الفاتح/الغامق
// ============================================================
class UMColors {
  final bool dark;
  const UMColors(this.dark);

// ── خلفيات وأسطح (Deep Emerald Noir Logic)
  Color get bg       => dark ? const Color(0xFF080F0F) : const Color(0xFFF9FBFB);
  Color get surface  => dark ? const Color(0xFF0D1A1A) : const Color(0xFFFFFFFF);
  Color get card     => dark ? const Color(0xFF112020) : const Color(0xFFF1F5F5);
  Color get card2    => dark ? const Color(0xFF152A2A) : const Color(0xFFFFFFFF);
  Color get border   => dark ? const Color(0xFF1A3030) : const Color(0xFFE5E7EB);
  Color get border2  => dark ? const Color(0xFF223F3F) : const Color(0xFFD1D5DB);

// ── نصوص (تدرج الرمادي المخضر المريح)
  Color get textPrim => dark ? const Color(0xFFF0FDF4) : const Color(0xFF080F0F);
  Color get textSec  => dark ? const Color(0xFF6B7280) : const Color(0xFF6B7280);
  Color get textMid  => dark ? const Color(0xFF9CA3AF) : const Color(0xFF4B5563);

// ── ألوان ثابتة (تحويل Steel إلى الزمرد)
  static const Color steel   = Color(0xFF10B981); // Emerald الأساسي
  static const Color steelLt = Color(0xFF34D399); // Emerald فاتح
  static const Color steelDk = Color(0xFF059669); // Emerald داكن
  static const Color green   = Color(0xFF10B981); // متسق مع الهوية
  static const Color red     = Color(0xFFEF4444);
  static const Color amber   = Color(0xFFF59E0B);
  static const Color purple  = Color(0xFF8B5CF6);
  static const Color orange  = Color(0xFFF97316);
}

// ============================================================
//  USER MANAGEMENT SCREEN
// ============================================================
class UserManagementScreen extends StatefulWidget {
  const UserManagementScreen({super.key});

  @override
  State<UserManagementScreen> createState() => _UserManagementScreenState();
}

class _UserManagementScreenState extends State<UserManagementScreen>
    with TickerProviderStateMixin {

  // ── State ─────────────────────────────────────────────────
  List<DriverModel>   _drivers   = [];
  List<AgentModel>    _agents    = [];
  List<ContractModel> _contracts = [];

  bool _loadingDrivers   = true;
  bool _loadingAgents    = true;
  bool _loadingContracts = false;

  int     _tab         = 0;
  String  _searchQuery = '';
  String? _statusFilter;
  bool    _activeOnly  = false;

  RealtimeChannel? _driverCh;
  RealtimeChannel? _agentCh;

  late final AnimationController _fadeCtrl;
  late final Animation<double>   _fadeAnim;
  final _searchCtrl = TextEditingController();

  // ── Helpers de couleur et traduction ─────────────────────
  /// Couleurs adaptées au thème courant
  UMColors get _c =>
      UMColors(Provider.of<ThemeProvider>(context, listen: false).isDarkMode);

  /// Traduction simple
  String _tr(String key) {
    final lang = Provider.of<LocaleProvider>(context, listen: false)
        .locale.languageCode;
    return AppStrings.values[lang]?[key] ?? key;
  }

  /// Traduction avec paramètres dynamiques : {name}, {error}, etc.
  String _trFmt(String key, Map<String, String> params) {
    String s = _tr(key);
    params.forEach((k, v) => s = s.replaceAll('{$k}', v));
    return s;
  }

  // ── Init / Dispose ────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 500))
      ..forward();
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeOut);
    _loadAll();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    _searchCtrl.dispose();
    _driverCh?.unsubscribe();
    _agentCh?.unsubscribe();
    super.dispose();
  }

  // ── Chargement des données ────────────────────────────────
  Future<void> _loadAll() async {
    _loadDrivers();
    _loadAgents();
  }

  Future<void> _loadDrivers() async {
    setState(() => _loadingDrivers = true);
    final list = await UserManagementService.fetchDrivers(
      activeOnly:   _activeOnly ? true : null,
      statusFilter: _statusFilter,
    );
    if (!mounted) return;
    setState(() { _drivers = list; _loadingDrivers = false; });
  }

  Future<void> _loadAgents() async {
    setState(() => _loadingAgents = true);
    final list = await UserManagementService.fetchAgents(
        activeOnly: _activeOnly ? true : null);
    if (!mounted) return;
    setState(() { _agents = list; _loadingAgents = false; });
  }

  Future<void> _loadContracts() async {
    setState(() => _loadingContracts = true);
    final list = await UserManagementService.fetchContracts();
    if (!mounted) return;
    setState(() { _contracts = list; _loadingContracts = false; });
  }

  void _subscribeRealtime() {
    _driverCh = UserManagementService.listenDrivers(() {
      if (mounted) _loadDrivers();
    });
    _agentCh = UserManagementService.listenAgents(() {
      if (mounted) _loadAgents();
    });
  }

  // ── Listes filtrées ───────────────────────────────────────
  List<DriverModel> get _filteredDrivers {
    if (_searchQuery.isEmpty) return _drivers;
    final q = _searchQuery.toLowerCase();
    return _drivers
        .where((d) =>
            d.name.toLowerCase().contains(q) || d.phone.contains(q))
        .toList();
  }

  List<AgentModel> get _filteredAgents {
    if (_searchQuery.isEmpty) return _agents;
    final q = _searchQuery.toLowerCase();
    return _agents
        .where((a) =>
            a.companyName.toLowerCase().contains(q) || a.phone.contains(q))
        .toList();
  }

  // ── Snack Bar ─────────────────────────────────────────────
  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.w600)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  // ── Helper labels ─────────────────────────────────────────
  Color  _statusColor(String s) => s == 'available'
      ? UMColors.green : s == 'busy' ? UMColors.amber : _c.textSec;

  String _statusLabel(String s) => s == 'available'
      ? _tr('available') : s == 'busy' ? _tr('busy') : _tr('inactive');

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    // ── Observers ────────────────────────────────────────────
    final isDark   = context.watch<ThemeProvider>().isDarkMode;
    final isArabic = context.watch<LocaleProvider>().locale.languageCode == 'ar';

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: UMColors(isDark).bg,
        body: FadeTransition(
          opacity: _fadeAnim,
          child: SafeArea(
            child: Column(children: [
              _buildHeader(),
              _buildTabBar(),
              _buildSearchAndFilter(),
              Expanded(child: _buildContent()),
            ]),
          ),
        ),
        floatingActionButton: _buildFAB(),
      ),
    );
  }

  // ── Header ────────────────────────────────────────────────
  Widget _buildHeader() {
    final c        = _c;
    final isTablet = Responsive.isTablet(context);
    final isDesk   = Responsive.isDesktop(context);
    final hPad     = isDesk ? 32.0 : isTablet ? 24.0 : 20.0;
    final iconSize = isDesk ? 52.0 : 44.0;
    final titleFs  = isDesk ? 22.0 : isTablet ? 20.0 : 19.0;

    return Container(
      padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
      child: Row(children: [
        // أيقونة
        Container(
          width: iconSize, height: iconSize,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [UMColors.steel, UMColors.steelDk]),
            borderRadius: BorderRadius.circular(iconSize * 0.3),
            boxShadow: [BoxShadow(
                color: UMColors.steel.withOpacity(0.3),
                blurRadius: 12,
                offset: const Offset(0, 4))]),
          child: Icon(Icons.manage_accounts_rounded,
              color: Colors.white, size: iconSize * 0.5)),
        const SizedBox(width: 14),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_tr('user_management'),
                style: TextStyle(
                    color: c.textPrim,
                    fontSize: titleFs,
                    fontWeight: FontWeight.w800)),
            Text(
              _trFmt('drivers_agents_count', {
                'drivers': '${_drivers.length}',
                'agents' : '${_agents.length}',
              }),
              style: TextStyle(color: c.textSec, fontSize: 12)),
          ])),
        // فلتر النشطين
        GestureDetector(
          onTap: () {
            setState(() => _activeOnly = !_activeOnly);
            _loadAll();
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: _activeOnly
                  ? UMColors.green.withOpacity(0.15)
                  : c.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: _activeOnly
                    ? UMColors.green.withOpacity(0.4)
                    : c.border)),
            child: Row(children: [
              Icon(Icons.filter_alt_rounded,
                  color: _activeOnly ? UMColors.green : c.textSec,
                  size: 15),
              const SizedBox(width: 5),
              Text(_tr('active_only'),
                  style: TextStyle(
                      color: _activeOnly ? UMColors.green : c.textSec,
                      fontSize: 11,
                      fontWeight:
                          _activeOnly ? FontWeight.w700 : FontWeight.w500)),
            ])),
        ),
      ]),
    );
  }

  // ── Tab Bar ───────────────────────────────────────────────
  Widget _buildTabBar() {
    final c      = _c;
    final isDesk = Responsive.isDesktop(context);
    final hPad   = isDesk ? 32.0 : 20.0;

    final tabs = [
      (_tr('drivers_tab'),   Icons.local_shipping_rounded, _drivers.length),
      (_tr('agents_tab'),    Icons.business_rounded,       _agents.length),
      (_tr('contracts_tab'), Icons.handshake_rounded,      _contracts.length),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 14, hPad, 0),
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border)),
        child: Row(children: List.generate(3, (i) {
          final sel = _tab == i;
          return Expanded(child: GestureDetector(
            onTap: () {
              setState(() {
                _tab = i;
                _searchQuery = '';
                _searchCtrl.clear();
              });
              if (i == 2 && _contracts.isEmpty) _loadContracts();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: EdgeInsets.symmetric(
                  vertical: isDesk ? 13 : 11),
              decoration: BoxDecoration(
                color: sel
                    ? UMColors.steel.withOpacity(0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(11)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(tabs[i].$2,
                      color: sel ? UMColors.steelLt : c.textSec,
                      size: 15),
                  const SizedBox(width: 6),
                  Text(tabs[i].$1,
                      style: TextStyle(
                          color: sel ? UMColors.steelLt : c.textSec,
                          fontSize: isDesk ? 13 : 12,
                          fontWeight: sel
                              ? FontWeight.w700
                              : FontWeight.w500)),
                  const SizedBox(width: 5),
                  if (tabs[i].$3 > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: sel
                            ? UMColors.steelLt.withOpacity(0.2)
                            : c.border,
                        borderRadius: BorderRadius.circular(10)),
                      child: Text('${tabs[i].$3}',
                          style: TextStyle(
                              color: sel
                                  ? UMColors.steelLt
                                  : c.textSec,
                              fontSize: 9,
                              fontWeight: FontWeight.w700))),
                ]),
            ),
          ));
        })),
      ),
    );
  }

  // ── Search + Filter ───────────────────────────────────────
  Widget _buildSearchAndFilter() {
    final c    = _c;
    final hPad = Responsive.isDesktop(context) ? 32.0 : 20.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 0),
      child: Row(children: [
        Expanded(child: Container(
          height: 42,
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: c.border)),
          child: TextField(
            controller: _searchCtrl,
            style: TextStyle(color: c.textPrim, fontSize: 13),
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: _tab == 0
                  ? _tr('search_driver')
                  : _tab == 1
                      ? _tr('search_agent')
                      : _tr('search'),
              hintStyle: TextStyle(color: c.textSec, fontSize: 12),
              prefixIcon: Icon(Icons.search_rounded,
                  color: c.textSec, size: 18),
              suffixIcon: _searchQuery.isNotEmpty
                  ? GestureDetector(
                      onTap: () {
                        setState(() => _searchQuery = '');
                        _searchCtrl.clear();
                      },
                      child: Icon(Icons.close_rounded,
                          color: c.textSec, size: 16))
                  : null,
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12, vertical: 12)),
          ))),
        if (_tab == 0) ...[
          const SizedBox(width: 8),
          _StatusFilterBtn(
            current: _statusFilter,
            onChanged: (s) {
              setState(() => _statusFilter = s);
              _loadDrivers();
            },
          ),
        ],
      ]),
    );
  }

  // ── Content ───────────────────────────────────────────────
  Widget _buildContent() {
    switch (_tab) {
      case 0:  return _buildDriversList();
      case 1:  return _buildAgentsList();
      case 2:  return _buildContractsList();
      default: return const SizedBox.shrink();
    }
  }

  // ── Drivers List ──────────────────────────────────────────
  Widget _buildDriversList() {
    if (_loadingDrivers) return _loadingWidget();
    final list = _filteredDrivers;
    if (list.isEmpty) return _emptyWidget(
        Icons.local_shipping_rounded, _tr('no_drivers'));

    final isTablet = Responsive.isTablet(context);
    final isDesk   = Responsive.isDesktop(context);
    final hPad     = isDesk ? 32.0 : 20.0;

    Widget buildCard(int i) => _DriverCard(
      driver:      list[i],
      onEdit:      () => _showEditDriverSheet(list[i]),
      onToggle:    () => _toggleDriver(list[i]),
      onReset:     () => _resetScore(list[i]),
      onContracts: () => _showDriverContracts(list[i]),
    );

    if (isDesk || isTablet) {
      final cols = isDesk ? 3 : 2;
      return RefreshIndicator(
        onRefresh: _loadDrivers,
        color: UMColors.steel, backgroundColor: _c.card,
        child: GridView.builder(
          padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 80),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: isDesk ? 1.55 : 1.35,
          ),
          itemCount: list.length,
          itemBuilder: (_, i) => buildCard(i),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadDrivers,
      color: UMColors.steel, backgroundColor: _c.card,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 80),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => buildCard(i),
      ),
    );
  }

  // ── Agents List ───────────────────────────────────────────
  Widget _buildAgentsList() {
    if (_loadingAgents) return _loadingWidget();
    final list = _filteredAgents;
    if (list.isEmpty) return _emptyWidget(
        Icons.business_rounded, _tr('no_agents'));

    final isTablet = Responsive.isTablet(context);
    final isDesk   = Responsive.isDesktop(context);
    final hPad     = isDesk ? 32.0 : 20.0;

    Widget buildCard(int i) => _AgentCard(
      agent:       list[i],
      onEdit:      () => _showEditAgentSheet(list[i]),
      onToggle:    () => _toggleAgent(list[i]),
      onContracts: () => _showAgentContracts(list[i]),
    );

    if (isDesk || isTablet) {
      final cols = isDesk ? 3 : 2;
      return RefreshIndicator(
        onRefresh: _loadAgents,
        color: UMColors.steel, backgroundColor: _c.card,
        child: GridView.builder(
          padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 80),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: isDesk ? 1.4 : 1.2,
          ),
          itemCount: list.length,
          itemBuilder: (_, i) => buildCard(i),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadAgents,
      color: UMColors.steel, backgroundColor: _c.card,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 80),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => buildCard(i),
      ),
    );
  }

  // ── Contracts List ────────────────────────────────────────
  Widget _buildContractsList() {
    if (_loadingContracts) return _loadingWidget();
    if (_contracts.isEmpty) return _emptyWidget(
        Icons.handshake_rounded, _tr('no_contracts'));

    final hPad = Responsive.isDesktop(context) ? 32.0 : 20.0;

    return RefreshIndicator(
      onRefresh: _loadContracts,
      color: UMColors.steel, backgroundColor: _c.card,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 80),
        itemCount: _contracts.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _ContractCard(
          contract:    _contracts[i],
          onTerminate: () => _terminateContract(_contracts[i]),
        ),
      ),
    );
  }

  // ── FAB ───────────────────────────────────────────────────
  Widget _buildFAB() {
    if (_tab == 2) {
      return FloatingActionButton.extended(
        onPressed: _showAddContractSheet,
        backgroundColor: UMColors.purple,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded, size: 20),
        label: Text(_tr('new_contract_fab'),
            style: const TextStyle(fontWeight: FontWeight.w800)),
      );
    }
    if (_tab == 1) {
      return FloatingActionButton.extended(
        onPressed: () => context.go('/admin/registeragentscreen'),
        backgroundColor: UMColors.steel,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_rounded, size: 20),
        label: Text(_tr('new_agent_fab'),
            style: const TextStyle(fontWeight: FontWeight.w800)),
      );
    }
    if (_tab == 0) {
      return FloatingActionButton.extended(
        onPressed: () => context.go('/admin/registerdriverscreen'),
        backgroundColor: UMColors.steel,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_rounded, size: 20),
        label: Text(_tr('new_driver_fab'),
            style: const TextStyle(fontWeight: FontWeight.w800)),
      );
    }
    return const SizedBox.shrink();
  }

  // ============================================================
  //  ACTIONS
  // ============================================================

  Future<void> _toggleDriver(DriverModel d) async {
    final res = await UserManagementService.toggleDriverActive(
        d.id, !d.isActive);
    if (!mounted) return;
    _snack(
      res.ok
          ? _trFmt(d.isActive ? 'toggle_off_msg' : 'toggle_on_msg',
              {'name': d.name})
          : _trFmt('error_msg', {'error': res.error ?? ''}),
      res.ok ? UMColors.steel : UMColors.red,
    );
    if (res.ok) _loadDrivers();
  }

  Future<void> _toggleAgent(AgentModel a) async {
    final res = await UserManagementService.toggleAgentActive(
        a.id, !a.isActive);
    if (!mounted) return;
    _snack(
      res.ok
          ? _trFmt(a.isActive ? 'toggle_off_msg' : 'toggle_on_msg',
              {'name': a.companyName})
          : _trFmt('error_msg', {'error': res.error ?? ''}),
      res.ok ? UMColors.steel : UMColors.red,
    );
    if (res.ok) _loadAgents();
  }

  Future<void> _resetScore(DriverModel d) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDialog(
        title:        _tr('reset_score_title'),
        message:      _trFmt('reset_score_msg', {'name': d.name}),
        confirmLabel: _tr('reset_btn'),
        confirmColor: UMColors.amber,
      ),
    );
    if (confirm != true || !mounted) return;

    final res = await UserManagementService.resetDriverScore(d.id);
    _snack(
      res.ok
          ? _trFmt('reset_score_done', {'name': d.name})
          : _trFmt('error_msg', {'error': res.error ?? ''}),
      res.ok ? UMColors.green : UMColors.red,
    );
    if (res.ok) _loadDrivers();
  }

  Future<void> _terminateContract(ContractModel c) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDialog(
        title:        _tr('terminate_title'),
        message:      _trFmt('terminate_contract_msg', {
          'driver': c.driverName, 'agent': c.agentName}),
        confirmLabel: _tr('terminate_btn'),
        confirmColor: UMColors.red,
      ),
    );
    if (confirm != true || !mounted) return;

    final res = await UserManagementService.terminateContract(c.id);
    _snack(
      res.ok
          ? _tr('contract_terminated')
          : _trFmt('error_msg', {'error': res.error ?? ''}),
      res.ok ? UMColors.green : UMColors.red,
    );
    if (res.ok) _loadContracts();
  }

  // ============================================================
  //  SHEETS
  // ============================================================

  void _showEditDriverSheet(DriverModel d) {
    final namCtrl = TextEditingController(text: d.name);
    final phnCtrl = TextEditingController(text: d.phone);
    final limCtrl = TextEditingController(text: '${d.dailyLimit}');
    String status = d.status;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: StatefulBuilder(builder: (ctx, setS) {
          final c = UMColors(
              Provider.of<ThemeProvider>(ctx, listen: false).isDarkMode);
          return Container(
            decoration: BoxDecoration(
                color: c.card2,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(24))),
            padding:
                const EdgeInsets.fromLTRB(24, 12, 24, 36),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _sheetHandle(),
                Row(children: [
                  _driverAvatar(d.name, 48),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_tr('edit_driver_title'),
                          style: TextStyle(color: c.textPrim,
                              fontSize: 16, fontWeight: FontWeight.w700)),
                      Text(d.phone,
                          style: TextStyle(
                              color: c.textSec, fontSize: 12)),
                    ])),
                ]),
                const SizedBox(height: 20),
                _inputField(_tr('name_label'),  namCtrl, Icons.person_rounded),
                const SizedBox(height: 10),
                _inputField(_tr('phone_label'), phnCtrl, Icons.phone_rounded,
                    inputType: TextInputType.phone),
                const SizedBox(height: 10),
                _inputField(_tr('daily_limit_label'), limCtrl,
                    Icons.repeat_rounded,
                    inputType: TextInputType.number),
                const SizedBox(height: 12),
                Text(_tr('status_label'),
                    style:
                        TextStyle(color: c.textMid, fontSize: 12)),
                const SizedBox(height: 6),
                Row(children: [
                  for (final s in ['available', 'busy', 'inactive'])
                    Expanded(child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: GestureDetector(
                        onTap: () => setS(() => status = s),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding:
                              const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: status == s
                                ? _statusColor(s).withOpacity(0.15)
                                : c.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: status == s
                                  ? _statusColor(s).withOpacity(0.5)
                                  : c.border)),
                          child: Center(child: Text(
                            _statusLabel(s),
                            style: TextStyle(
                              color: status == s
                                  ? _statusColor(s)
                                  : c.textSec,
                              fontSize: 12,
                              fontWeight: status == s
                                  ? FontWeight.w700
                                  : FontWeight.w500))),
                        ),
                      ))),
                ]),
                const SizedBox(height: 20),
                SizedBox(width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      final res = await UserManagementService.updateDriver(
                        driverId:   d.id,
                        name:       namCtrl.text.trim(),
                        phone:      phnCtrl.text.trim(),
                        dailyLimit: int.tryParse(limCtrl.text) ?? d.dailyLimit,
                        status:     status,
                      );
                      _snack(
                        res.ok
                            ? _tr('saved_ok')
                            : _trFmt('error_msg', {'error': res.error ?? ''}),
                        res.ok ? UMColors.green : UMColors.red);
                      if (res.ok) _loadDrivers();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: UMColors.steel,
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
      ),
    );
  }

  void _showEditAgentSheet(AgentModel a) {
    final cmpCtrl = TextEditingController(text: a.companyName);
    final phnCtrl = TextEditingController(text: a.phone);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Builder(builder: (ctx2) {
          final c = UMColors(
              Provider.of<ThemeProvider>(ctx2, listen: false).isDarkMode);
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
                _sheetHandle(),
                Text(_tr('edit_agent_title'),
                    style: TextStyle(color: c.textPrim,
                        fontSize: 16, fontWeight: FontWeight.w700)),
                const SizedBox(height: 20),
                _inputField(_tr('company_name'), cmpCtrl,
                    Icons.business_rounded),
                const SizedBox(height: 10),
                _inputField(_tr('phone_label'), phnCtrl,
                    Icons.phone_rounded,
                    inputType: TextInputType.phone),
                const SizedBox(height: 20),
                SizedBox(width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () async {
                      Navigator.pop(ctx2);
                      final res = await UserManagementService.updateAgent(
                        agentId:     a.id,
                        companyName: cmpCtrl.text.trim(),
                        phone:       phnCtrl.text.trim(),
                      );
                      _snack(
                        res.ok
                            ? _tr('saved_ok')
                            : _trFmt('error_msg', {'error': res.error ?? ''}),
                        res.ok ? UMColors.green : UMColors.red);
                      if (res.ok) _loadAgents();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: UMColors.steel,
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
      ),
    );
  }

  void _showAddDriverSheet() {
    final namCtrl = TextEditingController();
    final phnCtrl = TextEditingController();
    final limCtrl = TextEditingController(text: '1');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Builder(builder: (ctx2) {
          final c = UMColors(
              Provider.of<ThemeProvider>(ctx2, listen: false).isDarkMode);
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
                _sheetHandle(),
                Row(children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: UMColors.steel.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.person_add_rounded,
                        color: UMColors.steelLt, size: 20)),
                  const SizedBox(width: 12),
                  Text(_tr('add_driver_title'),
                      style: TextStyle(color: c.textPrim,
                          fontSize: 16, fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 20),
                _inputField(_tr('full_name'), namCtrl, Icons.person_rounded),
                const SizedBox(height: 10),
                _inputField(_tr('phone_number'), phnCtrl,
                    Icons.phone_rounded,
                    inputType: TextInputType.phone),
                const SizedBox(height: 10),
                _inputField(_tr('daily_limit_label'), limCtrl,
                    Icons.repeat_rounded,
                    inputType: TextInputType.number),
                const SizedBox(height: 20),
                SizedBox(width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      if (namCtrl.text.isEmpty || phnCtrl.text.isEmpty) {
                        _snack(_tr('name_phone_required'), UMColors.amber);
                        return;
                      }
                      Navigator.pop(ctx2);
                      final res = await UserManagementService.createDriver(
                        name:       namCtrl.text.trim(),
                        phone:      phnCtrl.text.trim(),
                        dailyLimit: int.tryParse(limCtrl.text) ?? 1,
                      );
                      _snack(
                        res.ok
                            ? _tr('driver_added')
                            : _trFmt('error_msg', {'error': res.error ?? ''}),
                        res.ok ? UMColors.green : UMColors.red);
                      if (res.ok) _loadDrivers();
                    },
                    icon: const Icon(Icons.add_rounded, size: 20),
                    label: Text(_tr('add_driver_btn'),
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: UMColors.steel,
                      foregroundColor: Colors.white,
                      padding:
                          const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12))))),
              ]),
          );
        }),
      ),
    );
  }

  void _showAddContractSheet() {
    String? selectedAgent;
    String? selectedDriver;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final c = UMColors(
              Provider.of<ThemeProvider>(ctx, listen: false).isDarkMode);
          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom),
            child: Container(
              decoration: BoxDecoration(
                  color: c.card2,
                  borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24))),
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 36),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _sheetHandle(),
                  Row(children: [
                    Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(
                        color: UMColors.purple.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.handshake_rounded,
                          color: UMColors.purple, size: 20)),
                    const SizedBox(width: 12),
                    Text(_tr('new_contract'),
                        style: TextStyle(color: c.textPrim,
                            fontSize: 16, fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 20),
                  Text(_tr('agent_label'),
                      style: TextStyle(color: c.textMid, fontSize: 12)),
                  const SizedBox(height: 6),
                  _Dropdown(
                    value: selectedAgent,
                    items: _agents.map((a) =>
                        DropdownMenuItem(
                            value: a.id,
                            child: Text(a.companyName,
                                style: TextStyle(
                                    color: c.textPrim,
                                    fontSize: 13)))).toList(),
                    hint: _tr('choose_agent'),
                    onChanged: (v) => setS(() => selectedAgent = v),
                  ),
                  const SizedBox(height: 12),
                  Text(_tr('driver_label'),
                      style: TextStyle(color: c.textMid, fontSize: 12)),
                  const SizedBox(height: 6),
                  _Dropdown(
                    value: selectedDriver,
                    items: _drivers.map((d) =>
                        DropdownMenuItem(
                            value: d.id,
                            child: Text('${d.name} — ${d.phone}',
                                style: TextStyle(
                                    color: c.textPrim,
                                    fontSize: 13)))).toList(),
                    hint: _tr('choose_driver'),
                    onChanged: (v) => setS(() => selectedDriver = v),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: selectedAgent == null || selectedDriver == null
                          ? null
                          : () async {
                              Navigator.pop(ctx);
                              final res =
                                  await UserManagementService.createContract(
                                agentId:   selectedAgent!,
                                driverId:  selectedDriver!,
                                startDate: DateTime.now(),
                              );
                              _snack(
                                res.ok
                                    ? _tr('contract_created')
                                    : (res.error ?? _tr('error')),
                                res.ok ? UMColors.green : UMColors.red);
                              if (res.ok) _loadContracts();
                            },
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: Text(_tr('create_contract'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 15)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: UMColors.purple,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            UMColors.purple.withOpacity(0.3),
                        padding:
                            const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12))))),
                ]),
            ),
          );
        },
      ),
    );
  }

  void _showDriverContracts(DriverModel d) async {
    final contracts =
        await UserManagementService.fetchContracts(driverId: d.id);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ContractsListSheet(
        title:       _trFmt('driver_contracts_title', {'name': d.name}),
        contracts:   contracts,
        onTerminate: (c) async {
          final res = await UserManagementService.terminateContract(c.id);
          if (mounted) {
            _snack(
              res.ok ? _tr('contract_terminated') : _tr('error'),
              res.ok ? UMColors.green : UMColors.red);
            Navigator.pop(context);
          }
        },
      ),
    );
  }

  void _showAgentContracts(AgentModel a) async {
    final contracts =
        await UserManagementService.fetchContracts(agentId: a.id);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ContractsListSheet(
        title:       _trFmt('agent_contracts_title',
            {'company': a.companyName}),
        contracts:   contracts,
        onTerminate: (c) async {
          final res = await UserManagementService.terminateContract(c.id);
          if (mounted) {
            _snack(
              res.ok ? _tr('contract_terminated') : _tr('error'),
              res.ok ? UMColors.green : UMColors.red);
            Navigator.pop(context);
          }
        },
      ),
    );
  }

  // ── Widget Helpers ────────────────────────────────────────
  Widget _sheetHandle() => Center(child: Container(
    width: 40, height: 4,
    margin: const EdgeInsets.only(bottom: 20),
    decoration: BoxDecoration(
        color: _c.border2,
        borderRadius: BorderRadius.circular(2))));

  Widget _inputField(
    String label,
    TextEditingController ctrl,
    IconData icon, {
    TextInputType? inputType,
  }) {
    final c = _c;
    return Container(
      decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border)),
      child: TextField(
        controller:  ctrl,
        keyboardType: inputType,
        style: TextStyle(color: c.textPrim, fontSize: 14),
        decoration: InputDecoration(
          labelText:  label,
          labelStyle: TextStyle(color: c.textSec, fontSize: 12),
          prefixIcon: Icon(icon, color: UMColors.steel, size: 18),
          border: InputBorder.none,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14))));
  }

  Widget _driverAvatar(String name, double size) {
    return Container(
      width: size, height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [
          UMColors.steel.withOpacity(0.4),
          UMColors.steel.withOpacity(0.15)]),
        borderRadius: BorderRadius.circular(size * 0.28)),
      child: Center(child: Text(
        name.isNotEmpty ? name[0] : '?',
        style: TextStyle(
            color: UMColors.steelLt,
            fontSize: size * 0.35,
            fontWeight: FontWeight.w700))));
  }

  Widget _loadingWidget() {
    final c = _c;
    return Center(child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const CircularProgressIndicator(
            color: UMColors.steel, strokeWidth: 2),
        const SizedBox(height: 14),
        Text(_tr('loading'),
            style: TextStyle(color: c.textSec, fontSize: 13)),
      ]));
  }

  Widget _emptyWidget(IconData ic, String label) {
    final c = _c;
    return Center(child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(ic, color: c.textSec.withOpacity(0.3), size: 52),
        const SizedBox(height: 12),
        Text(label, style: TextStyle(color: c.textSec, fontSize: 14)),
      ]));
  }
}

// ============================================================
//  DRIVER CARD
// ============================================================
class _DriverCard extends StatelessWidget {
  final DriverModel   driver;
  final VoidCallback  onEdit;
  final VoidCallback  onToggle;
  final VoidCallback  onReset;
  final VoidCallback  onContracts;

  const _DriverCard({
    required this.driver,
    required this.onEdit,
    required this.onToggle,
    required this.onReset,
    required this.onContracts,
  });

  @override
  Widget build(BuildContext context) {
    final c          = UMColors(context.watch<ThemeProvider>().isDarkMode);
    final sc         = driver.score;
    final scoreColor = sc >= 85 ? UMColors.green
        : sc >= 65 ? UMColors.amber : UMColors.red;
    final statusColor = driver.status == 'available'
        ? UMColors.green : driver.status == 'busy'
        ? UMColors.amber : c.textSec;

    final statusLabel = context.tr(driver.status == 'available'
        ? 'available' : driver.status == 'busy' ? 'busy' : 'inactive');

    return Container(
      decoration: BoxDecoration(
        color: driver.isActive ? c.card : c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: driver.isActive ? c.border : c.border.withOpacity(0.5))),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            // Score Ring
            SizedBox(width: 50, height: 50,
              child: CustomPaint(
                painter: _ScoreRing(sc / 100, scoreColor),
                child: Center(child: Text('${sc.toInt()}',
                  style: TextStyle(color: scoreColor, fontSize: 13,
                    fontWeight: FontWeight.w800))))),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(child: Text(driver.name, style: TextStyle(
                    color: driver.isActive ? c.textPrim : c.textSec,
                    fontSize: 14, fontWeight: FontWeight.w700))),
                  const SizedBox(width: 6),
                  if (!driver.isActive) _SuspendedBadge(c: c),
                ]),
                Text(driver.phone,
                    style: TextStyle(color: c.textSec, fontSize: 11)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, children: [
                  _Chip(statusLabel, statusColor),
                  _Chip('${driver.activeContracts} ${context.tr('driver_chip_suffix')}',
                      UMColors.purple),
                  _Chip('${context.tr('filter')} ${driver.dailyLimit}'
                      '${context.tr('day_limit_suffix')}',
                      UMColors.steel),
                ]),
              ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              _MiniStat('${driver.completedToday}',
                  context.tr('completed'), UMColors.green),
              const SizedBox(height: 4),
              _MiniStat('${driver.totalPenalties}',
                  context.tr('penalty'),
                  driver.totalPenalties > 0 ? UMColors.red : c.textSec),
            ]),
          ])),
        // أزرار الإجراءات
        Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(14))),
          child: Row(children: [
            _ActionIconBtn(Icons.edit_rounded,
                context.tr('edit'),      UMColors.steel,  onEdit),
            _ActionIconBtn(Icons.handshake_rounded,
                context.tr('contracts'), UMColors.purple, onContracts),
            _ActionIconBtn(Icons.refresh_rounded,
                context.tr('score'),     UMColors.amber,  onReset),
            _ActionIconBtn(
              driver.isActive
                  ? Icons.block_rounded
                  : Icons.check_circle_rounded,
              driver.isActive
                  ? context.tr('stop')
                  : context.tr('activate'),
              driver.isActive ? UMColors.red : UMColors.green,
              onToggle),
          ]),
        ),
      ]),
    );
  }
}

// ============================================================
//  AGENT CARD
// ============================================================
class _AgentCard extends StatelessWidget {
  final AgentModel  agent;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
  final VoidCallback onContracts;

  const _AgentCard({
    required this.agent,
    required this.onEdit,
    required this.onToggle,
    required this.onContracts,
  });

  @override
  Widget build(BuildContext context) {
    final c   = UMColors(context.watch<ThemeProvider>().isDarkMode);
    final pct = agent.allocatedSlots == 0
        ? 0.0
        : (agent.usedSlots / agent.allocatedSlots).clamp(0.0, 1.0);
    final slotColor = pct >= 0.8 ? UMColors.red
        : pct >= 0.5 ? UMColors.amber : UMColors.green;

    return Container(
      decoration: BoxDecoration(
        color: agent.isActive ? c.card : c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: agent.isActive ? c.border : c.border.withOpacity(0.5))),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            // أيقونة الشركة
            Container(
              width: 50, height: 50,
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [
                  UMColors.orange.withOpacity(0.3),
                  UMColors.orange.withOpacity(0.1)]),
                borderRadius: BorderRadius.circular(14)),
              child: Center(child: Text(
                agent.companyName.isNotEmpty ? agent.companyName[0] : 'A',
                style: const TextStyle(color: UMColors.orange,
                    fontSize: 20, fontWeight: FontWeight.w800)))),
            const SizedBox(width: 12),
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(agent.companyName, style: TextStyle(
                    color: agent.isActive ? c.textPrim : c.textSec,
                    fontSize: 14, fontWeight: FontWeight.w700))),
                  if (!agent.isActive) _SuspendedBadge(c: c),
                ]),
                Text(agent.phone,
                    style: TextStyle(color: c.textSec, fontSize: 11)),
                if (agent.email != null)
                  Text(agent.email!,
                      style: TextStyle(color: c.textSec, fontSize: 10)),
                const SizedBox(height: 4),
                Wrap(spacing: 6, children: [
                  _Chip('${agent.totalContracts} '
                      '${context.tr('contract_chip_suffix')}', UMColors.purple),
                  _Chip('${agent.completedToday} '
                      '${context.tr('completed')}',            UMColors.green),
                ]),
              ])),
            // Slots
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('${agent.usedSlots}/${agent.allocatedSlots}',
                  style: TextStyle(color: slotColor, fontSize: 15,
                      fontWeight: FontWeight.w800)),
              Text(context.tr('slots_today'),
                  style: TextStyle(color: c.textSec, fontSize: 9)),
            ]),
          ])),
        // شريط slots
        if (agent.allocatedSlots > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: pct,
                backgroundColor: c.border,
                valueColor: AlwaysStoppedAnimation(slotColor),
                minHeight: 4))),
        // أزرار
        Container(
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius:
                const BorderRadius.vertical(bottom: Radius.circular(14))),
          child: Row(children: [
            _ActionIconBtn(Icons.edit_rounded,
                context.tr('edit'),          UMColors.steel,  onEdit),
            _ActionIconBtn(Icons.group_rounded,
                context.tr('drivers_label'), UMColors.purple, onContracts),
            _ActionIconBtn(
              agent.isActive
                  ? Icons.block_rounded
                  : Icons.check_circle_rounded,
              agent.isActive
                  ? context.tr('stop')
                  : context.tr('activate'),
              agent.isActive ? UMColors.red : UMColors.green,
              onToggle),
          ]),
        ),
      ]),
    );
  }
}

// ============================================================
//  CONTRACT CARD
// ============================================================
class _ContractCard extends StatelessWidget {
  final ContractModel contract;
  final VoidCallback  onTerminate;
  const _ContractCard({required this.contract, required this.onTerminate});

  @override
  Widget build(BuildContext context) {
    final c        = UMColors(context.watch<ThemeProvider>().isDarkMode);
    final isActive = contract.isActive && !contract.isExpired;
    final color    = isActive ? UMColors.green : c.textSec;
    final startStr = _fmtDate(contract.startDate);
    final endStr   = contract.endDate != null
        ? _fmtDate(contract.endDate!)
        : context.tr('open_end');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.card, borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive ? c.border : c.border.withOpacity(0.4))),
      child: Row(children: [
        Container(
          width: 10, height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 12),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(contract.driverName, style: TextStyle(
                color: c.textPrim, fontSize: 14, fontWeight: FontWeight.w700)),
            Text(contract.agentName,
                style: TextStyle(color: c.textSec, fontSize: 11)),
            const SizedBox(height: 4),
            Text('$startStr → $endStr',
                style: TextStyle(color: c.textSec, fontSize: 10)),
          ])),
        if (isActive) GestureDetector(
          onTap: onTerminate,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: UMColors.red.withOpacity(0.08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: UMColors.red.withOpacity(0.2))),
            child: Text(context.tr('terminate_btn'), style: const TextStyle(
                color: UMColors.red, fontSize: 11, fontWeight: FontWeight.w700)))),
      ]),
    );
  }

  String _fmtDate(DateTime d) => '${d.day}/${d.month}/${d.year}';
}

// ============================================================
//  SMALL WIDGETS
// ============================================================

class _SuspendedBadge extends StatelessWidget {
  final UMColors c;
  const _SuspendedBadge({required this.c});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: UMColors.red.withOpacity(0.1),
      borderRadius: BorderRadius.circular(4)),
    child: Text(context.tr('suspended'),
        style: const TextStyle(
            color: UMColors.red, fontSize: 9, fontWeight: FontWeight.w700)));
}

class _Chip extends StatelessWidget {
  final String label;
  final Color  color;
  const _Chip(this.label, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withOpacity(0.1),
      borderRadius: BorderRadius.circular(5)),
    child: Text(label, style: TextStyle(
        color: color, fontSize: 9, fontWeight: FontWeight.w700)));
}

class _MiniStat extends StatelessWidget {
  final String value;
  final String label;
  final Color  color;
  const _MiniStat(this.value, this.label, this.color);

  @override
  Widget build(BuildContext context) {
    final c = UMColors(context.watch<ThemeProvider>().isDarkMode);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(value, style: TextStyle(
          color: color, fontSize: 14, fontWeight: FontWeight.w800)),
      const SizedBox(width: 3),
      Text(label, style: TextStyle(color: c.textSec, fontSize: 9)),
    ]);
  }
}

class _ActionIconBtn extends StatelessWidget {
  final IconData     icon;
  final String       label;
  final Color        color;
  final VoidCallback onTap;
  const _ActionIconBtn(this.icon, this.label, this.color, this.onTap);

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(children: [
          Icon(icon, color: color, size: 17),
          const SizedBox(height: 3),
          Text(label, style: TextStyle(
              color: color, fontSize: 9, fontWeight: FontWeight.w600)),
        ]))));
}

// ── Status Filter Button ──────────────────────────────────────
class _StatusFilterBtn extends StatelessWidget {
  final String? current;
  final void Function(String?) onChanged;
  const _StatusFilterBtn({required this.current, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final c = UMColors(context.watch<ThemeProvider>().isDarkMode);
    return PopupMenuButton<String?>(
      color: c.card2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: onChanged,
      itemBuilder: (_) => [
        _item(null,        context.tr('all_filter'), c.textMid),
        _item('available', context.tr('available'),  UMColors.green),
        _item('busy',      context.tr('busy'),       UMColors.amber),
        _item('inactive',  context.tr('inactive'),   c.textSec),
      ],
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: current != null
              ? UMColors.steel.withOpacity(0.1)
              : c.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(
            color: current != null
                ? UMColors.steel.withOpacity(0.4)
                : c.border)),
        child: Row(children: [
          Icon(Icons.tune_rounded,
              color: current != null ? UMColors.steelLt : c.textSec,
              size: 16),
          const SizedBox(width: 4),
          Text(
            current == null
                ? context.tr('filter')
                : context.tr(current == 'available'
                    ? 'available' : current == 'busy' ? 'busy' : 'inactive'),
            style: TextStyle(
                color: current != null ? UMColors.steelLt : c.textSec,
                fontSize: 11)),
        ])));
  }

  PopupMenuItem<String?> _item(String? v, String l, Color c) =>
      PopupMenuItem(value: v,
          child: Text(l, style: TextStyle(color: c, fontSize: 13)));
}

// ── Dropdown ──────────────────────────────────────────────────
class _Dropdown extends StatelessWidget {
  final String?                       value;
  final List<DropdownMenuItem<String>> items;
  final String                        hint;
  final void Function(String?)        onChanged;
  const _Dropdown({
    required this.value,
    required this.items,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final c = UMColors(context.watch<ThemeProvider>().isDarkMode);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border)),
      child: DropdownButton<String>(
        value: value,
        isExpanded: true,
        dropdownColor: c.card2,
        underline: const SizedBox.shrink(),
        hint: Text(hint, style: TextStyle(color: c.textSec, fontSize: 13)),
        items: items,
        onChanged: onChanged));
  }
}

// ── Contracts List Sheet ──────────────────────────────────────
class _ContractsListSheet extends StatelessWidget {
  final String                      title;
  final List<ContractModel>         contracts;
  final void Function(ContractModel) onTerminate;
  const _ContractsListSheet({
    required this.title,
    required this.contracts,
    required this.onTerminate,
  });

  @override
  Widget build(BuildContext context) {
    final c = UMColors(context.watch<ThemeProvider>().isDarkMode);
    return Container(
      decoration: BoxDecoration(
        color: c.card2,
        borderRadius:
            const BorderRadius.vertical(top: Radius.circular(24))),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Center(child: Container(
          width: 40, height: 4,
          margin: const EdgeInsets.only(bottom: 16),
          decoration: BoxDecoration(
              color: c.border,
              borderRadius: BorderRadius.circular(2)))),
        Text(title, style: TextStyle(
            color: c.textPrim, fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        if (contracts.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(context.tr('no_contracts'),
                style: TextStyle(color: c.textSec, fontSize: 13)))
        else
          ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.4),
            child: ListView(children: contracts.map((ct) =>
              _ContractCard(
                contract:    ct,
                onTerminate: () => onTerminate(ct))
            ).toList())),
      ]));
  }
}

// ── Confirm Dialog ────────────────────────────────────────────
class _ConfirmDialog extends StatelessWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final Color  confirmColor;
  const _ConfirmDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.confirmColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = UMColors(context.watch<ThemeProvider>().isDarkMode);
    return AlertDialog(
      backgroundColor: c.card2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(title, style: TextStyle(
          color: c.textPrim, fontSize: 16, fontWeight: FontWeight.w700)),
      content: Text(message, style: TextStyle(color: c.textMid, fontSize: 13)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr('cancel'),
              style: TextStyle(color: c.textSec))),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, true),
          style: ElevatedButton.styleFrom(
            backgroundColor: confirmColor,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8))),
          child: Text(confirmLabel,
              style: const TextStyle(fontWeight: FontWeight.w700))),
      ]);
  }
}

// ── Score Ring Painter ────────────────────────────────────────
class _ScoreRing extends CustomPainter {
  final double progress;
  final Color  color;
  const _ScoreRing(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final isDark = true; // رسم داخلي — نستخدم لون حيادي للحلقة الخلفية
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 4;
    canvas.drawCircle(c, r, Paint()
      ..color = const Color(0xFF1F2438)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5);
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_ScoreRing o) => o.progress != progress;
}
