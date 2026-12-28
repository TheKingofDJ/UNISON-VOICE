import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// WAV playback abstraction. The real implementation uses audioplayers
/// (mobile + web); tests inject a recording fake. Mode 3 never calls this;
/// Stop must cancel playback immediately (Z-20).
abstract interface class WavPlayer {
  Future<void> playWav(Uint8List wav);
  Future<void> stop();
  bool get isPlaying;
}

class AudioplayersWavPlayer implements WavPlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<void> playWav(Uint8List wav) async {
    await _player.stop();
    await _player.play(BytesSource(wav));
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  bool get isPlaying => _player.state == PlayerState.playing;
}

/// Test fake: records what was played; never touches the platform.
class RecordingWavPlayer implements WavPlayer {
  final List<Uint8List> played = [];
  int stopCalls = 0;

  @override
  Future<void> playWav(Uint8List wav) async => played.add(wav);

  @override
  Future<void> stop() async => stopCalls++;

  @override
  bool get isPlaying => played.isNotEmpty && stopCalls < played.length;
}
