import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import 'db.dart';
import 'services.dart';

enum Cue { tap, correct, incorrect, match, complete, results, xp, achievement, milestone, celebration }

enum FeedbackSetting { sound, haptic, motion, reduceHints }

final feedbackProvider = ChangeNotifierProvider<LearningFeedback>((ref) => LearningFeedback(ref.read(servicesProvider).db));

class LearningFeedback extends ChangeNotifier {
  final AppDb db;
  final Set<FeedbackSetting> _enabled = {};
  final Set<FeedbackSetting> _edited = {};
  AudioPlayer? _player;
  bool _disposed = false;
  int _request = 0;
  Cue? _lastCue;
  DateTime? _lastPlayed;

  LearningFeedback(this.db) {
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final stored = await db.getJson('learning_feedback');
      if (_disposed) return;
      for (final setting in FeedbackSetting.values) {
        if (!_edited.contains(setting) && stored?[setting.name] == true) _enabled.add(setting);
      }
      notifyListeners();
    } catch (_) {
      // The lesson can always run without optional feedback.
    }
  }

  bool enabled(FeedbackSetting setting) => _enabled.contains(setting);

  Future<void> change(FeedbackSetting setting, bool value) async {
    _edited.add(setting);
    if (value) {
      _enabled.add(setting);
    } else {
      _enabled.remove(setting);
      if (setting == FeedbackSetting.sound) {
        _request++;
        await _player?.stop();
      }
    }
    if (_disposed) return;
    notifyListeners();
    await db.setJson('learning_feedback', {for (final item in FeedbackSetting.values) item.name: enabled(item)});
    if (value && (setting == FeedbackSetting.sound || setting == FeedbackSetting.haptic) && !_disposed) play(Cue.tap);
  }

  void play(Cue cue, {Cue? then}) {
    if (_disposed) return;
    final now = DateTime.now();
    if (cue == Cue.tap && _lastPlayed != null && now.difference(_lastPlayed!) < Duration(milliseconds: _lastCue == Cue.tap ? 75 : 450)) return;
    _lastCue = cue;
    _lastPlayed = now;
    if (enabled(FeedbackSetting.haptic)) {
      final tactile = switch (cue) {
        Cue.incorrect => HapticFeedback.lightImpact(),
        Cue.achievement || Cue.celebration => HapticFeedback.mediumImpact(),
        _ => HapticFeedback.selectionClick(),
      };
      unawaited(tactile.catchError((Object _) {}));
    }
    if (enabled(FeedbackSetting.sound)) unawaited(_playAudio(cue, then));
  }

  Future<void> _playAudio(Cue cue, Cue? then) async {
    final request = ++_request;
    try {
      final player = _player ??= AudioPlayer(handleInterruptions: false, handleAudioSessionActivation: false);
      await player.stop();
      if (_disposed || request != _request) return;
      await player.setAsset('assets/effects/${cue.name}.mp3');
      if (!_disposed && request == _request && enabled(FeedbackSetting.sound)) {
        await player.play();
        if (then != null && !_disposed && request == _request) play(then);
      }
    } catch (_) {
      // Replacing a cue, or a device without an audio backend, is safe.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_player?.dispose());
    super.dispose();
  }
}

bool reduceFeedbackMotion(BuildContext context, WidgetRef ref) =>
    MediaQuery.disableAnimationsOf(context) || ref.watch(feedbackProvider).enabled(FeedbackSetting.motion);
