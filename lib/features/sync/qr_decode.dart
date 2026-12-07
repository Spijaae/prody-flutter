import 'dart:typed_data';

import 'package:zxing2/qrcode.dart';

/// Reads a QR code from a camera frame's brightness plane (the Y of YUV), in pure Dart,
/// so scanning needs no Google service and sends nothing anywhere.
String? decodeQrFromLuma(Uint8List luma, int width, int height, int bytesPerRow) {
  try {
    final source = _LumaSource(luma, width, height, bytesPerRow);
    return QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source))).text;
  } catch (_) {
    return null; // no code in this frame
  }
}

class _LumaSource extends LuminanceSource {
  _LumaSource(this._data, int width, int height, this._stride) : super(width, height);

  final Uint8List _data;
  final int _stride;

  @override
  Int8List getRow(int y, Int8List? row) {
    final out = (row != null && row.length >= width) ? row : Int8List(width);
    final start = y * _stride;
    for (var x = 0; x < width; x++) {
      out[x] = _data[start + x].toSigned(8);
    }
    return out;
  }

  @override
  Int8List getMatrix() {
    final out = Int8List(width * height);
    for (var y = 0; y < height; y++) {
      final start = y * _stride;
      for (var x = 0; x < width; x++) {
        out[y * width + x] = _data[start + x].toSigned(8);
      }
    }
    return out;
  }
}
