import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models.dart';

class ActivationResult {
  const ActivationResult({
    required this.name,
    required this.server,
    required this.username,
    required this.password,
    this.expiresAt,
  });

  final String name;
  final String server;
  final String username;
  final String password;
  final DateTime? expiresAt;
}

/// مشكلة اتصال (مش رفض) — التطبيق يكمل شغال بآخر بيانات محفوظة
class ActivationNetworkException implements Exception {}

/// السيرفر رفض التفعيل (كود غلط / موقوف / منتهي / عدد أجهزة)
class ActivationDenied extends SourceException {
  ActivationDenied(super.message, this.code);
  final String code;
}

class ActivationService {
  static bool get enabled => kSupabaseUrl.isNotEmpty && kSupabaseAnonKey.isNotEmpty;

  static String deviceName() {
    final s = '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
    return s.length > 80 ? s.substring(0, 80) : s;
  }

  static Future<ActivationResult> activate({
    required String phone,
    required String code,
    required String deviceId,
  }) async {
    final base = kSupabaseUrl.endsWith('/')
        ? kSupabaseUrl.substring(0, kSupabaseUrl.length - 1)
        : kSupabaseUrl;
    http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('$base/rest/v1/rpc/iptv_activate'),
            headers: const {
              'apikey': kSupabaseAnonKey,
              'Authorization': 'Bearer $kSupabaseAnonKey',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'p_phone': phone.trim(),
              'p_code': code.trim(),
              'p_device_id': deviceId,
              'p_device_name': deviceName(),
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ActivationNetworkException();
    }
    if (res.statusCode >= 500) throw ActivationNetworkException();
    if (res.statusCode != 200) {
      throw SourceException('تعذر التحقق من التفعيل (${res.statusCode})');
    }
    dynamic d;
    try {
      d = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      throw SourceException('رد غير متوقع من سيرفر التفعيل');
    }
    if (d is! Map) throw SourceException('رد غير متوقع من سيرفر التفعيل');
    if (d['ok'] != true) {
      final err = str(d['error']) ?? '';
      throw ActivationDenied(_message(err, d), err);
    }
    return ActivationResult(
      name: str(d['name']) ?? '',
      server: str(d['server']) ?? '',
      username: str(d['username']) ?? '',
      password: str(d['password']) ?? '',
      expiresAt: DateTime.tryParse(str(d['expires_at']) ?? '')?.toLocal(),
    );
  }

  static String _message(String err, Map d) {
    switch (err) {
      case 'invalid':
        return 'رقم الموبايل أو كود التفعيل غير صحيح';
      case 'suspended':
        return 'تم إيقاف هذا الاشتراك.\nتواصل مع $kStoreName';
      case 'expired':
        final exp = DateTime.tryParse(str(d['expires_at']) ?? '')?.toLocal();
        final date = exp == null
            ? ''
            : ' يوم ${exp.year}/${exp.month.toString().padLeft(2, '0')}/${exp.day.toString().padLeft(2, '0')}';
        return 'انتهى اشتراكك$date.\nجدد الاشتراك من $kStoreName';
      case 'device_limit':
        return 'الكود ده شغال على أقصى عدد أجهزة (${d['max_devices']}).\nتواصل مع $kStoreName لإلغاء جهاز قديم';
      case 'too_many':
        return 'محاولات خاطئة كثيرة، حاول مرة أخرى بعد ساعة';
      default:
        return 'تعذر التفعيل، تواصل مع $kStoreName';
    }
  }
}
