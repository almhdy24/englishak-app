// StreamAudioSource is marked experimental in just_audio but is the documented way to play in-memory (decrypted) audio.
// ignore_for_file: experimental_member_use
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'packs.dart';

/// Plays pack audio from memory (works for bundled, downloaded and decrypted files). Fully offline.
class AudioService {
  final PackService packs;
  final Uint8List? Function() contentKey;
  final AudioPlayer _player;
  final currentTrack = ValueNotifier<String?>(null);
  double _speed = 1;
  int _request = 0;
  bool _assetPaused = false;

  AudioService(this.packs, this.contentKey, {AudioPlayer? player})
      : _player = player ?? AudioPlayer();

  static const speeds = [0.75, 1.0, 1.25];
  double get speed => _speed;
  Stream<PlayerState> get playerState => _player.playerStateStream;
  Stream<Duration> get position => _player.positionStream;
  Duration? get duration => _player.duration;

  Future<void> pauseAsset(String track) async {
    if (currentTrack.value != track || !_player.playing) return;
    _assetPaused = true;
    await _player.pause();
  }

  Future<void> seekAsset(String track, Duration offset) async {
    if (currentTrack.value == track) await _player.seek(offset);
  }

  Future<void> setSpeed(double value) async {
    if (!speeds.contains(value)) return;
    _speed = value;
    if (currentTrack.value != null) await _player.setSpeed(value);
  }

  Future<bool> play(String book, String? path) =>
      _playPack(book, path, ++_request);

  Future<bool> _playPack(String book, String? path, int request,
      {bool resumable = false}) async {
    if (path == null) return false;
    final track = '$book/$path';
    if (resumable && currentTrack.value == track && _assetPaused) {
      return _play(track, request, () async => _player.duration,
          resumable: true, resume: true);
    }
    Uint8List? bytes;
    try {
      bytes = await packs.readFile(book, path, contentKey());
    } catch (_) {
      return false;
    }
    if (request != _request) return true;
    if (bytes == null) return false;
    final data = bytes;
    return _play(
        '$book/$path',
        request,
        () => _player.setAudioSource(
              _BytesSource(
                  data, path.endsWith('.mp3') ? 'audio/mpeg' : 'audio/ogg'),
            ),
        resumable: resumable);
  }

  Future<bool> _play(
      String track, int request, Future<Duration?> Function() load,
      {bool resumable = false, bool resume = false}) async {
    try {
      _assetPaused = false;
      currentTrack.value = track;
      if (!resume) {
        await _player.stop();
        if (request != _request) return true;
        await load();
      }
      if (request != _request) return true;
      await _player.setSpeed(_speed);
      if (request != _request) return true;
      await _player.play();
      return true;
    } catch (_) {
      return request != _request;
    } finally {
      if (request == _request && !(resumable && _assetPaused)) {
        currentTrack.value = null;
      }
    }
  }

  Future<bool> playControlled(String book, String path) =>
      _playPack(book, path, ++_request, resumable: true);

  Future<void> playSequence(String book, List<String?> paths,
      {void Function(int index)? onLine}) async {
    final request = ++_request;
    for (var i = 0; i < paths.length && request == _request; i++) {
      onLine?.call(i);
      await _playPack(book, paths[i], request);
    }
    onLine?.call(-1);
  }

  Future<bool> playFile(String path) =>
      _play(path, ++_request, () => _player.setFilePath(path));

  Future<bool> playAsset(String path) =>
      _play(path, ++_request, () => _player.setAsset(path),
          resumable: true, resume: currentTrack.value == path && _assetPaused);

  Future<void> stop() async {
    _request++;
    _assetPaused = false;
    currentTrack.value = null;
    await _player.stop();
  }

  Future<void> dispose() async {
    await stop();
    await _player.dispose();
    currentTrack.dispose();
  }
}

class _BytesSource extends StreamAudioSource {
  final Uint8List bytes;
  final String type;
  _BytesSource(this.bytes, this.type);

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final s = start ?? 0;
    final e = end ?? bytes.length;
    return StreamAudioResponse(
        sourceLength: bytes.length,
        contentLength: e - s,
        offset: s,
        stream: Stream.value(bytes.sublist(s, e)),
        contentType: type);
  }
}
