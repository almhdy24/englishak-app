import 'dart:async';
import 'dart:typed_data';
import 'package:englishak/core/audio.dart';
import 'package:englishak/core/packs.dart';
import 'package:englishak/features/lesson/item_views.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:englishak/core/theme.dart';

class _Packs extends Fake implements PackService {
  final slow = Completer<Uint8List?>();
  @override
  Future<Uint8List?> readFile(String book, String path, Uint8List? ck) async {
    if (path == 'missing') return null;
    return slow.future;
  }
}

class _Player extends Fake implements AudioPlayer {
  int plays = 0;
  @override
  Future<void> stop() async {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> play() async {
    plays++;
  }

  @override
  Future<Duration?> setAsset(String assetPath,
          {String? package,
          bool preload = true,
          Duration? initialPosition,
          dynamic tag}) async =>
      Duration.zero;
}

void main() {
  test('missing offline clip does not start the player', () async {
    final player = _Player();
    expect(
        await AudioService(_Packs(), () => null, player: player)
            .play('smile1', 'missing'),
        isFalse);
    expect(player.plays, 0);
  });
  test('a delayed word cannot interrupt a newer recording', () async {
    final player = _Player();
    final packs = _Packs();
    final audio = AudioService(packs, () => null, player: player);
    final pending = audio.play('smile1', 'word');
    expect(await audio.playAsset('lesson'), isTrue);
    packs.slow.complete(Uint8List(2));
    await pending;
    expect(player.plays, 1);
  });
  testWidgets('microphone denial is optional and requested on tap',
      (tester) async {
    var requests = 0;
    await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: Scaffold(body: RecorderButton(permission: () async {
              requests++;
              return false;
            })))));
    expect(requests, 0);
    await tester.tap(find.text('سجّل صوتك'));
    await tester.pumpAndSettle();
    expect(requests, 1);
    expect(find.textContaining('يمكنك المتابعة دونه'), findsOneWidget);
  });
}
