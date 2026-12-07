import 'dart:convert';

import 'package:englishak_core/englishak_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../lesson/challenge_screen.dart';

Map<String, dynamic>? _journeyCache;

Future<Map<String, dynamic>> _journey(AppServices s) async {
  if (_journeyCache != null) return _journeyCache!;
  final b = await s.packs.readCommon('journey.json');
  return _journeyCache = b == null ? const {'books': {}} : jsonDecode(utf8.decode(b)) as Map<String, dynamic>;
}

Future<List<Map<String, dynamic>>> journeyStops(AppServices s, String book) async =>
    (((await _journey(s))['books'] as Map)[book] as List?)?.cast<Map<String, dynamic>>() ?? const [];

/// Same projection and simplified outline as the web journey.php (illustrative, not an official map).
const _lon0 = 21.5, _lat0 = 22.4, _sx = 21.0, _sy = 27.0;
Offset _xy(double lon, double lat) => Offset((lon - _lon0) * _sx + 10, (_lat0 - lat) * _sy + 10);
const _outline = [
  [25, 22],
  [24, 20],
  [24, 19.5],
  [23.5, 16],
  [22.5, 14],
  [22, 12.5],
  [22.9, 10.9],
  [24.2, 8.7],
  [26.7, 9.5],
  [29, 9.8],
  [30.5, 10],
  [32, 12],
  [33.2, 10.2],
  [34.1, 9.5],
  [34.5, 10.8],
  [35.6, 12.6],
  [36.4, 14.3],
  [36.9, 16],
  [38.6, 18],
  [37.4, 19.6],
  [37, 21],
  [36.9, 22]
];
const _nile = [
  [31.35, 21.8],
  [30.6, 20.2],
  [30.48, 19.17],
  [30.9, 18.6],
  [31.85, 18.55],
  [32.4, 18.8],
  [33.3, 19.5],
  [33.98, 17.7],
  [33, 16.6],
  [32.53, 15.6]
];
const _white = [
  [32.53, 15.6],
  [32.66, 13.16],
  [32.4, 11.5]
];
const _blue = [
  [32.53, 15.6],
  [33.52, 14.4],
  [33.62, 13.55],
  [34.36, 11.79],
  [34.9, 10.9]
];

class JourneyScreen extends ConsumerStatefulWidget {
  final String? book;
  const JourneyScreen({super.key, this.book});
  @override
  ConsumerState<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends ConsumerState<JourneyScreen> {
  String? book;

  String _unitTitle(String b, String unitId) {
    final units = (ref.read(servicesProvider).packs.bookMeta[b]?['units'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
    return units.firstWhere((u) => u['id'] == unitId, orElse: () => const {'title_ar': ''})['title_ar'].toString();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(refreshProvider);
    final s = ref.watch(servicesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('رحلتي عبر السودان')),
      body: FutureBuilder(
        future: Future.wait([_journey(s), s.store.stamps(), s.engine.currentBook()]),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final j = snap.data![0] as Map<String, dynamic>;
          final stamps = snap.data![1] as Map<String, StampRow>;
          final b = book ?? widget.book ?? (snap.data![2] as String?) ?? 'smile1';
          final stops = ((j['books'] as Map)[b] as List? ?? const []).cast<Map<String, dynamic>>();
          // Only teacher-approved stops show a place name, fact or map position (content/journey.json "approved").
          bool ok(int i) => stops[i]['approved'] == true;
          final shown = [
            for (var i = 0; i < stops.length; i++)
              if (ok(i)) i
          ];
          // display nudge for stops that overlap (Khartoum / Omdurman), like the web page
          final pos = <Offset>[];
          for (final st in stops) {
            var o = _xy((st['lon'] as num).toDouble(), (st['lat'] as num).toDouble());
            for (final q in List.of(pos)) {
              if ((q.dx - o.dx).abs() < 26 && (q.dy - o.dy).abs() < 26) o = Offset(q.dx - 30, q.dy - 14);
            }
            pos.add(o);
          }
          final earned = stops.where((st) => stamps.containsKey('$b-${st['unit']}')).length;
          final nextIdx = stops.indexWhere((st) => !stamps.containsKey('$b-${st['unit']}'));
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('كل تحدي وحدة تنجح فيه يكسبك ختم محطة جديدة. جمعت ${arNum(earned)} من ${arNum(stops.length)} أختام.'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              for (final id in ContentIndex.bookIds)
                ChoiceChip(
                    label: Text({'smile1': 'الأول', 'smile2': 'الثاني', 'smile3': 'الثالث'}[id]!),
                    selected: id == b,
                    onSelected: (_) => setState(() => book = id)),
            ]),
            const SizedBox(height: 8),
            if (shown.isNotEmpty) ...[
              Semantics(
                label: 'خريطة توضيحية للسودان عليها محطات الرحلة',
                child: AspectRatio(
                  aspectRatio: 390 / 400,
                  child: LayoutBuilder(builder: (context, c) {
                    final k = c.maxWidth / 390;
                    return Stack(children: [
                      Positioned.fill(
                          child: CustomPaint(
                              painter: _MapPainter([for (final i in shown) pos[i]], [for (final i in shown) i + 1], k, shown.indexOf(nextIdx), context.c,
                                  Theme.of(context).colorScheme.primary))),
                      for (final i in shown)
                        if (stamps.containsKey('$b-${stops[i]['unit']}'))
                          Positioned(left: pos[i].dx * k - 16, top: pos[i].dy * k - 16, child: CommonImage('stamps/stamp-${stops[i]['motif']}.webp', size: 32)),
                    ]);
                  }),
                ),
              ),
              Text('خريطة توضيحية مبسّطة، ليست خريطة رسمية.', style: TextStyle(color: context.c.text2, fontSize: 15)),
            ],
            const SizedBox(height: 12),
            for (var i = 0; i < stops.length; i++) _stopCard(context, b, i, stops[i], stamps['$b-${stops[i]['unit']}'], ok(i)),
          ]);
        },
      ),
    );
  }

  Widget _stopCard(BuildContext context, String b, int i, Map<String, dynamic> st, StampRow? stamp, bool approved) => Card(
        color: stamp != null ? context.c.rewardC : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            stamp != null
                ? CommonImage('stamps/stamp-${st['motif']}.webp', size: 52)
                : SizedBox(width: 52, child: Center(child: Text(arNum(i + 1), style: const TextStyle(fontSize: 22)))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (approved) ...[
                  Text('${st['name_ar']}  ·  ${st['name_en']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                  Text(st['fact_ar'].toString()),
                ] else
                  Text('المحطة ${arNum(i + 1)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
                Text('الوحدة ${arNum(i + 1)}: ${_unitTitle(b, st['unit'] as String)}', style: TextStyle(color: context.c.text2)),
                if (stamp != null)
                  Text('✓ كسبت الختم (${arNum(stamp.best)}٪)', style: TextStyle(color: context.c.success, fontWeight: FontWeight.w700))
                else
                  TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChallengeScreen(unitKey: '$b-${st['unit']}'))),
                    child: const Text('تحدي الوحدة'),
                  ),
              ]),
            ),
          ]),
        ),
      );
}

class _MapPainter extends CustomPainter {
  final List<Offset> stops; // approved stops only
  final List<int> labels; // their stop numbers
  final double k;
  final int next;
  final AppColors c;
  final Color primary;
  _MapPainter(this.stops, this.labels, this.k, this.next, this.c, this.primary);

  Path _poly(List<List<num>> pts, {bool close = false}) {
    final p = Path();
    for (var i = 0; i < pts.length; i++) {
      final o = _xy(pts[i][0].toDouble(), pts[i][1].toDouble()) * k;
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    if (close) p.close();
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final land = _poly(_outline, close: true);
    canvas.drawPath(land, Paint()..color = c.surface2);
    canvas.drawPath(
        land,
        Paint()
          ..color = c.text2
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    final water = Paint()
      ..color = const Color(0xFF4A8FB5)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5;
    for (final r in [_nile, _white, _blue]) {
      canvas.drawPath(_poly(r), water);
    }
    final route = Path();
    for (var i = 0; i < stops.length; i++) {
      final o = stops[i] * k;
      i == 0 ? route.moveTo(o.dx, o.dy) : route.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
        route,
        Paint()
          ..color = c.reward
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
    for (var i = 0; i < stops.length; i++) {
      final o = stops[i] * k;
      canvas.drawCircle(o, i == next ? 9 : 6, Paint()..color = i == next ? primary : Colors.white);
      canvas.drawCircle(
          o,
          i == next ? 9 : 6,
          Paint()
            ..color = primary
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2);
      final tp = TextPainter(text: TextSpan(text: '${labels[i]}', style: TextStyle(fontSize: 15, color: c.text2)), textDirection: TextDirection.ltr)..layout();
      tp.paint(canvas, o + Offset(-tp.width / 2, 12));
    }
  }

  @override
  bool shouldRepaint(covariant _MapPainter old) => old.next != next || old.k != k || old.stops != stops;
}
