


import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import 'package:port_management_system/core/localization/l10n.dart';
import 'package:provider/provider.dart';

import '../../core/config/themeprovider.dart';
import '../../core/localization/locale_provider.dart';
import 'AuthProvider.dart';

// ─────────────────────────────────────────────────────────────
//  PALETTE — متوافقة مع ثيم التطبيق (Emerald / Teal)
// ─────────────────────────────────────────────────────────────
class _C {
  // ── خلفيات ──────────────────────────────────────────────────
  static const bgDark       = Color(0xFF080F0F);
  static const surfaceDark  = Color(0xFF0D1A1A);
  static const cardDark     = Color(0xFF112020);
  static const borderDark   = Color(0xFF1A3030);

  static const bgLight      = Color(0xFFF0FDF4);
  static const surfaceLight = Color(0xFFFFFFFF);
  static const cardLight    = Color(0xFFECFDF5);
  static const borderLight  = Color(0xFFBBF7D0);

  // ── نصوص ────────────────────────────────────────────────────
  static const textDark     = Color(0xFFF0FDF4);   // primary dark
  static const textPrimL    = Color(0xFF134E4A);   // primary light
  static const textSec      = Color(0xFF6B7280);
  static const textMid      = Color(0xFF9CA3AF);

  // ── accent (ثابتة) ──────────────────────────────────────────
  static const emerald      = Color(0xFF10B981);
  static const emeraldLt    = Color(0xFF34D399);
  static const emeraldDk    = Color(0xFF059669);
  static const emeraldGlow  = Color(0xFF6EE7B7);   // للـ glow/subtle
  static const warning      = Color(0xFFF59E0B);
  static const danger       = Color(0xFFEF4444);
  static const dangerBg     = Color(0xFFFEF2F2);

  // ── helpers ──────────────────────────────────────────────────
  static Color bg(bool dark)      => dark ? bgDark      : bgLight;
  static Color surface(bool dark) => dark ? surfaceDark : surfaceLight;
  static Color card(bool dark)    => dark ? cardDark    : cardLight;
  static Color border(bool dark)  => dark ? borderDark  : borderLight;
  static Color textP(bool dark)   => dark ? textDark    : textPrimL;
}

// ─────────────────────────────────────────────────────────────
//  LOGIN PAGE
// ─────────────────────────────────────────────────────────────
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage>
    with SingleTickerProviderStateMixin {

  final _emailCtrl    = TextEditingController();
  final _passCtrl     = TextEditingController();
  final _formKey      = GlobalKey<FormState>();
  bool  _obscure      = true;
  bool  _emailTouched = false;
  bool  _passTouched  = false;

  late final AnimationController _animCtrl;
  late final Animation<Offset>   _slideAnim;
  late final Animation<double>   _fadeAnim;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 750));
    _slideAnim = Tween<Offset>(
      begin: const Offset(0, 0.10),
      end:   Offset.zero,
    ).animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeOutCubic));
    _fadeAnim = CurvedAnimation(parent: _animCtrl, curve: Curves.easeOut);
    WidgetsBinding.instance.addPostFrameCallback((_) => _animCtrl.forward());
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  // ─────────────────────────────────────────────────────────────
  //  BUILD
  // ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final auth    = context.watch<AuthProvider>();
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final screenH = MediaQuery.of(context).size.height;
    final topH    = screenH * 0.40;

    return Scaffold(
      backgroundColor: _C.bg(isDark),
      body: Stack(
        children: [
          // خلفية رسومية
          Positioned.fill(child: CustomPaint(
            painter: _EmeraldBgPainter(isDark: isDark),
          )),

          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // ── الجزء العلوي: الشعار + الرسم ───────────────
                SizedBox(
                  height: topH,
                  child: FadeTransition(
                    opacity: _fadeAnim,
                    child: _buildHero(context, isDark),
                  ),
                ),
                // ── بطاقة النموذج ────────────────────────────
                Expanded(
                  child: SlideTransition(
                    position: _slideAnim,
                    child: FadeTransition(
                      opacity: _fadeAnim,
                      child: _buildFormCard(context, auth, isDark),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  //  HERO
  // ─────────────────────────────────────────────────────────────
  Widget _buildHero(BuildContext context, bool isDark) {
    return Column(
      children: [
        const SizedBox(height: 24),
        // الشعار
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // مربع الشعار بـ emerald
            Container(
              width: 38, height: 38,
              decoration: BoxDecoration(
                color: _C.emerald,
                borderRadius: BorderRadius.circular(11),
                boxShadow: [
                  BoxShadow(
                    color: _C.emerald.withOpacity(.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Text(
                'SP',
                style: TextStyle(
                  color:      Colors.white,
                  fontSize:   13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .5,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              'Smart Port',
              style: TextStyle(
                color:      _C.textP(isDark),
                fontSize:   21,
                fontWeight: FontWeight.w800,
                letterSpacing: .2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          context.tr('----------'),
          style: TextStyle(
            color:        _C.emerald.withOpacity(.75),
            fontSize:     10,
            letterSpacing: 1.6,
            fontWeight:   FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        // خط emerald
        Container(
          width: 42, height: 2,
          decoration: BoxDecoration(
            color:        _C.emerald,
            borderRadius: BorderRadius.circular(1),
          ),
        ),
        Expanded(
          child: Lottie.asset(
            'assets/animations/Carloading.json',
            width: 400, // تصغير الحجم قليلاً لتناسق أفضل
            repeat: true,
          ),
        ),
        const SizedBox(height: 16),
        const SizedBox(height: 14),
        // رسم الميناء
        Expanded(
          child: CustomPaint(
            painter: _PortPainter(isDark: isDark),
            child: const SizedBox.expand(),
          ),
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────────────────────
  //  FORM CARD
  // ─────────────────────────────────────────────────────────────
  Widget _buildFormCard(BuildContext context, AuthProvider auth, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: _C.surface(isDark),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border(
          top:   BorderSide(color: _C.border(isDark), width: 1),
          left:  BorderSide(color: _C.border(isDark), width: .5),
          right: BorderSide(color: _C.border(isDark), width: .5),
        ),
        boxShadow: [
          BoxShadow(
            color: _C.emerald.withOpacity(isDark ? .08 : .06),
            blurRadius: 28,
            offset:     const Offset(0, -6),
          ),
        ],
      ),
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24, 28, 24,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── مؤشر الـ handle ──
                Center(
                  child: Container(
                    width: 36, height: 3.5,
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color:        _C.border(isDark),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // ── العنوان ──────────────────────────────────
                Text(
                  context.tr('login_title'),
                  style: TextStyle(
                    color:      _C.textP(isDark),
                    fontSize:   22,
                    fontWeight: FontWeight.w800,
                    height:     1.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  context.tr('login_subtitle'),
                  style: const TextStyle(
                    color:    _C.textSec,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 26),

                // ── حقل البريد ─────────────────────────────
                _EmeraldField(
                  controller:  _emailCtrl,
                  label:       context.tr('email'),
                  hint:        'example@port.dz',
                  icon:        Icons.alternate_email_rounded,
                  keyboardType: TextInputType.emailAddress,
                  isDark:      isDark,
                  touched:     _emailTouched,
                  onChanged:   (_) => setState(() => _emailTouched = true),
                  validator: (v) {
                    if (!_emailTouched) return null;
                    if (v == null || v.trim().isEmpty) {
                      return context.tr('email_required');
                    }
                    if (!v.contains('@')) return context.tr('email_invalid');
                    return null;
                  },
                ),
                const SizedBox(height: 14),

                // ── حقل كلمة المرور ────────────────────────
                _EmeraldField(
                  controller:  _passCtrl,
                  label:       context.tr('password'),
                  hint:        '••••••••••',
                  icon:        Icons.lock_outline_rounded,
                  isDark:      isDark,
                  touched:     _passTouched,
                  obscureText: _obscure,
                  onChanged:   (_) => setState(() => _passTouched = true),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscure
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size:  18,
                      color: _C.textSec,
                    ),
                    onPressed:   () => setState(() => _obscure = !_obscure),
                    splashRadius: 18,
                  ),
                  validator: (v) {
                    if (!_passTouched) return null;
                    if (v == null || v.isEmpty) {
                      return context.tr('password_required');
                    }
                    if (v.length < 6) return context.tr('password_short');
                    return null;
                  },
                ),
                const SizedBox(height: 26),

                // ── زر الدخول ──────────────────────────────
                _EmeraldButton(
                  isLoading: auth.isLoading,
                  onTap:     () => _login(context),
                  label:     context.tr('login'),
                ),
                const SizedBox(height: 18),

                // ── فاصل ────────────────────────────────────
                Row(children: [
                  Expanded(child: Divider(
                      color: _C.border(isDark), height: 1)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      context.tr('or'),
                      style: const TextStyle(
                          color: _C.textSec, fontSize: 11),
                    ),
                  ),
                  Expanded(child: Divider(
                      color: _C.border(isDark), height: 1)),
                ]),
                const SizedBox(height: 16),

                // ── تسجيل سائق ─────────────────────────────
                Center(
                  child: TextButton(
                    onPressed: () => context.push('/registerdriverscreen'),
                    style: TextButton.styleFrom(
                      foregroundColor: _C.emerald,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                            color: _C.emerald.withOpacity(.3)),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.person_add_alt_1_rounded,
                            size: 15),
                        const SizedBox(width: 6),
                        Text(
                          context.tr('registerdriverscreen'),
                          style: const TextStyle(
                            fontSize:   12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // ── أدوات (لغة + ثيم) ──────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _UtilBtn(
                      icon:   Icons.language_rounded,
                      label:  Localizations.localeOf(context).languageCode == 'ar'
                          ? 'Français'
                          : 'العربية',
                      isDark: isDark,
                      onTap:  () => context.read<LocaleProvider>()
                          .toggleLanguage(),
                    ),
                    _UtilBtn(
                      icon:   isDark
                          ? Icons.light_mode_rounded
                          : Icons.dark_mode_rounded,
                      label:  isDark
                          ? context.tr('light_mode')
                          : context.tr('dark_mode'),
                      isDark: isDark,
                      onTap:  () => context.read<ThemeProvider>()
                          .toggleTheme(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────
  //  LOGIC
  // ─────────────────────────────────────────────────────────────
  Future<void> _login(BuildContext context) async {
    setState(() { _emailTouched = true; _passTouched = true; });
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final auth = context.read<AuthProvider>();
    try {
      await auth.login(
        _emailCtrl.text.trim(),
        _passCtrl.text.trim(),
      );
      if (auth.isLoggedIn && mounted) context.go('/home');
    } catch (e) {
      if (mounted) _showError(context, _friendlyError(context, e.toString()));
    }
  }

  String _friendlyError(BuildContext ctx, String raw) {
    if (raw.contains('Invalid login credentials')) {
      return ctx.tr('auth_invalid_credentials') ?? 'بيانات الدخول غير صحيحة';
    }
    if (raw.contains('Email not confirmed')) {
      return ctx.tr('auth_email_not_confirmed') ?? 'لم يتم تأكيد البريد الإلكتروني';
    }
    if (raw.contains('rate limit')) {
      return ctx.tr('auth_too_many_requests') ?? 'محاولات كثيرة، جرب لاحقاً';
    }
    return ctx.tr('auth_error_occurred') ?? 'حدث خطأ غير متوقع';
  }

  void _showError(BuildContext context, String message) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _C.danger.withOpacity(.15),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.error_outline_rounded,
                color: _C.danger, size: 16),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color:      _C.textP(isDark),
                fontSize:   13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ]),
        backgroundColor: _C.surface(isDark),
        behavior:  SnackBarBehavior.floating,
        shape:     RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: _C.danger, width: 1),
        ),
        margin:    const EdgeInsets.all(16),
        duration:  const Duration(seconds: 4),
        action: SnackBarAction(
          label:     context.tr('retry') ?? 'إعادة',
          textColor: _C.emerald,
          onPressed: () => _login(context),
        ),
      ));
  }
}

// ─────────────────────────────────────────────────────────────
//  WIDGET — حقل إدخال Emerald
// ─────────────────────────────────────────────────────────────
class _EmeraldField extends StatelessWidget {
  final TextEditingController controller;
  final String      label;
  final String      hint;
  final IconData    icon;
  final bool        isDark;
  final bool        touched;
  final bool        obscureText;
  final TextInputType? keyboardType;
  final Widget?     suffixIcon;
  final void Function(String)? onChanged;
  final String? Function(String?)? validator;

  const _EmeraldField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.isDark,
    required this.touched,
    this.obscureText  = false,
    this.keyboardType,
    this.suffixIcon,
    this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    final bg        = _C.card(isDark);
    final bdrColor  = _C.border(isDark);
    final labelClr  = isDark ? _C.emeraldGlow.withOpacity(.7) : _C.emeraldDk;
    final textClr   = _C.textP(isDark);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // تسمية الحقل
        Padding(
          padding: const EdgeInsets.only(right: 4, bottom: 6),
          child: Text(
            label,
            style: TextStyle(
              color:      labelClr,
              fontSize:   11,
              fontWeight: FontWeight.w600,
              letterSpacing: .4,
            ),
          ),
        ),
        TextFormField(
          controller:    controller,
          obscureText:   obscureText,
          keyboardType:  keyboardType,
          onChanged:     onChanged,
          validator:     validator,
          style: TextStyle(
            color:      textClr,
            fontSize:   14,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText:  hint,
            hintStyle: TextStyle(
              color:      isDark ? Colors.white12 : _C.textMid,
              fontSize:   13,
              fontWeight: FontWeight.w400,
            ),
            filled:     true,
            fillColor:  bg,
            prefixIcon: Container(
              margin: const EdgeInsets.all(10),
              width: 36, height: 36,
              decoration: BoxDecoration(
                color:        _C.emerald.withOpacity(isDark ? .12 : .10),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 16, color: _C.emerald),
            ),
            suffixIcon: suffixIcon,
            contentPadding: const EdgeInsets.symmetric(
                vertical: 16, horizontal: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: bdrColor),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(color: bdrColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide:   const BorderSide(color: _C.emerald, width: 1.5),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide:   const BorderSide(color: _C.danger, width: 1.5),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide:   const BorderSide(color: _C.danger, width: 1.5),
            ),
            errorStyle: const TextStyle(color: _C.danger, fontSize: 11),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  WIDGET — زر الدخول Emerald
// ─────────────────────────────────────────────────────────────
class _EmeraldButton extends StatelessWidget {
  final bool          isLoading;
  final VoidCallback  onTap;
  final String        label;

  const _EmeraldButton({
    required this.isLoading,
    required this.onTap,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: Material(
        color:        _C.emerald,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap:        isLoading ? null : onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor:  _C.emeraldDk.withOpacity(.3),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              // طبقة خفيفة للعمق
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end:   Alignment.bottomCenter,
                colors: [
                  _C.emeraldLt.withOpacity(.15),
                  Colors.transparent,
                ],
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isLoading) ...[
                  const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation(Colors.white),
                    ),
                  ),
                ] else ...[
                  Text(
                    label,
                    style: const TextStyle(
                      color:      Colors.white,
                      fontSize:   15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: .4,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    width: 30, height: 30,
                    decoration: BoxDecoration(
                      color:        Colors.white.withOpacity(.2),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      color: Colors.white, size: 16,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  WIDGET — زر الأداة (لغة / ثيم)
// ─────────────────────────────────────────────────────────────
class _UtilBtn extends StatelessWidget {
  final IconData     icon;
  final String       label;
  final bool         isDark;
  final VoidCallback onTap;

  const _UtilBtn({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color:        _C.card(isDark),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap:        onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            border:       Border.all(color: _C.border(isDark)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: _C.emerald),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color:      _C.textP(isDark),
                  fontSize:   11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────
//  PAINTER — خلفية Emerald (شبكة هندسية خفيفة)
// ─────────────────────────────────────────────────────────────
class _EmeraldBgPainter extends CustomPainter {
  final bool isDark;
  const _EmeraldBgPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    // ── نقاط شبكية خفيفة ──────────────────────────────────────
    final dotPaint = Paint()
      ..color = _C.emerald.withOpacity(isDark ? .07 : .09)
      ..style = PaintingStyle.fill;

    const step = 28.0;
    for (double x = step; x < size.width; x += step) {
      for (double y = step; y < size.height * .45; y += step) {
        canvas.drawCircle(Offset(x, y), 1.2, dotPaint);
      }
    }

    // ── دائرة emerald كبيرة في الخلفية (أعلى اليمين) ──────────
    final circlePaint = Paint()
      ..color = _C.emerald.withOpacity(isDark ? .04 : .07)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(size.width * .85, size.height * .08),
      size.width * .45,
      circlePaint,
    );

    // ── خط أفقي emerald فاصل بين الـ hero والبطاقة ─────────────
    // (مرئي كـ glow خفيف)
    final glowPaint = Paint()
      ..color = _C.emerald.withOpacity(isDark ? .15 : .10)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
      Offset(size.width * .05, size.height * .40),
      Offset(size.width * .95, size.height * .40),
      glowPaint,
    );
  }

  @override
  bool shouldRepaint(_EmeraldBgPainter old) => old.isDark != isDark;
}

// ─────────────────────────────────────────────────────────────
//  PAINTER — رسم الميناء (ألوان emerald)
// ─────────────────────────────────────────────────────────────
class _PortPainter extends CustomPainter {
  final bool isDark;
  const _PortPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    // ── ألوان متوافقة مع ثيم التطبيق ─────────────────────────
    final base1    = isDark ? const Color(0xFF112020) : const Color(0xFFECFDF5);
    final base2    = isDark ? const Color(0xFF0D1A1A) : const Color(0xFFD1FAE5);
    final base3    = isDark ? const Color(0xFF1A3030) : const Color(0xFFBBF7D0);
    final accent   = _C.emerald;
    final accentLt = _C.emeraldLt;
    final accentDk = _C.emeraldDk;
    final dark     = isDark ? const Color(0xFF050C0C) : const Color(0xFFA7F3D0);

    // ── حاويات مكدّسة ────────────────────────────────────────
    void drawContainer(double x, double y, double w, double h, Color c) {
      final p = Paint()..color = c..style = PaintingStyle.fill;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h), const Radius.circular(2)),
        p,
      );
      // خط فاصل داخلي
      canvas.drawLine(
        Offset(x, y + h / 2),
        Offset(x + w, y + h / 2),
        Paint()
          ..color = (isDark ? Colors.black : Colors.white).withOpacity(.2)
          ..strokeWidth = .7,
      );
      // حدود الحاوية
      canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(x, y, w, h), const Radius.circular(2)),
        Paint()
          ..color = base3.withOpacity(.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5,
      );
    }

    final colors = [base1, base2, base3];
    final containers = [
      [.04,  .50, .13, .08, 0],
      [.04,  .40, .13, .08, 1],
      [.18,  .52, .13, .06, 2],
      [.18,  .44, .13, .06, 0],
      [.32,  .47, .15, .09, 1],
      [.32,  .36, .15, .09, 2],
      [.48,  .50, .12, .07, 0],
      [.48,  .41, .12, .07, 1],
      [.61,  .45, .14, .10, 2],
      [.76,  .52, .13, .07, 0],
      [.76,  .43, .13, .07, 1],
    ];
    for (final c in containers) {
      drawContainer(
        size.width  * (c[0] as double),
        size.height * (c[1] as double),
        size.width  * (c[2] as double),
        size.height * (c[3] as double),
        colors[(c[4] as double).toInt()],
      );
    }

    // ── رافعة رئيسية (يمين) ──────────────────────────────────
    final craneFill   = Paint()..color = base2..style = PaintingStyle.fill;
    final craneStroke = Paint()
      ..color = base3..style = PaintingStyle.stroke..strokeWidth = 1.2;
    final cx = size.width * .74;

    canvas.drawRect(Rect.fromLTWH(cx, size.height * .08, 5, size.height * .52), craneFill);
    canvas.drawRect(Rect.fromLTWH(cx - size.width * .12, size.height * .08, size.width * .22, 5), craneFill);
    canvas.drawLine(
      Offset(cx + 2,             size.height * .08),
      Offset(cx - size.width * .10, size.height * .33),
      craneStroke,
    );
    // قمة الرافعة emerald
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 3, size.height * .04, 11, 9),
        const Radius.circular(2),
      ),
      Paint()..color = accent..style = PaintingStyle.fill,
    );
    // حبل الرافعة
    canvas.drawLine(
      Offset(cx - size.width * .06, size.height * .08),
      Offset(cx - size.width * .06, size.height * .44),
      Paint()..color = accentLt.withOpacity(.4)..strokeWidth = 1,
    );

    // ── رافعة ثانوية (يسار) ─────────────────────────────────
    final cxL = size.width * .20;
    canvas.drawRect(Rect.fromLTWH(cxL, size.height * .22, 4, size.height * .38), craneFill);
    canvas.drawRect(Rect.fromLTWH(cxL - size.width * .08, size.height * .22, size.width * .14, 4), craneFill);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cxL - 2, size.height * .18, 8, 7),
        const Radius.circular(2),
      ),
      Paint()..color = accentDk..style = PaintingStyle.fill,
    );

    // ── ضوء وميض الرافعة ─────────────────────────────────────
    canvas.drawCircle(
      Offset(cx + 2, size.height * .06),
      3.5,
      Paint()
        ..color = accent..style = PaintingStyle.fill,
    );
    // هالة الضوء
    canvas.drawCircle(
      Offset(cx + 2, size.height * .06),
      7,
      Paint()
        ..color = accent.withOpacity(.2)..style = PaintingStyle.fill,
    );

    // ── الرصيف ───────────────────────────────────────────────
    final dockPaint = Paint()..color = dark..style = PaintingStyle.fill;
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * .58, size.width, size.height * .42),
      dockPaint,
    );
    // خط الرصيف emerald
    canvas.drawLine(
      Offset(0, size.height * .58),
      Offset(size.width, size.height * .58),
      Paint()..color = accent.withOpacity(.4)..strokeWidth = 1.5,
    );

    // ── أضواء الرصيف ─────────────────────────────────────────
    for (final lx in [.07, .20, .33, .47, .60, .73, .87, .95]) {
      canvas.drawCircle(
        Offset(size.width * lx, size.height * .575),
        2,
        Paint()..color = accentLt.withOpacity(.55),
      );
    }

    // ── موجة الماء ────────────────────────────────────────────
    final wavePath = Path();
    final wy = size.height * .62;
    wavePath.moveTo(0, wy);
    wavePath.cubicTo(
      size.width * .25, wy - 6,
      size.width * .50, wy + 8,
      size.width * .75, wy - 5,
    );
    wavePath.cubicTo(
      size.width * .88, wy - 9,
      size.width * .95, wy + 4,
      size.width,       wy,
    );
    canvas.drawPath(
      wavePath,
      Paint()
        ..color = accent.withOpacity(.12)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(_PortPainter old) => old.isDark != isDark;
}