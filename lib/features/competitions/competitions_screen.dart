import 'dart:convert';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/feedback.dart';
import '../../core/services.dart';
import '../settings/sync_screen.dart';

class _ContestError implements Exception {
  final String message;
  const _ContestError(this.message);
}

class CompetitionsScreen extends ConsumerStatefulWidget {
  const CompetitionsScreen({super.key});

  @override
  ConsumerState<CompetitionsScreen> createState() => _CompetitionsScreenState();
}

class _CompetitionsScreenState extends ConsumerState<CompetitionsScreen> {
  List<Map<String, dynamic>>? _seasons;
  Map<String, dynamic>? _season;
  Map<String, dynamic> _states = {};
  String? _team, _error, _code;
  bool _busy = true, _linked = true, _consent = false;
  int? _requestedSeason;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _request({int? id, Map<String, Object?>? body}) async {
    final profile = await ref.read(servicesProvider).db.getJson('progress_sync');
    final token = profile?['token'];
    if (token is! String) throw const _ContestError('اربط حسابك أولاً لتشارك باسم مستعار.');
    final url = Uri.parse('$siteUrl/api/competition.php').replace(queryParameters: body == null && id != null ? {'season': '$id'} : null);
    final request = http.Request(body == null ? 'GET' : 'POST', url)
      ..followRedirects = false
      ..headers.addAll({'Authorization': 'Bearer $token', 'Content-Type': 'application/json'});
    if (body != null) request.body = jsonEncode({...body, 'season': id});
    final client = http.Client();
    try {
      final response = await client.send(request).then(http.Response.fromStream).timeout(const Duration(seconds: 12));
      if (response.statusCode == 401) throw const _ContestError('انتهى ربط الحساب. ارجع للمزامنة وأنشئ رمز ربط جديد.');
      if (response.statusCode == 429) throw const _ContestError('محاولات كثيرة. جرّب بعد شوية.');
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      if (json is! Map<String, dynamic> || json['ok'] != true) {
        throw _ContestError(json is Map && json['message'] is String ? json['message'] as String : 'التحدّي غير متاح الآن.');
      }
      return json;
    } on _ContestError {
      rethrow;
    } catch (_) {
      throw const _ContestError('انقطع الاتصال. يمكنك العودة إلى السؤال عند اتّصال جهازك بالإنترنت.');
    } finally {
      client.close();
    }
  }

  Future<void> _load([int? id, Map<String, Object?>? body]) async {
    setState(() {
      _busy = true;
      _error = null;
      _requestedSeason = id;
    });
    try {
      final linked = await (ref.read(servicesProvider).db.getJson('progress_sync').then((link) => link?['token'] is String));
      if (!mounted) return;
      if (!linked) {
        setState(() {
          _linked = false;
          _season = null;
          _seasons = null;
        });
        return;
      }
      final result = await _request(id: id, body: body);
      if (!mounted) return;
      setState(() {
        _linked = true;
        if (id == null) {
          _states = (result['states'] as Map).cast<String, dynamic>();
          _seasons = (result['seasons'] as List).cast<Map<String, dynamic>>();
          _season = null;
        } else if (result['code'] is String) {
          _code = result['code'] as String;
        } else {
          _season = result['season'] as Map<String, dynamic>;
        }
      });
      if (body?['action'] == 'answer') ref.read(feedbackProvider).play(_season?['state'] == 'completed' ? Cue.complete : Cue.tap);
    } on _ContestError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdraw(int id) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسحب مشاركتك؟'),
        content: const Text('لن تقدر تعيد المحاولة في هذا الموسم.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('ارجع')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('اسحب مشاركتي')),
        ],
      ),
    );
    if (yes == true && mounted) await _load(id, {'action': 'withdraw'});
  }

  String _date(int seconds) => arDate(DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true));

  @override
  Widget build(BuildContext context) {
    final season = _season;
    final list = _seasons ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('تحديات الولايات'), actions: [
        if (_linked)
          IconButton(tooltip: 'حدّث التحدّي', onPressed: _busy ? null : () => _load(_requestedSeason), icon: const Icon(Icons.refresh_rounded)),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (_busy) const LinearProgressIndicator(),
        if (_error != null) Semantics(liveRegion: true, child: Text(_error!)),
        if (!_linked) ...[
          const Text('مشاركة اختيارية مع فرق من ولايات السودان. النتائج تُجمع حسب الفريق. تحتاج اتصالاً وحساباً مربوطاً.'),
          FilledButton(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SyncScreen()));
                if (mounted) await _load();
              },
              child: const Text('اربط الحساب')),
        ] else if (season == null) ...[
          const Text('تحديات إنجليزي مجانية. درجتك لك، واللوحة تعرض متوسطات الفرق فقط.'),
          if (!_busy && list.isEmpty && _error == null) const Text('لا توجد تحديات مجدولة حالياً. راجع دروسك أو جرّب التحدّي الأسبوعي.'),
          for (final item in list)
            ListTile(
              title: Text(item['title'] as String),
              subtitle: Text('SMILE ${item['grade']} · ${_date(item['starts'] as int)} → ${_date(item['ends'] as int)}'),
              onTap: _busy
                  ? null
                  : () {
                      _team = _code = null;
                      _consent = false;
                      _load(item['id'] as int);
                    },
              trailing: const Icon(Icons.chevron_left_rounded),
            ),
        ] else
          ..._detail(season),
      ]),
    );
  }

  List<Widget> _detail(Map<String, dynamic> season) {
    final id = season['id'] as int;
    final q = season['question'] as Map?;
    final standings = (season['standings'] as List).cast<Map>();
    final reward = season['reward'] as Map?;
    final state = season['state'] as String;
    return [
      TextButton(onPressed: _busy ? null : () => _load(), child: const Text('كل التحديات')),
      Text(season['title'] as String, style: Theme.of(context).textTheme.headlineSmall),
      ExpansionTile(key: ValueKey(state == 'new'), title: const Text('قواعد المشاركة'), initiallyExpanded: state == 'new', children: [
        Padding(padding: const EdgeInsets.all(8), child: Text(season['rules'] as String)),
      ]),
      if (state == 'new' && season['open'] == true) ...[
        DropdownButtonFormField<String>(
          initialValue: _team ?? '',
          decoration: const InputDecoration(labelText: 'اختر فريقاً إذا أردت المشاركة مع ولاية'),
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('بدون فريق')),
            for (final state in _states.entries) DropdownMenuItem(value: state.key, child: Text(state.value as String)),
          ],
          onChanged: _busy ? null : (value) => setState(() => _team = value),
        ),
        CheckboxListTile(
            value: _consent,
            onChanged: _busy ? null : (value) => setState(() => _consent = value ?? false),
            title: const Text('قرأت القواعد وأوافق على المشاركة.')),
        FilledButton(
            onPressed: _busy || !_consent
                ? null
                : () => _load(id, {'action': 'join', 'team': _team?.isEmpty != false ? null : _team, 'rules_accepted': true}),
            child: const Text('ابدأ التحدّي')),
      ],
      if (season['alias'] != null) Text('اسم مشاركتك: ${season['alias']}'),
      if (q != null) ...[
        LinearProgressIndicator(
            value: (q['step'] as int) / (season['total'] as int),
            semanticsLabel: 'تقدّم التحدّي',
            backgroundColor: Theme.of(context).colorScheme.outlineVariant),
        const SizedBox(height: 12),
        Text('${arNum((q['step'] as int) + 1)} من ${arNum(season['total'] as int)}'),
        Text(q['prompt'] as String, textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.titleLarge),
        for (final option in (q['options'] as List).cast<Map>())
          Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton(
                onPressed: _busy ? null : () => _load(id, {'action': 'answer', 'step': q['step'], 'option': option['id']}),
                child: Text(option['text'] as String, textDirection: TextDirection.ltr),
              )),
      ] else if (state == 'completed')
        Text(season['score'] is int ? 'نتيجتك ${arNum(season['score'] as int)}٪' : 'أكملت التحدّي. تظهر النتيجة بعد اعتمادها.')
      else if (state == 'withdrawn')
        const Text('تم سحب مشاركتك.')
      else if (state == 'excluded')
        const Text('المحاولة خارج النتائج بعد مراجعة الإدارة.')
      else if (season['open'] != true)
        const Text('المشاركة غير متاحة الآن. راجع موعد بداية ونهاية التحدّي.'),
      if (standings.isNotEmpty) ...[
        const Divider(),
        const Text('ترتيب فرق الولايات'),
        for (final row in standings) ListTile(title: Text(_states[row['team']] as String? ?? ''), trailing: Text('${arNum(row['score'] as int)}٪')),
      ] else if (season['finalized'] == true)
        const Text('تظهر الولاية بعد خمس مشاركات صالحة على الأقل.'),
      if (reward != null) ..._reward(season, reward),
      if (season['alias'] != null && state != 'withdrawn')
        TextButton(onPressed: _busy ? null : () => _withdraw(id), child: const Text('اسحب مشاركتي')),
    ];
  }

  List<Widget> _reward(Map<String, dynamic> season, Map reward) {
    final kind = reward['kind'];
    return [
      const Divider(),
      Text(switch (kind) { 'certificate' => 'شهادة إنجاز', 'subscription' => 'اشتراك مجاني', 'gift' => 'هدية تعليمية', _ => 'جائزة لولي الأمر' }),
      if (reward['declined'] != null)
        const Text('طلب الجائزة مغلق.')
      else if (reward['fulfilled'] != null && kind == 'certificate')
        OutlinedButton.icon(
            icon: const Icon(Icons.workspace_premium_rounded),
            label: const Text('شارك شهادتك'),
            onPressed: () => Share.share('شهادة إنجاز من إنجليزك\n${season['alias']} · ${season['title']} · ${arNum(season['score'] as int)}٪'))
      else if (reward['fulfilled'] != null)
        Text(kind == 'subscription' ? 'أضفنا أيام الجائزة لاشتراكك. حدّث مفتاحك من شاشة المزامنة.' : 'سُجّل تسليم الجائزة لولي الأمر.')
      else if ((kind == 'financial' || kind == 'gift') && reward['consent'] == null) ...[
        FilledButton(
            onPressed: _busy ? null : () => _load(season['id'] as int, {'action': 'guardian_code'}), child: const Text('أنشئ رمزاً لولي أمرك')),
        if (_code != null) ...[
          const Text('شارك الرمز مع ولي أمرك فقط. يدخل به في صفحة «موافقة ولي الأمر» في إنجليزك خلال ثلاثة أيام.'),
          SelectableText(_code!, textDirection: TextDirection.ltr),
          OutlinedButton(onPressed: () => Clipboard.setData(ClipboardData(text: _code!)), child: const Text('انسخ الرمز')),
          if (showPaymentUi)
            TextButton(
                onPressed: () => launchUrl(Uri.parse('$siteUrl/guardian-reward.php'), mode: LaunchMode.externalApplication),
                child: const Text('صفحة موافقة ولي الأمر')),
        ],
      ] else
        const Text('الإدارة تراجع الجائزة.'),
    ];
  }
}
