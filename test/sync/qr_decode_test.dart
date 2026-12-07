import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:prody/features/sync/qr_decode.dart';
import 'package:zxing2/qrcode.dart';

void main() {
  test('a pairing QR in a camera-like frame decodes in pure Dart', () {
    const text = 'http://192.168.1.20:47322/?pair=123456';
    final m = Encoder.encode(text, ErrorCorrectionLevel.m).matrix!;
    // Draw it 6 px per module with a white margin, inside a wider row stride (like camera planes).
    const scale = 6, margin = 24, stride = 400;
    final size = m.width * scale + margin * 2;
    final luma = Uint8List(stride * size)..fillRange(0, stride * size, 235);
    for (var y = 0; y < m.height; y++) {
      for (var x = 0; x < m.width; x++) {
        if (m.get(x, y) != 1) continue;
        for (var dy = 0; dy < scale; dy++) {
          final row = (margin + y * scale + dy) * stride + margin + x * scale;
          luma.fillRange(row, row + scale, 20);
        }
      }
    }
    expect(decodeQrFromLuma(luma, size, size, stride), text);
  });

  test('a frame with no code gives null', () {
    expect(decodeQrFromLuma(Uint8List(100 * 100)..fillRange(0, 10000, 128), 100, 100, 100), isNull);
  });
}
