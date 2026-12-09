import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sat_east_client/core/files/image_sniffer.dart';

Uint8List b(List<int> v) => Uint8List.fromList(v);

void main() {
  const png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0];
  const webp = [
    0x52, 0x49, 0x46, 0x46, 1, 2, 3, 4, 0x57, 0x45, 0x42, 0x50, 0x56, //
  ];

  test('PAY-02: detects JPEG', () {
    expect(detectImageMimeType(b([0xFF, 0xD8, 0xFF, 0xE0, 0])), 'image/jpeg');
  });
  test('PAY-02: detects PNG', () {
    expect(detectImageMimeType(b(png)), 'image/png');
  });
  test('PAY-02: detects WebP', () {
    expect(detectImageMimeType(b(webp)), 'image/webp');
  });
  test('PAY-02: RIFF without WEBP (e.g. WAV) is rejected', () {
    final wav = [...webp]..replaceRange(8, 12, [0x57, 0x41, 0x56, 0x45]);
    expect(detectImageMimeType(b(wav)), isNull);
  });
  test('PAY-02: PDF, GIF and text are rejected', () {
    expect(detectImageMimeType(b([0x25, 0x50, 0x44, 0x46, 0x2D])), isNull);
    expect(
      detectImageMimeType(b([0x47, 0x49, 0x46, 0x38, 0x39, 0x61])),
      isNull,
    );
    expect(detectImageMimeType(b('hello'.codeUnits)), isNull);
  });
  test('PAY-02: empty and truncated input are rejected', () {
    expect(detectImageMimeType(Uint8List(0)), isNull);
    expect(detectImageMimeType(b([0xFF, 0xD8])), isNull);
    expect(detectImageMimeType(b(png.sublist(0, 5))), isNull);
    expect(detectImageMimeType(b(webp.sublist(0, 10))), isNull);
  });
}
