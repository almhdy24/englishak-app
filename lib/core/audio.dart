// StreamAudioSource is marked experimental in just_audio but is the documented way to play in-memory (decrypted) audio.
// ignore_for_file: experimental_member_use
import 'dart:typed_data';

import 'package:just_audio/just_audio.dart';

import 'packs.dart';

/// Plays pack audio from memory (works for bundled, downloaded and decrypted files). Fully offline.
class AudioService {
  final PackService packs;
  final Uint8List? Function() contentKey;
  final AudioPlayer _player = AudioPlayer();
  bool enabled = true;

  AudioService(this.packs, this.contentKey);

  /// Returns false when the file is missing/locked.
  Future<bool> play(String book, String? path) async {
    if (path == null) return false;
    final bytes = await packs.readFile(book, path, contentKey());
    if (bytes == null) return false;
    try {
      await _player.stop();
      await _player.setAudioSource(_BytesSource(bytes, path.endsWith('.mp3') ? 'audio/mpeg' : 'audio/ogg'));
      await _player.play();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Plays several files one after the other (dialogue "play all").
  Future<void> playSequence(String book, List<String?> paths, {void Function(int index)? onLine}) async {
    for (var i = 0; i < paths.length; i++) {
      onLine?.call(i);
      if (!await play(book, paths[i])) continue;
      await _player.playerStateStream.firstWhere((s) => s.processingState == ProcessingState.completed || !s.playing);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    onLine?.call(-1);
  }

  Future<void> playFile(String filePath) async {
    await _player.stop();
    await _player.setFilePath(filePath);
    await _player.play();
  }

  Future<void> stop() => _player.stop();
  Future<void> dispose() => _player.dispose();
}

class _BytesSource extends StreamAudioSource {
  final Uint8List bytes;
  final String type;
  _BytesSource(this.bytes, this.type);

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final s = start ?? 0;
    final e = end ?? bytes.length;
    return StreamAudioResponse(sourceLength: bytes.length, contentLength: e - s, offset: s, stream: Stream.value(bytes.sublist(s, e)), contentType: type);
  }
}
