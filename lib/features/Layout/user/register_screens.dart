// ============================================================
//  register_screens.dart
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

import '../../../core/config/themeprovider.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/localization/locale_provider.dart';
import '../../../shared/responsive/responsive.dart';
import '../../auth/AuthProvider.dart';


// ============================================================
//  COLORS — يتكيف مع الثيم
// ============================================================
class _RC {           // Register Colors
  final bool dark;
  const _RC(this.dark);

// ── خلفيات وأسطح (Deep Emerald Noir)
  Color get bg      => dark ? const Color(0xFF080F0F) : const Color(0xFFF9FBFB);
  Color get surface => dark ? const Color(0xFF0D1A1A) : const Color(0xFFFFFFFF);
  Color get card    => dark ? const Color(0xFF112020) : const Color(0xFFF1F5F5);
  Color get border  => dark ? const Color(0xFF1A3030) : const Color(0xFFE5E7EB);
  Color get border2 => dark ? const Color(0xFF223F3F) : const Color(0xFFD1D5DB);

// ── نصوص (أبيض لؤلؤي مخضر في الداكن)
  Color get textPrim => dark ? const Color(0xFFF0FDF4) : const Color(0xFF080F0F);
  Color get textSec  => dark ? const Color(0xFF6B7280) : const Color(0xFF6B7280);
  Color get textMid  => dark ? const Color(0xFF9CA3AF) : const Color(0xFF4B5563);

// ── ألوان ثابتة (الذهب والزمرد: مزيج الفخامة)
  static const Color gold      = Color(0xFFD4A843); // ذهبي مطفأ
  static const Color goldLt    = Color(0xFFE8C470);
  static const Color goldDk    = Color(0xFF9A7520);
  static const Color emerald   = Color(0xFF10B981); // الزمرد الأساسي
  static const Color emeraldLt = Color(0xFF34D399);
  static const Color emeraldDk = Color(0xFF059669);
  static const Color green     = Color(0xFF10B981); // توحيد الأخضر مع الزمرد
  static const Color red       = Color(0xFFEF4444);
}

// ============================================================
//  REGISTER AGENT SCREEN
// ============================================================
class RegisterAgentScreen extends StatefulWidget {
  const RegisterAgentScreen({super.key});
  @override
  State<RegisterAgentScreen> createState() => _RegisterAgentScreenState();
}

class _RegisterAgentScreenState extends State<RegisterAgentScreen>
    with SingleTickerProviderStateMixin {

  final _formKey      = GlobalKey<FormState>();
  final _fullNameCtrl = TextEditingController();
  final _companyCtrl  = TextEditingController();
  final _phoneCtrl    = TextEditingController();
  final _emailCtrl    = TextEditingController();
  final _passCtrl     = TextEditingController();
  final _confirmCtrl  = TextEditingController();

  bool _showPass      = false;
  bool _showConfirm   = false;
  bool _loading       = false;
  bool _agreedToTerms = false;
  int  _currentStep   = 0;

  late final AnimationController _animCtrl;
  late final Animation<double>   _fadeAnim;

  // ── Helpers ───────────────────────────────────────────────
  _RC get _c => _RC(Provider.of<ThemeProvider>(context, listen: false).isDarkMode);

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

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 600))..forward();
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    for (final c in [_fullNameCtrl, _companyCtrl, _phoneCtrl,
                     _emailCtrl, _passCtrl, _confirmCtrl]) c.dispose();
    super.dispose();
  }

  // ── Validation ────────────────────────────────────────────
  bool _validateCurrentStep() {
    switch (_currentStep) {
      case 0:
        if (_fullNameCtrl.text.trim().length < 3) {
          _showErr(_tr('val_name_short')); return false;
        }
        if (_phoneCtrl.text.trim().length < 9) {
          _showErr(_tr('val_phone_invalid')); return false;
        }
        return true;
      case 1:
        if (_companyCtrl.text.trim().length < 3) {
          _showErr(_tr('val_company_short')); return false;
        }
        return true;
      case 2:
        if (!_emailCtrl.text.contains('@')) {
          _showErr(_tr('val_email_invalid')); return false;
        }
        if (_passCtrl.text.length < 6) {
          _showErr(_tr('val_pass_short')); return false;
        }
        if (_passCtrl.text != _confirmCtrl.text) {
          _showErr(_tr('val_pass_mismatch')); return false;
        }
        if (!_agreedToTerms) {
          _showErr(_tr('val_terms_required')); return false;
        }
        return true;
      default: return true;
    }
  }

  void _nextStep() {
    if (!_validateCurrentStep()) return;
    if (_currentStep < 2) {
      setState(() => _currentStep++);
      _animCtrl.forward(from: 0);
    } else {
      _submit();
    }
  }

  Future<void> _submit() async {
    setState(() => _loading = true);
    HapticFeedback.mediumImpact();

    final auth   = context.read<AuthProvider>();
    final result = await auth.registerAgent(
      email:       _emailCtrl.text.trim(),
      password:    _passCtrl.text,
      fullName:    _fullNameCtrl.text.trim(),
      companyName: _companyCtrl.text.trim(),
      phone:       _phoneCtrl.text.trim(),
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (result.success) {
      HapticFeedback.heavyImpact();
      _showSuccess();
    } else {
      print(result.error);
      _showErr(result.error ?? _tr('val_unexpected'));
    }
  }

  void _showErr(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.error_outline_rounded,
            color: Colors.white, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.w600))),
      ]),
      backgroundColor: _RC.red,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  void _showSuccess() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SuccessDialog(
        title:    _tr('reg_agent_success_title'),
        subtitle: _trFmt('reg_agent_success_sub',
            {'name': _fullNameCtrl.text.trim()}),
        message:  _tr('reg_agent_success_msg'),
        color:    _RC.gold,
        icon:     Icons.business_center_rounded,
        startNowLabel: _tr('start_now'),
        onDone: () {
          Navigator.pop(context);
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
    final isDark   = context.watch<ThemeProvider>().isDarkMode;
    final isArabic = context.watch<LocaleProvider>().locale.languageCode == 'ar';
    final c        = _RC(isDark);
    final isDesk   = Responsive.isDesktop(context);
    final hPad     = isDesk ? 40.0 : 24.0;

    Widget content = Column(children: [
      _buildHeader(c, hPad),
      _buildStepIndicator(c, hPad),
      Expanded(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 24),
            child: Form(
              key: _formKey,
              child: _buildCurrentStep(c),
            ),
          ),
        ),
      ),
      _buildBottomButton(c, hPad),
    ]);

    // Desktop: центрируем в карточке
    if (isDesk) {
      content = Center(child: Container(
        margin: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: c.border)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: content)));
    }

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: c.bg,
        body: Stack(children: [
          _buildBackground(c),
          SafeArea(child: content),
        ]),
      ),
    );
  }

  // ── Background ────────────────────────────────────────────
  Widget _buildBackground(_RC c) => Stack(children: [
    Positioned(top: -80, right: -80,
        child: Container(width: 300, height: 300,
          decoration: BoxDecoration(shape: BoxShape.circle,
            gradient: RadialGradient(colors: [
              _RC.gold.withOpacity(0.08), Colors.transparent])))),
    Positioned(bottom: -60, left: -60,
        child: Container(width: 220, height: 220,
          decoration: BoxDecoration(shape: BoxShape.circle,
            gradient: RadialGradient(colors: [
              _RC.gold.withOpacity(0.05), Colors.transparent])))),
  ]);

  // ── Header ────────────────────────────────────────────────
  Widget _buildHeader(_RC c, double hPad) => Padding(
    padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
    child: Row(children: [
      GestureDetector(
        onTap: () {
          if (_currentStep > 0) {
            setState(() => _currentStep--);
            _animCtrl.forward(from: 0);
          } else {
            Navigator.pop(context);
          }
        },
        child: Container(width: 40, height: 40,
          decoration: BoxDecoration(color: c.surface,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: c.border)),
          child: Icon(Icons.arrow_back_ios_rounded,
            color: c.textMid, size: 16))),
      const SizedBox(width: 14),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('reg_agent_title'),
            style: TextStyle(color: c.textPrim,
              fontSize: 18, fontWeight: FontWeight.w800)),
          Text(_trFmt('reg_agent_step',
              {'step': '${_currentStep + 1}'}),
            style: TextStyle(color: c.textSec, fontSize: 11)),
        ])),
      Container(width: 44, height: 44,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_RC.gold, _RC.goldDk]),
          borderRadius: BorderRadius.circular(13),
          boxShadow: [BoxShadow(color: _RC.gold.withOpacity(0.3),
            blurRadius: 12, offset: const Offset(0, 4))]),
        child: const Icon(Icons.business_center_rounded,
          color: Colors.white, size: 22)),
    ]),
  );

  // ── Step Indicator ────────────────────────────────────────
  Widget _buildStepIndicator(_RC c, double hPad) {
    final labels = [
      _tr('reg_agent_step1_lbl'),
      _tr('reg_agent_step2_lbl'),
      _tr('reg_agent_step3_lbl'),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 0),
      child: Row(children: List.generate(3, (i) {
        final done    = i < _currentStep;
        final current = i == _currentStep;
        return Expanded(child: Row(children: [
          if (i > 0) Expanded(child: Container(
            height: 2, color: done ? _RC.gold : c.border)),
          Column(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: done ? _RC.gold
                    : current ? _RC.gold.withOpacity(0.15) : c.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: done || current ? _RC.gold : c.border,
                  width: current ? 1.5 : 1)),
              child: Center(child: done
                ? const Icon(Icons.check_rounded,
                    color: Colors.white, size: 16)
                : Text('${i+1}', style: TextStyle(
                    color: current ? _RC.goldLt : c.textSec,
                    fontSize: 12, fontWeight: FontWeight.w700)))),
            const SizedBox(height: 4),
            Text(labels[i], style: TextStyle(
              color: done || current ? _RC.goldLt : c.textSec,
              fontSize: 9,
              fontWeight: current ? FontWeight.w700 : FontWeight.w400)),
          ]),
          if (i < 2) Expanded(child: Container(
            height: 2, color: done ? _RC.gold : c.border)),
        ]));
      })),
    );
  }

  Widget _buildCurrentStep(_RC c) {
    switch (_currentStep) {
      case 0: return _buildStep1(c);
      case 1: return _buildStep2(c);
      case 2: return _buildStep3(c);
      default: return const SizedBox.shrink();
    }
  }

  // ── خطوة 1: المعلومات الشخصية ─────────────────────────────
  Widget _buildStep1(_RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _stepTitle(_tr('reg_agent_step1_title'),
          _tr('reg_agent_step1_sub'), c),
      const SizedBox(height: 24),
      _RegField(label: _tr('reg_full_name'), ctrl: _fullNameCtrl,
        icon: Icons.person_rounded, hint: _tr('reg_full_name_hint'),
        color: _RC.gold, c: c),
      const SizedBox(height: 14),
      _RegField(label: _tr('reg_phone'), ctrl: _phoneCtrl,
        icon: Icons.phone_rounded, hint: _tr('reg_phone_hint'),
        inputType: TextInputType.phone, color: _RC.gold, c: c),
      const SizedBox(height: 24),
      _InfoBox(icon: Icons.info_outline_rounded,
        message: _tr('reg_privacy_info'), color: _RC.gold),
    ],
  );

  // ── خطوة 2: بيانات الشركة ─────────────────────────────────
  Widget _buildStep2(_RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _stepTitle(_tr('reg_agent_step2_title'),
          _tr('reg_agent_step2_sub'), c),
      const SizedBox(height: 24),
      _RegField(label: _tr('reg_company'), ctrl: _companyCtrl,
        icon: Icons.business_rounded, hint: _tr('reg_company_hint'),
        color: _RC.gold, c: c),
      const SizedBox(height: 24),
      // معاينة
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _RC.gold.withOpacity(0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _RC.gold.withOpacity(0.2))),
        child: Row(children: [
          Container(width: 48, height: 48,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [_RC.gold, _RC.goldDk]),
              borderRadius: BorderRadius.circular(13)),
            child: Center(child: Text(
              _companyCtrl.text.isNotEmpty
                  ? _companyCtrl.text[0] : '؟',
              style: const TextStyle(color: Colors.white,
                fontSize: 20, fontWeight: FontWeight.w800)))),
          const SizedBox(width: 12),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _companyCtrl.text.isNotEmpty
                    ? _companyCtrl.text
                    : _tr('reg_company_preview'),
                style: TextStyle(
                  color: _companyCtrl.text.isNotEmpty
                      ? c.textPrim : c.textSec,
                  fontSize: 14, fontWeight: FontWeight.w700)),
              Text(_phoneCtrl.text.isNotEmpty
                  ? _phoneCtrl.text : '---',
                style: TextStyle(color: c.textSec, fontSize: 11)),
            ])),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: _RC.gold.withOpacity(0.12),
              borderRadius: BorderRadius.circular(6)),
            child: Text(_tr('reg_agent_badge'),
              style: const TextStyle(color: _RC.goldLt,
                fontSize: 10, fontWeight: FontWeight.w700))),
        ]),
      ),
      const SizedBox(height: 8),
      Text(_tr('reg_preview_label'),
        style: TextStyle(color: c.textSec, fontSize: 10)),
    ],
  );

  // ── خطوة 3: الحساب ────────────────────────────────────────
  Widget _buildStep3(_RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _stepTitle(_tr('reg_agent_step3_title'),
          _tr('reg_agent_step3_sub'), c),
      const SizedBox(height: 24),
      _RegField(label: _tr('reg_email'), ctrl: _emailCtrl,
        icon: Icons.email_rounded, hint: _tr('reg_email_hint'),
        inputType: TextInputType.emailAddress, color: _RC.gold, c: c),
      const SizedBox(height: 14),
      _PassField(label: _tr('reg_password'), ctrl: _passCtrl,
        show: _showPass, color: _RC.gold, c: c,
        onToggle: () => setState(() => _showPass = !_showPass)),
      const SizedBox(height: 14),
      _PassField(label: _tr('reg_confirm_pass'), ctrl: _confirmCtrl,
        show: _showConfirm, color: _RC.gold, c: c,
        onToggle: () => setState(() => _showConfirm = !_showConfirm)),
      const SizedBox(height: 16),
      if (_passCtrl.text.isNotEmpty)
        _PasswordStrength(password: _passCtrl.text, color: _RC.gold,
          weakLbl: _tr('pass_weak'), medLbl: _tr('pass_medium'),
          strongLbl: _tr('pass_strong'), border: c.border),
      const SizedBox(height: 16),
      _TermsRow(agreed: _agreedToTerms, color: _RC.gold,
        border: c.border2, textColor: c.textMid,
        label: _tr('terms_agree'),
        onTap: () => setState(() => _agreedToTerms = !_agreedToTerms)),
    ],
  );

  // ── Bottom Button ─────────────────────────────────────────
  Widget _buildBottomButton(_RC c, double hPad) => Container(
    padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 28),
    decoration: BoxDecoration(
      color: c.bg,
      border: Border(top: BorderSide(
        color: c.border.withOpacity(0.5)))),
    child: SizedBox(width: double.infinity,
      child: ElevatedButton(
        onPressed: _loading ? null : _nextStep,
        style: ElevatedButton.styleFrom(
          backgroundColor: _RC.gold,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _RC.gold.withOpacity(0.3),
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14)),
          elevation: 4,
          shadowColor: _RC.gold.withOpacity(0.4)),
        child: _loading
          ? const SizedBox(width: 22, height: 22,
              child: CircularProgressIndicator(
                color: Colors.white, strokeWidth: 2.5))
          : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(
                _currentStep < 2 ? _tr('next') : _tr('create_account'),
                style: const TextStyle(fontSize: 16,
                  fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              Icon(_currentStep < 2
                ? Icons.arrow_forward_ios_rounded
                : Icons.check_circle_rounded, size: 18),
            ]),
      )),
  );

  Widget _stepTitle(String title, String sub, _RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(color: c.textPrim,
        fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(sub, style: TextStyle(color: c.textSec, fontSize: 12)),
    ],
  );
}

// ============================================================
//  REGISTER DRIVER SCREEN
// ============================================================
class RegisterDriverScreen extends StatefulWidget {
  const RegisterDriverScreen({super.key});
  @override
  State<RegisterDriverScreen> createState() => _RegisterDriverScreenState();
}

class _RegisterDriverScreenState extends State<RegisterDriverScreen>
    with SingleTickerProviderStateMixin {

  final _formKey      = GlobalKey<FormState>();
  final _fullNameCtrl = TextEditingController();
  final _phoneCtrl    = TextEditingController();
  final _truckCtrl    = TextEditingController();
  final _emailCtrl    = TextEditingController();
  final _passCtrl     = TextEditingController();
  final _confirmCtrl  = TextEditingController();

  bool _showPass      = false;
  bool _showConfirm   = false;
  bool _loading       = false;
  bool _agreedToTerms = false;
  int  _currentStep   = 0;

  late final AnimationController _animCtrl;
  late final Animation<double>   _fadeAnim;

  // ── Helpers ───────────────────────────────────────────────
  _RC get _c => _RC(Provider.of<ThemeProvider>(context, listen: false).isDarkMode);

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

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 600))..forward();
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    for (final c in [_fullNameCtrl, _phoneCtrl,
                     _emailCtrl, _passCtrl, _confirmCtrl, _truckCtrl]) c.dispose();
    super.dispose();
  }

  bool _validateStep() {
    switch (_currentStep) {
      case 0:
        if (_fullNameCtrl.text.trim().length < 3) {
          _showErr(_tr('val_name_short')); return false;
        }
        if (_phoneCtrl.text.trim().length < 9) {
          _showErr(_tr('val_phone_invalid')); return false;
        }
        if (_truckCtrl.text.trim().length < 9) {
          _showErr(_tr('val_truck_invalid')); return false;
        }
        return true;
      case 1:
        if (!_emailCtrl.text.contains('@')) {
          _showErr(_tr('val_email_invalid')); return false;
        }
        if (_passCtrl.text.length < 6) {
          _showErr(_tr('val_pass_short')); return false;
        }
        if (_passCtrl.text != _confirmCtrl.text) {
          _showErr(_tr('val_pass_mismatch')); return false;
        }
        if (!_agreedToTerms) {
          _showErr(_tr('val_terms_driver')); return false;
        }
        return true;
      default: return true;
    }
  }

  void _next() {
    if (!_validateStep()) return;
    if (_currentStep < 1) {
      setState(() => _currentStep++);
      _animCtrl.forward(from: 0);
    } else {
      _submit();
    }
  }

  Future<void> _submit() async {
    if (_loading) return; // 🔴 مهم جداً
    setState(() => _loading = true);
    HapticFeedback.mediumImpact();

    final auth   = context.read<AuthProvider>();
    final result = await auth.registerDriver2(
      email:    _emailCtrl.text.trim(),
      password: _passCtrl.text,
      fullName: _fullNameCtrl.text.trim(),
      phone:    _phoneCtrl.text.trim(),
      companyName:    _truckCtrl.text.trim(),
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (result.success) {
      HapticFeedback.heavyImpact();
      _showSuccess();
    } else {
      print(result.error);
      _showErr(result.error ?? _tr('val_driver_unexpected'));
    }
  }

  void _showErr(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.error_outline_rounded,
            color: Colors.white, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.w600))),
      ]),
      backgroundColor: _RC.red,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  void _showSuccess() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SuccessDialog(
        title:    _tr('reg_driver_success_title'),
        subtitle: _trFmt('reg_driver_success_sub',
            {'name': _fullNameCtrl.text.trim()}),
        message:  _tr('reg_driver_success_msg'),
        color:    _RC.emerald,
        icon:     Icons.local_shipping_rounded,
        startNowLabel: _tr('start_now'),
        onDone: () {
          //Navigator.pop(context);
          context.go('/home');
        },
      ),
    );
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark   = context.watch<ThemeProvider>().isDarkMode;
    final isArabic = context.watch<LocaleProvider>().locale.languageCode == 'ar';
    final c        = _RC(isDark);
    final isDesk   = Responsive.isDesktop(context);
    final hPad     = isDesk ? 40.0 : 24.0;

    Widget content = Column(children: [
      _buildHeader(c, hPad),
      _buildStepIndicator(c, hPad),
      Expanded(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 24),
            child: Form(
                key: _formKey, child: _buildCurrentStep(c)),
          ),
        ),
      ),
      _buildBottomBtn(c, hPad),
    ]);

    if (isDesk) {
      content = Center(child: Container(
        margin: const EdgeInsets.symmetric(vertical: 24),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: c.border)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: content)));
    }

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: c.bg,
        body: Stack(children: [
          // خلفية
          Positioned(top: -80, left: -80,
            child: Container(width: 280, height: 280,
              decoration: BoxDecoration(shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  _RC.emerald.withOpacity(0.07), Colors.transparent])))),
          Positioned(bottom: -40, right: -40,
            child: Container(width: 200, height: 200,
              decoration: BoxDecoration(shape: BoxShape.circle,
                gradient: RadialGradient(colors: [
                  _RC.emerald.withOpacity(0.05), Colors.transparent])))),
          SafeArea(child: content),
        ]),
      ),
    );
  }

  Widget _buildHeader(_RC c, double hPad) => Padding(
    padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
    child: Row(children: [
      GestureDetector(
        onTap: () {
          if (_currentStep > 0) {
            setState(() => _currentStep--);
            _animCtrl.forward(from: 0);
          } else {
            Navigator.pop(context);
          }
        },
        child: Container(width: 40, height: 40,
          decoration: BoxDecoration(color: c.card,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: c.border)),
          child: Icon(Icons.arrow_back_ios_rounded,
            color: c.textMid, size: 16))),
      const SizedBox(width: 14),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_tr('reg_driver_title'),
            style: TextStyle(color: c.textPrim,
              fontSize: 18, fontWeight: FontWeight.w800)),
          Text(_trFmt('reg_driver_step',
              {'step': '${_currentStep + 1}'}),
            style: TextStyle(color: c.textSec, fontSize: 11)),
        ])),
      Container(width: 44, height: 44,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [_RC.emerald, _RC.emeraldDk]),
          borderRadius: BorderRadius.circular(13),
          boxShadow: [BoxShadow(color: _RC.emerald.withOpacity(0.3),
            blurRadius: 12, offset: const Offset(0, 4))]),
        child: const Icon(Icons.local_shipping_rounded,
          color: Colors.white, size: 22)),
    ]),
  );

  Widget _buildStepIndicator(_RC c, double hPad) {
    final labels = [
      _tr('reg_driver_step1_lbl'),
      _tr('reg_driver_step2_lbl'),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 0),
      child: Row(children: List.generate(2, (i) {
        final done    = i < _currentStep;
        final current = i == _currentStep;
        return Expanded(child: Row(children: [
          if (i > 0) Expanded(child: Container(
            height: 2, color: done ? _RC.emerald : c.border)),
          Column(children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: done ? _RC.emerald
                    : current ? _RC.emerald.withOpacity(0.12) : c.card,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: done || current ? _RC.emerald : c.border,
                  width: current ? 1.5 : 1)),
              child: Center(child: done
                ? const Icon(Icons.check_rounded,
                    color: Colors.white, size: 18)
                : Text('${i+1}', style: TextStyle(
                    color: current ? _RC.emeraldLt : c.textSec,
                    fontSize: 13, fontWeight: FontWeight.w700)))),
            const SizedBox(height: 4),
            Text(labels[i], style: TextStyle(
              color: done || current ? _RC.emeraldLt : c.textSec,
              fontSize: 10,
              fontWeight: current ? FontWeight.w700 : FontWeight.w400)),
          ]),
          if (i < 1) Expanded(child: Container(
            height: 2, color: done ? _RC.emerald : c.border)),
        ]));
      })),
    );
  }

  Widget _buildCurrentStep(_RC c) {
    switch (_currentStep) {
      case 0: return _buildStep1(c);
      case 1: return _buildStep2(c);
      default: return const SizedBox.shrink();
    }
  }

  Widget _buildStep1(_RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _title(_tr('reg_driver_step1_title'),
          _tr('reg_driver_step1_sub'), c),
      const SizedBox(height: 24),
      _RegField(label: _tr('reg_full_name'), ctrl: _fullNameCtrl,
        icon: Icons.person_rounded, hint: _tr('reg_driver_full_hint'),
        color: _RC.emerald, c: c),
      const SizedBox(height: 24),
      _RegField(label: _tr('reg_phone'), ctrl: _phoneCtrl,
          icon: Icons.phone_rounded, hint: _tr('reg_phone_hint'),
          inputType: TextInputType.phone, color: _RC.emerald, c: c),
      const SizedBox(height: 14),
      _RegField(label: _tr('reg_truck'), ctrl: _truckCtrl,
        icon: Icons.fire_truck_sharp, hint: _tr('reg_truck_hint')
      , color: _RC.emerald, c: c),

      const SizedBox(height: 24),
      _buildDriverPreview(c),
      const SizedBox(height: 24),
      _InfoBox(icon: Icons.shield_rounded,
        message: _tr('reg_driver_info'), color: _RC.emerald),
    ],
  );

  Widget _buildStep2(_RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _title(_tr('reg_driver_step2_title'),
          _tr('reg_driver_step2_sub'), c),
      const SizedBox(height: 24),
      _RegField(label: _tr('reg_email'), ctrl: _emailCtrl,
        icon: Icons.email_rounded, hint: _tr('reg_email_hint'),
        inputType: TextInputType.emailAddress, color: _RC.emerald, c: c),
      const SizedBox(height: 14),
      _PassField(label: _tr('reg_password'), ctrl: _passCtrl,
        show: _showPass, color: _RC.emerald, c: c,
        onToggle: () => setState(() => _showPass = !_showPass)),
      const SizedBox(height: 14),
      _PassField(label: _tr('reg_confirm_pass'), ctrl: _confirmCtrl,
        show: _showConfirm, color: _RC.emerald, c: c,
        onToggle: () => setState(() => _showConfirm = !_showConfirm)),
      if (_passCtrl.text.isNotEmpty) ...[
        const SizedBox(height: 12),
        _PasswordStrength(password: _passCtrl.text, color: _RC.emerald,
          weakLbl: _tr('pass_weak'), medLbl: _tr('pass_medium'),
          strongLbl: _tr('pass_strong'), border: c.border),
      ],
      const SizedBox(height: 16),
      _TermsRow(agreed: _agreedToTerms, color: _RC.emerald,
        border: c.border, textColor: c.textMid,
        label: _tr('terms_agree'),
        onTap: () => setState(() => _agreedToTerms = !_agreedToTerms)),
    ],
  );

  Widget _buildDriverPreview(_RC c) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _RC.emerald.withOpacity(0.05),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: _RC.emerald.withOpacity(0.2))),
    child: Row(children: [
      Container(width: 48, height: 48,
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: [
            _RC.emerald.withOpacity(0.4),
            _RC.emerald.withOpacity(0.15)]),
          borderRadius: BorderRadius.circular(14)),
        child: Center(child: Text(
          _fullNameCtrl.text.isNotEmpty
              ? _fullNameCtrl.text[0] : '?',
          style: const TextStyle(color: _RC.emeraldLt,
            fontSize: 20, fontWeight: FontWeight.w800)))),
      const SizedBox(width: 12),
      Expanded(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _fullNameCtrl.text.isNotEmpty
                ? _fullNameCtrl.text
                : _tr('reg_driver_preview_name'),
            style: TextStyle(
              color: _fullNameCtrl.text.isNotEmpty
                  ? c.textPrim : c.textSec,
              fontSize: 14, fontWeight: FontWeight.w700)),
          Text(_phoneCtrl.text.isNotEmpty
              ? _phoneCtrl.text : '---',
            style: TextStyle(color: c.textSec, fontSize: 11)),
        ])),
      Column(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: _RC.emerald.withOpacity(0.1),
            borderRadius: BorderRadius.circular(6)),
          child: Text(_tr('reg_driver_badge'), style: const TextStyle(
            color: _RC.emeraldLt, fontSize: 10,
            fontWeight: FontWeight.w700))),
        const SizedBox(height: 4),
        const Text('100 ★', style: TextStyle(
          color: _RC.emerald, fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    ]),
  );

  Widget _buildBottomBtn(_RC c, double hPad) => Container(
    padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 28),
    decoration: BoxDecoration(
      color: c.bg,
      border: Border(top: BorderSide(
        color: c.border.withOpacity(0.5)))),
    child: SizedBox(width: double.infinity,
      child: ElevatedButton(
        onPressed: _loading ? null : _next,
        style: ElevatedButton.styleFrom(
          backgroundColor: _RC.emerald,
          foregroundColor: Colors.white,
          disabledBackgroundColor: _RC.emerald.withOpacity(0.3),
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14)),
          elevation: 4,
          shadowColor: _RC.emerald.withOpacity(0.4)),
        child: _loading
          ? const SizedBox(width: 22, height: 22,
              child: CircularProgressIndicator(
                color: Colors.white, strokeWidth: 2.5))
          : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(_currentStep < 1 ? _tr('next') : _tr('create_account'),
                style: const TextStyle(fontSize: 16,
                  fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              Icon(_currentStep < 1
                ? Icons.arrow_forward_ios_rounded
                : Icons.check_circle_rounded, size: 18),
            ]),
      )),
  );

  Widget _title(String t, String s, _RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(t, style: TextStyle(color: c.textPrim,
        fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(s, style: TextStyle(color: c.textSec, fontSize: 12)),
    ],
  );
}




// ============================================================
//  REGISTER gate SCREEN
// ============================================================


class RegisterGateScreen extends StatefulWidget {
  const RegisterGateScreen({super.key});
  @override
  State<RegisterGateScreen> createState() => _RegisterGateScreenState();
}

class _RegisterGateScreenState extends State<RegisterGateScreen>
    with SingleTickerProviderStateMixin {

  final _formKey      = GlobalKey<FormState>();
  final _fullNameCtrl = TextEditingController();
  final _phoneCtrl    = TextEditingController();
  final _emailCtrl    = TextEditingController();
  final _passCtrl     = TextEditingController();
  final _confirmCtrl  = TextEditingController();

  bool _showPass      = false;
  bool _showConfirm   = false;
  bool _loading       = false;
  bool _agreedToTerms = false;
  int  _currentStep   = 0;

  late final AnimationController _animCtrl;
  late final Animation<double>   _fadeAnim;

  // ── Helpers ───────────────────────────────────────────────
  _RC get _c => _RC(Provider.of<ThemeProvider>(context, listen: false).isDarkMode);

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

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 600))..forward();
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    for (final c in [_fullNameCtrl, _phoneCtrl,
      _emailCtrl, _passCtrl, _confirmCtrl]) c.dispose();
    super.dispose();
  }

  bool _validateStep() {
    switch (_currentStep) {
      case 0:
        if (_fullNameCtrl.text.trim().length < 3) {
          _showErr(_tr('val_name_short')); return false;
        }
        if (_phoneCtrl.text.trim().length < 9) {
          _showErr(_tr('val_phone_invalid')); return false;
        }
        return true;
      case 1:
        if (!_emailCtrl.text.contains('@')) {
          _showErr(_tr('val_email_invalid')); return false;
        }
        if (_passCtrl.text.length < 6) {
          _showErr(_tr('val_pass_short')); return false;
        }
        if (_passCtrl.text != _confirmCtrl.text) {
          _showErr(_tr('val_pass_mismatch')); return false;
        }
        if (!_agreedToTerms) {
          _showErr(_tr('val_terms_driver')); return false;
        }
        return true;
      default: return true;
    }
  }

  void _next() {
    if (!_validateStep()) return;
    if (_currentStep < 1) {
      setState(() => _currentStep++);
      _animCtrl.forward(from: 0);
    } else {
      _submit();
    }
  }

  Future<void> _submit() async {
    if (_loading) return; // 🔴 مهم جداً
    setState(() => _loading = true);
    HapticFeedback.mediumImpact();

    final auth   = context.read<AuthProvider>();
    final result = await auth.registerGate(
      companyName: "",
      email:    _emailCtrl.text.trim(),
      password: _passCtrl.text,
      fullName: _fullNameCtrl.text.trim(),
      phone:    _phoneCtrl.text.trim(),
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (result.success) {
      HapticFeedback.heavyImpact();
      _showSuccess();
    } else {
      print(result.error);
      _showErr(result.error ?? _tr('val_gate_unexpected'));
    }
  }

  void _showErr(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.error_outline_rounded,
            color: Colors.white, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(msg, style: const TextStyle(
            color: Colors.white, fontWeight: FontWeight.w600))),
      ]),
      backgroundColor: _RC.red,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  void _showSuccess() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SuccessDialog(
        title:    _tr('reg_gate_success_title'),
        subtitle: _trFmt('reg_gate_success_sub',
            {'name': _fullNameCtrl.text.trim()}),
        message:  _tr('reg_gate_success_msg'),
        color:    _RC.emerald,
        icon:     Icons.local_shipping_rounded,
        startNowLabel: _tr('start_now'),
        onDone: () {
          Navigator.pop(context);
          context.go('/home');
        },
      ),
    );
  }

  // ============================================================
  //  BUILD
  // ============================================================
  @override
  Widget build(BuildContext context) {
    final isDark   = context.watch<ThemeProvider>().isDarkMode;
    final isArabic = context.watch<LocaleProvider>().locale.languageCode == 'ar';
    final c        = _RC(isDark);
    final isDesk   = Responsive.isDesktop(context);
    final hPad     = isDesk ? 40.0 : 24.0;

    Widget content = Column(children: [
      _buildHeader(c, hPad),
      _buildStepIndicator(c, hPad),
      Expanded(
        child: FadeTransition(
          opacity: _fadeAnim,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 24),
            child: Form(
                key: _formKey, child: _buildCurrentStep(c)),
          ),
        ),
      ),
      _buildBottomBtn(c, hPad),
    ]);

    if (isDesk) {
      content = Center(child: Container(
          margin: const EdgeInsets.symmetric(vertical: 24),
          decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.border)),
          child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: content)));
    }

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: c.bg,
        body: Stack(children: [
          // خلفية
          Positioned(top: -80, left: -80,
              child: Container(width: 280, height: 280,
                  decoration: BoxDecoration(shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        _RC.emerald.withOpacity(0.07), Colors.transparent])))),
          Positioned(bottom: -40, right: -40,
              child: Container(width: 200, height: 200,
                  decoration: BoxDecoration(shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        _RC.emerald.withOpacity(0.05), Colors.transparent])))),
          SafeArea(child: content),
        ]),
      ),
    );
  }

  Widget _buildHeader(_RC c, double hPad) => Padding(
    padding: EdgeInsets.fromLTRB(hPad, 16, hPad, 0),
    child: Row(children: [
      GestureDetector(
          onTap: () {
            if (_currentStep > 0) {
              setState(() => _currentStep--);
              _animCtrl.forward(from: 0);
            } else {
              Navigator.pop(context);
            }
          },
          child: Container(width: 40, height: 40,
              decoration: BoxDecoration(color: c.card,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: c.border)),
              child: Icon(Icons.arrow_back_ios_rounded,
                  color: c.textMid, size: 16))),
      const SizedBox(width: 14),
      Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_tr('reg_gate_title'),
                style: TextStyle(color: c.textPrim,
                    fontSize: 18, fontWeight: FontWeight.w800)),
            Text(_trFmt('reg_gate_step',
                {'step': '${_currentStep + 1}'}),
                style: TextStyle(color: c.textSec, fontSize: 11)),
          ])),
      Container(width: 44, height: 44,
          decoration: BoxDecoration(
              gradient: const LinearGradient(
                  colors: [_RC.emerald, _RC.emeraldDk]),
              borderRadius: BorderRadius.circular(13),
              boxShadow: [BoxShadow(color: _RC.emerald.withOpacity(0.3),
                  blurRadius: 12, offset: const Offset(0, 4))]),
          child: const Icon(Icons.local_shipping_rounded,
              color: Colors.white, size: 22)),
    ]),
  );

  Widget _buildStepIndicator(_RC c, double hPad) {
    final labels = [
      _tr('reg_gate_step1_lbl'),
      _tr('reg_gate_step2_lbl'),
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 0),
      child: Row(children: List.generate(2, (i) {
        final done    = i < _currentStep;
        final current = i == _currentStep;
        return Expanded(child: Row(children: [
          if (i > 0) Expanded(child: Container(
              height: 2, color: done ? _RC.emerald : c.border)),
          Column(children: [
            AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 36, height: 36,
                decoration: BoxDecoration(
                    color: done ? _RC.emerald
                        : current ? _RC.emerald.withOpacity(0.12) : c.card,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                        color: done || current ? _RC.emerald : c.border,
                        width: current ? 1.5 : 1)),
                child: Center(child: done
                    ? const Icon(Icons.check_rounded,
                    color: Colors.white, size: 18)
                    : Text('${i+1}', style: TextStyle(
                    color: current ? _RC.emeraldLt : c.textSec,
                    fontSize: 13, fontWeight: FontWeight.w700)))),
            const SizedBox(height: 4),
            Text(labels[i], style: TextStyle(
                color: done || current ? _RC.emeraldLt : c.textSec,
                fontSize: 10,
                fontWeight: current ? FontWeight.w700 : FontWeight.w400)),
          ]),
          if (i < 1) Expanded(child: Container(
              height: 2, color: done ? _RC.emerald : c.border)),
        ]));
      })),
    );
  }

  Widget _buildCurrentStep(_RC c) {
    switch (_currentStep) {
      case 0: return _buildStep1(c);
      case 1: return _buildStep2(c);
      default: return const SizedBox.shrink();
    }
  }

  Widget _buildStep1(_RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _title(_tr('reg_gate_step1_title'),
          _tr('reg_gate_step1_sub'), c),
      const SizedBox(height: 24),
      _RegField(label: _tr('reg_full_name'), ctrl: _fullNameCtrl,
          icon: Icons.person_rounded, hint: _tr('reg_gate_full_hint'),
          color: _RC.emerald, c: c),
      const SizedBox(height: 14),
      _RegField(label: _tr('reg_phone'), ctrl: _phoneCtrl,
          icon: Icons.phone_rounded, hint: _tr('reg_phone_hint'),
          inputType: TextInputType.phone, color: _RC.emerald, c: c),
      const SizedBox(height: 24),
      _buildDriverPreview(c),
      const SizedBox(height: 24),
      _InfoBox(icon: Icons.shield_rounded,
          message: _tr('reg_gate_info'), color: _RC.emerald),
    ],
  );

  Widget _buildStep2(_RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _title(_tr('reg_gate_step2_title'),
          _tr('reg_gate_step2_sub'), c),
      const SizedBox(height: 24),
      _RegField(label: _tr('reg_email'), ctrl: _emailCtrl,
          icon: Icons.email_rounded, hint: _tr('reg_email_hint'),
          inputType: TextInputType.emailAddress, color: _RC.emerald, c: c),
      const SizedBox(height: 14),
      _PassField(label: _tr('reg_password'), ctrl: _passCtrl,
          show: _showPass, color: _RC.emerald, c: c,
          onToggle: () => setState(() => _showPass = !_showPass)),
      const SizedBox(height: 14),
      _PassField(label: _tr('reg_confirm_pass'), ctrl: _confirmCtrl,
          show: _showConfirm, color: _RC.emerald, c: c,
          onToggle: () => setState(() => _showConfirm = !_showConfirm)),
      if (_passCtrl.text.isNotEmpty) ...[
        const SizedBox(height: 12),
        _PasswordStrength(password: _passCtrl.text, color: _RC.emerald,
            weakLbl: _tr('pass_weak'), medLbl: _tr('pass_medium'),
            strongLbl: _tr('pass_strong'), border: c.border),
      ],
      const SizedBox(height: 16),
      _TermsRow(agreed: _agreedToTerms, color: _RC.emerald,
          border: c.border, textColor: c.textMid,
          label: _tr('terms_agree'),
          onTap: () => setState(() => _agreedToTerms = !_agreedToTerms)),
    ],
  );

  Widget _buildDriverPreview(_RC c) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
        color: _RC.emerald.withOpacity(0.05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _RC.emerald.withOpacity(0.2))),
    child: Row(children: [
      Container(width: 48, height: 48,
          decoration: BoxDecoration(
              gradient: LinearGradient(colors: [
                _RC.emerald.withOpacity(0.4),
                _RC.emerald.withOpacity(0.15)]),
              borderRadius: BorderRadius.circular(14)),
          child: Center(child: Text(
              _fullNameCtrl.text.isNotEmpty
                  ? _fullNameCtrl.text[0] : '?',
              style: const TextStyle(color: _RC.emeraldLt,
                  fontSize: 20, fontWeight: FontWeight.w800)))),
      const SizedBox(width: 12),
      Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                _fullNameCtrl.text.isNotEmpty
                    ? _fullNameCtrl.text
                    : _tr('reg_gate_preview_name'),
                style: TextStyle(
                    color: _fullNameCtrl.text.isNotEmpty
                        ? c.textPrim : c.textSec,
                    fontSize: 14, fontWeight: FontWeight.w700)),
            Text(_phoneCtrl.text.isNotEmpty
                ? _phoneCtrl.text : '---',
                style: TextStyle(color: c.textSec, fontSize: 11)),
          ])),
      Column(children: [
        Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
                color: _RC.emerald.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6)),
            child: Text(_tr('reg_gate_badge'), style: const TextStyle(
                color: _RC.emeraldLt, fontSize: 10,
                fontWeight: FontWeight.w700))),
        const SizedBox(height: 4),
        const Text('100 ★', style: TextStyle(
            color: _RC.emerald, fontSize: 11, fontWeight: FontWeight.w700)),
      ]),
    ]),
  );

  Widget _buildBottomBtn(_RC c, double hPad) => Container(
    padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 28),
    decoration: BoxDecoration(
        color: c.bg,
        border: Border(top: BorderSide(
            color: c.border.withOpacity(0.5)))),
    child: SizedBox(width: double.infinity,
        child: ElevatedButton(
          onPressed: _loading ? null : _next,
          style: ElevatedButton.styleFrom(
              backgroundColor: _RC.emerald,
              foregroundColor: Colors.white,
              disabledBackgroundColor: _RC.emerald.withOpacity(0.3),
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
              elevation: 4,
              shadowColor: _RC.emerald.withOpacity(0.4)),
          child: _loading
              ? const SizedBox(width: 22, height: 22,
              child: CircularProgressIndicator(
                  color: Colors.white, strokeWidth: 2.5))
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(_currentStep < 1 ? _tr('next') : _tr('create_account'),
                style: const TextStyle(fontSize: 16,
                    fontWeight: FontWeight.w800)),
            const SizedBox(width: 8),
            Icon(_currentStep < 1
                ? Icons.arrow_forward_ios_rounded
                : Icons.check_circle_rounded, size: 18),
          ]),
        )),
  );

  Widget _title(String t, String s, _RC c) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(t, style: TextStyle(color: c.textPrim,
          fontSize: 20, fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(s, style: TextStyle(color: c.textSec, fontSize: 12)),
    ],
  );
}

// ============================================================
//  SHARED WIDGETS
// ============================================================

/// حقل نص عام يتكيف مع الثيم
class _RegField extends StatelessWidget {
  final String                label;
  final TextEditingController ctrl;
  final IconData              icon;
  final String                hint;
  final Color                 color;
  final _RC                   c;
  final TextInputType?        inputType;

  const _RegField({
    required this.label, required this.ctrl,
    required this.icon,  required this.hint,
    required this.color, required this.c,
    this.inputType,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: c.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: c.border)),
    child: TextField(
      controller:   ctrl,
      keyboardType: inputType,
      style: TextStyle(color: c.textPrim, fontSize: 14),
      onChanged: (_) => (context as Element).markNeedsBuild(),
      decoration: InputDecoration(
        labelText:  label,
        labelStyle: TextStyle(color: c.textSec, fontSize: 12),
        hintText:   hint,
        hintStyle:  TextStyle(color: c.textSec, fontSize: 12),
        prefixIcon: Icon(icon, color: color, size: 18),
        border:     InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14, vertical: 16))));
}

/// حقل كلمة المرور
class _PassField extends StatelessWidget {
  final TextEditingController ctrl;
  final String       label;
  final bool         show;
  final VoidCallback onToggle;
  final Color        color;
  final _RC          c;

  const _PassField({
    required this.ctrl,    required this.label,
    required this.show,    required this.onToggle,
    required this.color,   required this.c,
  });

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: c.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: c.border)),
    child: TextField(
      controller:  ctrl,
      obscureText: !show,
      style: TextStyle(color: c.textPrim, fontSize: 14),
      onChanged:   (_) => (context as Element).markNeedsBuild(),
      decoration: InputDecoration(
        labelText:  label,
        labelStyle: TextStyle(color: c.textSec, fontSize: 12),
        prefixIcon: Icon(Icons.lock_rounded, color: color, size: 18),
        suffixIcon: GestureDetector(
          onTap: onToggle,
          child: Icon(
            show ? Icons.visibility_off_rounded
                 : Icons.visibility_rounded,
            color: c.textSec, size: 18)),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14, vertical: 16))));
}

/// قوة كلمة المرور
class _PasswordStrength extends StatelessWidget {
  final String password;
  final Color  color;
  final String weakLbl;
  final String medLbl;
  final String strongLbl;
  final Color  border;

  const _PasswordStrength({
    required this.password, required this.color,
    required this.weakLbl,  required this.medLbl,
    required this.strongLbl, required this.border,
  });

  int get _strength {
    int s = 0;
    if (password.length >= 6)  s++;
    if (password.length >= 10) s++;
    if (password.contains(RegExp(r'[A-Z]'))) s++;
    if (password.contains(RegExp(r'[0-9]'))) s++;
    if (password.contains(RegExp(r'[!@#\$%^&*]'))) s++;
    return s;
  }

  @override
  Widget build(BuildContext context) {
    final s   = _strength;
    final pct = s / 5.0;
    final lbl = s <= 1 ? weakLbl : s <= 3 ? medLbl : strongLbl;
    final c   = s <= 1 ? const Color(0xFFEF4444)
        : s <= 3 ? const Color(0xFFF59E0B) : color;

    return Row(children: [
      Expanded(child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: pct,
          backgroundColor: border,
          valueColor: AlwaysStoppedAnimation(c),
          minHeight: 5))),
      const SizedBox(width: 10),
      Text(lbl, style: TextStyle(
        color: c, fontSize: 11, fontWeight: FontWeight.w600)),
    ]);
  }
}

/// صف الموافقة على الشروط
class _TermsRow extends StatelessWidget {
  final bool         agreed;
  final Color        color;
  final Color        border;
  final Color        textColor;
  final String       label;
  final VoidCallback onTap;

  const _TermsRow({
    required this.agreed,    required this.color,
    required this.border,    required this.textColor,
    required this.label,     required this.onTap,
  });

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 22, height: 22,
        decoration: BoxDecoration(
          color: agreed ? color : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: agreed ? color : border, width: 1.5)),
        child: agreed
          ? const Icon(Icons.check_rounded,
              color: Colors.white, size: 14)
          : null),
      const SizedBox(width: 10),
      Expanded(child: Text(label,
        style: TextStyle(color: textColor,
          fontSize: 12, height: 1.5))),
    ]),
  );
}

/// صندوق معلومات
class _InfoBox extends StatelessWidget {
  final IconData icon;
  final String   message;
  final Color    color;
  const _InfoBox({required this.icon, required this.message,
    required this.color});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: color.withOpacity(0.06),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: color.withOpacity(0.2))),
    child: Row(children: [
      Icon(icon, color: color, size: 16),
      const SizedBox(width: 8),
      Expanded(child: Text(message,
        style: TextStyle(color: color.withOpacity(0.8),
          fontSize: 11, height: 1.4))),
    ]));
}

/// نافذة النجاح
class _SuccessDialog extends StatefulWidget {
  final String    title;
  final String    subtitle;
  final String    message;
  final Color     color;
  final IconData  icon;
  final String    startNowLabel;
  final VoidCallback onDone;

  const _SuccessDialog({
    required this.title,       required this.subtitle,
    required this.message,     required this.color,
    required this.icon,        required this.startNowLabel,
    required this.onDone,
  });

  @override
  State<_SuccessDialog> createState() => _SuccessDialogState();
}

class _SuccessDialogState extends State<_SuccessDialog>
    with SingleTickerProviderStateMixin {

  late final AnimationController _ctrl;
  late final Animation<double>   _scaleAnim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this,
        duration: const Duration(milliseconds: 600))..forward();
    _scaleAnim = CurvedAnimation(
        parent: _ctrl, curve: Curves.elasticOut);
  }

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeProvider>().isDarkMode;
    final c      = _RC(isDark);

    return Dialog(
      backgroundColor: Colors.transparent,
      child: ScaleTransition(
        scale: _scaleAnim,
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: widget.color.withOpacity(0.3), width: 1.5)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 90, height: 90,
              decoration: BoxDecoration(
                color: widget.color.withOpacity(0.12),
                shape: BoxShape.circle,
                border: Border.all(
                  color: widget.color.withOpacity(0.3), width: 2)),
              child: Icon(widget.icon,
                color: widget.color, size: 44)),
            const SizedBox(height: 20),
            Text(widget.title, style: TextStyle(
              color: c.textPrim, fontSize: 20,
              fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(widget.subtitle, style: TextStyle(
              color: widget.color, fontSize: 15,
              fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            Text(widget.message,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMid,
                fontSize: 13, height: 1.6)),
            const SizedBox(height: 24),
            SizedBox(width: double.infinity,
              child: ElevatedButton(
                onPressed: widget.onDone,
                style: ElevatedButton.styleFrom(
                  backgroundColor: widget.color,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12))),
                child: Text(widget.startNowLabel,
                  style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w800)))),
          ]),
        ),
      ),
    );
  }
}
