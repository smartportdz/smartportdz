// ============================================================
//  auth_signup_extension.dart
//  دوال التسجيل — أضفها لـ AuthProvider الموجود
//  Smart Port v1.0.0
// ============================================================
//
//  أضف هذه الدوال داخل كلاس AuthProvider الموجود لديك
// ============================================================

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final _supabase = Supabase.instance.client;

// ============================================================
//  RESULT MODEL — موحّد لكل عمليات التسجيل
// ============================================================
class SignupResult {
  final bool    success;
  final String? error;
  final String? userId;

  const SignupResult({
    required this.success,
    this.error,
    this.userId,
  });

  factory SignupResult.ok(String userId) =>
      SignupResult(success: true, userId: userId);

  factory SignupResult.fail(String error) =>
      SignupResult(success: false, error: error);
}

// ============================================================
//  MIXIN — أضفه لكلاس AuthProvider
//  class AuthProvider extends ChangeNotifier with SignupMixin
// ============================================================
mixin SignupMixin on ChangeNotifier {

  // ══════════════════════════════════════════════════════════
  //  تسجيل وكيل جديد
  //  يُنشئ: auth.users + public.users + public.agents
  // ══════════════════════════════════════════════════════════
  Future<SignupResult> registerAgent({
    required String email,
    required String password,
    required String fullName,
    required String companyName,
    required String phone,
  }) async {
    try {
      // ── 1. إنشاء حساب في Supabase Auth ───────────────────
      final authRes = await _supabase.auth.signUp(
        email:    email.trim(),
        password: password,
        data: {
          'full_name': fullName.trim(),
          'role':      'agent',
        },
      );

      final user = authRes.user;
      if (user == null) {
        return SignupResult.fail(
            'فشل إنشاء الحساب — تحقق من البريد الإلكتروني');
      }

      // ── 2. إدراج في public.users ──────────────────────────
      await _supabase.from('users').insert({
        'id':        user.id,
        'full_name': fullName.trim(),
        'role':      'agent',
        'email':     email.trim(),
        'is_active': true,
      });

      // ── 3. إدراج في public.agents ────────────────────────
      await _supabase.from('agents').insert({
        'user_id':      user.id,
        'company_name': companyName.trim(),
        'phone':        phone.trim(),
        'is_active':    true,
      });

      debugPrint('✅ Agent registered: ${user.id}');
      return SignupResult.ok(user.id);

    } on AuthException catch (e) {
      debugPrint('❌ Auth error: ${e.message}');
      return SignupResult.fail(_translateAuthError(e.message));
    } catch (e) {
      debugPrint('❌ Register error: $e');
      return SignupResult.fail('حدث خطأ غير متوقع — حاول مجدداً');
    }
  }

  // ══════════════════════════════════════════════════════════
  //  تسجيل سائق جديد
  //  يُنشئ: auth.users + public.users + public.drivers
  // ══════════════════════════════════════════════════════════
  Future<SignupResult> registerDriver({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    int dailyLimit = 1,
  }) async {
    try {
      // ── 1. إنشاء حساب في Auth ────────────────────────────
      final authRes = await _supabase.auth.signUp(
        email:    email.trim(),
        password: password,
        data: {
          'full_name': fullName.trim(),
          'role':      'drivers',
        },
      );

      final user = authRes.user;
      if (user == null) {
        return SignupResult.fail('فشل إنشاء الحساب');
      }

      // ── 2. إدراج في public.users ──────────────────────────
      await _supabase.from('users').insert({
        'id':        user.id,
        'full_name': fullName.trim(),
        'role':      'drivers',
        'email':     email.trim(),
        'is_active': true,
      });

      // ── 3. إدراج في public.drivers ───────────────────────
      //    نستخدم نفس UUID من auth حتى يتطابق مع RLS
      await _supabase.from('drivers').insert({
        'id':          user.id,  // ← مهم: نفس UUID
        'name':        fullName.trim(),
        'phone':       phone.trim(),
        'status':      'available',
        'score':       100,
        'daily_limit': dailyLimit,
        'is_active':   true,
      });

      debugPrint('✅ Driver registered: ${user.id}');
      return SignupResult.ok(user.id);

    } on AuthException catch (e) {
      debugPrint('❌ Auth error: ${e.message}');
      return SignupResult.fail(_translateAuthError(e.message));
    } catch (e) {
      debugPrint('❌ Register error: $e');
      return SignupResult.fail('حدث خطأ غير متوقع — حاول مجدداً');
    }
  }

  // ── ترجمة أخطاء Supabase Auth للعربية ────────────────────
  String _translateAuthError(String msg) {
    if (msg.contains('already registered') ||
        msg.contains('already been registered')) {
      return 'البريد الإلكتروني مسجّل مسبقاً';
    }
    if (msg.contains('invalid email')) {
      return 'البريد الإلكتروني غير صحيح';
    }
    if (msg.contains('password')) {
      return 'كلمة المرور يجب أن تكون 6 أحرف على الأقل';
    }
    if (msg.contains('network') || msg.contains('connection')) {
      return 'تحقق من اتصالك بالإنترنت';
    }
    return 'حدث خطأ — حاول مجدداً';
  }
}


