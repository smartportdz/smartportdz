import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/services/auth_signup_extension.dart';
import 'UserProfile.dart';

class AuthProvider extends ChangeNotifier  with SignupMixin{
  final SupabaseClient _client = Supabase.instance.client;

  UserProfile? _user;
  bool _loading = false;

  UserProfile? get user => _user;
  bool get isLoggedIn => _user != null;
  bool get isLoading => _loading;

  AuthProvider() {
    _listenToAuthChanges();
  }

  // ✅ مراقبة تغيّر الجلسة تلقائياً
  void _listenToAuthChanges() {
    _client.auth.onAuthStateChange.listen((data) async {
      final session = data.session;

      if (session == null) {
        _user = null;
      } else {
        await _loadUser(session.user.id);
      }

      notifyListeners();
    });
  }

  // ✅ تحميل بيانات المستخدم من جدول users
  Future<void> _loadUser(String userId) async {
    final data = await _client
        .from('users')
        .select()
        .eq('id', userId)
        .maybeSingle();

    if (data != null) {
      _user = UserProfile.fromMap(data);
    }
  }

  // ✅ تهيئة التطبيق عند البداية
  Future<void> initialize() async {
    _loading = true;
    notifyListeners();

    final session = _client.auth.currentSession;

    if (session != null) {
      await _loadUser(session.user.id);
    }

    _loading = false;
    notifyListeners();
  }
  Future<void> login(String email, String password) async {
    _loading = true;
    notifyListeners();

    try {
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );

      if (response.user != null) {
        await _loadUser(response.user!.id);
      }
    } on AuthException catch (e) {
      // التقاط أخطاء Supabase المحددة وإعادة رميها
      throw e.message;
    } catch (e) {
      throw "An unexpected error occurred";
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  // ✅ تسجيل الخروج
  Future<void> logout() async {
    await _client.auth.signOut();
    _user = null;
    notifyListeners();
  }

  // ✅ التحقق من الدور
  bool hasRole(String role) => _user?.role == role;

  bool hasAnyRole(List<String> roles) =>
      roles.contains(_user?.role);

  // ✅ تحديث بيانات المستخدم (لو عدّلنا الدور من لوحة الإدارة)
  Future<void> refreshUser() async {
    final session = _client.auth.currentSession;

    if (session != null) {
      await _loadUser(session.user.id);
      notifyListeners();
    }
  }

  //////////
  Future<SignupResult> registerDriver2({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String companyName,
  }) async {
    print(email);
    print(password);
    print(fullName);
    print(phone);
    print(companyName);
    try {
      // 1. استدعاء الدالة من سوبابيس
      final res = await Supabase.instance.client.functions.invoke(
        'create-user',
        body: {
          'email': email.trim().toLowerCase(),
          'password': password,
          'fullName': fullName.trim(),
          'phone': phone.trim(),
          'role': 'drivers', // يجب أن يطابق المصفوفة في الـ Edge Function
          'companyName': companyName.trim(),
        },
      );

      // 2. الحصول على البيانات ومعالجتها (الحل الأكيد لمشكلة النوع String vs int)
      final dynamic rawData = res.data;
      Map<String, dynamic> data;

      if (rawData is String) {
        data = jsonDecode(rawData);
      } else if (rawData is Map) {
        data = Map<String, dynamic>.from(rawData);
      } else {
        return SignupResult(
          success: false,
          error: "تنسيق الاستجابة غير معروف",
        );
      }

      final int statusCode = res.status ?? 500;

      if (statusCode != 200) {
        return SignupResult(
          success: false,
          error: data['error']?.toString() ?? 'خطأ في الخادم: $statusCode',
        );
      }

      // 4. التحقق من نجاح العملية داخل الـ JSON
      // نستخدم == true للتأكد من النتيجة كـ boolean
      if (data['success'] == true) {
        return SignupResult(success: true);
      } else {
        return SignupResult(
          success: false,
          error: data['error']?.toString() ?? 'فشلت العملية لسبب غير معروف',
        );
      }

    } on FunctionException catch (e) {
      // خطأ خاص باستدعاء الدالة (مثل Timeout أو Network error)
      return SignupResult(
        success: false,
        error: 'خطأ في الاتصال: ${e.toString()}',
      );
    } catch (e) {
      // أي خطأ برمجي آخر
      return SignupResult(
        success: false,
        error: 'حدث خطأ غير متوقع: ${e.toString()}',
      );
    }
  }

  //////////
  Future<SignupResult> registerAgent({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String companyName,
  }) async {
    try {
      // 1. استدعاء الدالة من سوبابيس
      final res = await Supabase.instance.client.functions.invoke(
        'create-user',
        body: {
          'email': email.trim().toLowerCase(),
          'password': password,
          'fullName': fullName.trim(),
          'phone': phone.trim(),
          'role': 'manager', // يجب أن يطابق المصفوفة في الـ Edge Function
          'companyName': companyName.trim(),
        },
      );

      // 2. الحصول على البيانات ومعالجتها (الحل الأكيد لمشكلة النوع String vs int)
      final dynamic rawData = res.data;
      Map<String, dynamic> data;

      if (rawData is String) {
        data = jsonDecode(rawData);
      } else if (rawData is Map) {
        data = Map<String, dynamic>.from(rawData);
      } else {
        return SignupResult(
          success: false,
          error: "تنسيق الاستجابة غير معروف",
        );
      }

      final int statusCode = res.status ?? 500;

      if (statusCode != 200) {
        return SignupResult(
          success: false,
          error: data['error']?.toString() ?? 'خطأ في الخادم: $statusCode',
        );
      }

      // 4. التحقق من نجاح العملية داخل الـ JSON
      // نستخدم == true للتأكد من النتيجة كـ boolean
      if (data['success'] == true) {
        return SignupResult(success: true);
      } else {
        return SignupResult(
          success: false,
          error: data['error']?.toString() ?? 'فشلت العملية لسبب غير معروف',
        );
      }

    } on FunctionException catch (e) {
      // خطأ خاص باستدعاء الدالة (مثل Timeout أو Network error)
      return SignupResult(
        success: false,
        error: 'خطأ في الاتصال: ${e.toString()}',
      );
    } catch (e) {
      // أي خطأ برمجي آخر
      return SignupResult(
        success: false,
        error: 'حدث خطأ غير متوقع: ${e.toString()}',
      );
    }
  }



  Future<SignupResult> registerGate({
    required String email,
    required String password,
    required String fullName,
    required String phone,
    required String companyName,
  }) async {
    try {
      // 1. استدعاء الدالة من سوبابيس
      final res = await Supabase.instance.client.functions.invoke(
        'create-user',
        body: {
          'email': email.trim().toLowerCase(),
          'password': password,
          'fullName': fullName.trim(),
          'phone': phone.trim(),
          'role': 'gate', // يجب أن يطابق المصفوفة في الـ Edge Function
          'companyName': companyName.trim(),
        },
      );

      // 2. الحصول على البيانات ومعالجتها (الحل الأكيد لمشكلة النوع String vs int)
      final dynamic rawData = res.data;
      Map<String, dynamic> data;

      if (rawData is String) {
        data = jsonDecode(rawData);
      } else if (rawData is Map) {
        data = Map<String, dynamic>.from(rawData);
      } else {
        return SignupResult(
          success: false,
          error: "تنسيق الاستجابة غير معروف",
        );
      }

      final int statusCode = res.status ?? 500;

      if (statusCode != 200) {
        return SignupResult(
          success: false,
          error: data['error']?.toString() ?? 'خطأ في الخادم: $statusCode',
        );
      }

      // 4. التحقق من نجاح العملية داخل الـ JSON
      // نستخدم == true للتأكد من النتيجة كـ boolean
      if (data['success'] == true) {
        return SignupResult(success: true);
      } else {
        return SignupResult(
          success: false,
          error: data['error']?.toString() ?? 'فشلت العملية لسبب غير معروف',
        );
      }

    } on FunctionException catch (e) {
      // خطأ خاص باستدعاء الدالة (مثل Timeout أو Network error)
      return SignupResult(
        success: false,
        error: 'خطأ في الاتصال: ${e.toString()}',
      );
    } catch (e) {
      // أي خطأ برمجي آخر
      return SignupResult(
        success: false,
        error: 'حدث خطأ غير متوقع: ${e.toString()}',
      );
    }
  }
}
