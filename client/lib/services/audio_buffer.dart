import 'dart:typed_data';

/// 250 ms circular pre-roll buffer (16 kHz mono s16le = 32 bytes/ms → 8000 bytes).
/// Prepended to every speech segment so soft onsets are never clipped.
class PreRollBuffer {
  PreRollBuffer({int sampleRate = 16000, int preRollMs = 250})
      : capacityBytes = sampleRate * 2 * preRollMs ~/ 1000;

  final int capacityBytes;
  final List<int> _bytes = [];

  void push(Uint8List data) {
    _bytes.addAll(data);
    if (_bytes.length > capacityBytes) {
      _bytes.removeRange(0, _bytes.length - capacityBytes);
    }
  }

  /// Returns the buffered pre-roll and clears the buffer.
  Uint8List take() {
    final out = Uint8List.fromList(_bytes);
    _bytes.clear();
    return out;
  }
}

/// Splits a PCM stream into 100–200 ms frames for WebSocket transport.
/// Default: 3200 bytes = 100 ms at 16 kHz mono s16le.
class PcmChunker {
  PcmChunker({this.chunkBytes = 3200});

  final int chunkBytes;
  final List<int> _pending = [];

  List<Uint8List> feed(Uint8List pcm) {
    final out = <Uint8List>[];
    _pending.addAll(pcm);
    while (_pending.length >= chunkBytes) {
      out.add(Uint8List.fromList(_pending.sublist(0, chunkBytes)));
      _pending.removeRange(0, chunkBytes);
    }
    return out;
  }

  Uint8List flush() {
    final rest = Uint8List.fromList(_pending);
    _pending.clear();
    return rest;
  }
}
