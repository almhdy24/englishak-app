import 'dart:convert';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'db.dart';

class SyncError implements Exception {
  final String message;
  const SyncError(this.message);
}

/// A linked installation exchanges best scores only. Keeping the account
/// reference after unlink prevents scores leaking into a second account.
class ProgressSync {
  final AppDb db;
  final SqliteStore store;
  ProgressSync(this.db, this.store);

  Future<Map<String, dynamic>?> _link() => db.getJson('progress_sync');
  Future<bool> linked() async => (await _link())?['token'] is String;

  Future<Map<String, dynamic>> _request(Map<String, Object?> body, {String? token}) async {
    if (!onlineFeaturesConfigured) throw const SyncError('المزامنة غير متاحة في هذا الإصدار.');
    final request = http.Request('POST', Uri.parse('$siteUrl/api/progress-sync.php'))
      ..followRedirects = false
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body);
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    final client = http.Client();
    try {
      final response = await client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 12));
      if (response.statusCode == 401) {
        throw SyncError(token == null ? 'الرمز غير صالح لهذا الجهاز أو انتهت مدته.' : 'انتهى الربط. أنشئ رمزاً جديداً من نفس الحساب.');
      }
      if (response.statusCode == 402) throw const SyncError('لا يوجد اشتراك ساري يمكن استعادته.');
      if (response.statusCode == 429) throw const SyncError('محاولات كثيرة. جرّب لاحقاً.');
      if (response.statusCode != 200) throw const SyncError('تعذّرت المزامنة الآن. تقدمك محفوظ على الجهاز.');
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      if (data is! Map<String, dynamic> || data['ok'] != true) throw const SyncError('تعذّر قراءة رد المزامنة.');
      return data;
    } on SyncError {
      rethrow;
    } catch (_) {
      throw const SyncError('الاتصال غير متاح. تقدمك محفوظ، ويمكنك المزامنة لاحقاً.');
    } finally {
      client.close();
    }
  }

  Future<void> pair(String code) async {
    final profile = (await _link())?['profile'] as String?;
    final result = await _request({'action': 'pair', 'code': code.trim(), 'profile': profile ?? ''});
    final token = result['token'];
    final account = result['profile'];
    if (token is! String || account is! String || (profile != null && account != profile)) {
      throw const SyncError('تعذّر ربط هذا الحساب.');
    }
    await db.setJson('progress_sync', {'token': token, 'profile': account});
  }

  Future<String?> exchange() async {
    final token = (await _link())?['token'] as String?;
    if (token == null) throw const SyncError('اربط الجهاز بحسابك أولاً.');
    final rows = await store.progressRows();
    final result = await _request({
      'action': 'sync',
      'scores': {for (final row in rows) row.lessonId: row.best},
    }, token: token);
    final remote = result['scores'];
    if (remote is! Map<String, dynamic>) throw const SyncError('تعذّر قراءة درجات الحساب.');
    await store.mergeBestScores(remote);
    return result['subscription_until'] as String?;
  }

  Future<String> recoverLicense() async {
    final token = (await _link())?['token'] as String?;
    if (token == null) throw const SyncError('اربط الجهاز بحسابك أولاً.');
    final result = await _request({'action': 'license'}, token: token);
    final license = result['license'];
    if (license is! String) throw const SyncError('تعذّر استعادة مفتاح الاشتراك.');
    return license;
  }

  Future<void> unlink() async {
    final link = await _link();
    final token = link?['token'] as String?;
    if (token == null) return;
    await _request({'action': 'unlink'}, token: token);
    await db.setJson('progress_sync', {'profile': link!['profile']});
  }
}
