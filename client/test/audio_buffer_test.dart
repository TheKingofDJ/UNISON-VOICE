import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:unison_voice/services/audio_buffer.dart';

void main() {
  group('PreRollBuffer', () {
    test('holds exactly 250 ms (8000 bytes) at 16 kHz mono s16le', () {
      final buffer = PreRollBuffer();
      expect(buffer.capacityBytes, 8000);
    });

    test('returns last 250 ms and clears on take', () {
      final buffer = PreRollBuffer();
      final full = Uint8List.fromList(List.generate(9000, (i) => i % 256));
      buffer.push(full);
      final taken = buffer.take();
      expect(taken.length, 8000);
      expect(taken.first, full[1000]); // oldest 1000 bytes were dropped
      expect(buffer.take(), isEmpty); // cleared after take
    });

    test('short input returned whole', () {
      final buffer = PreRollBuffer();
      buffer.push(Uint8List.fromList([1, 2, 3]));
      final taken = buffer.take();
      expect(taken, [1, 2, 3]);
    });
  });

  group('PcmChunker', () {
    test('splits a stream into 100-200 ms chunks', () {
      // 16000 Hz * 2 bytes = 32000 bytes/s -> 100 ms = 3200 bytes.
      final chunker = PcmChunker(chunkBytes: 3200);
      final pcm = Uint8List.fromList(List.generate(10000, (i) => i % 256));
      final chunks = chunker.feed(pcm);
      expect(chunks.map((c) => c.length).toList(), everyElement(lessThanOrEqualTo(3200)));
      expect(chunks.map((c) => c.length).toList(), everyElement(greaterThanOrEqualTo(1600)));
      // All bytes preserved in order (remainder arrives on flush).
      final rest = chunker.flush();
      final joined = [...chunks.expand((c) => c), ...rest];
      expect(joined, pcm);
    });

    test('flush emits the remainder', () {
      final chunker = PcmChunker(chunkBytes: 3200);
      final chunks = chunker.feed(Uint8List.fromList(List.generate(5000, (i) => 1)));
      final rest = chunker.flush();
      expect(chunks.length, 1);
      expect(rest.length, 1800);
    });
  });
}
