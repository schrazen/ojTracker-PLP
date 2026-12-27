import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ojt_tracker/data/services/simple_zip_encoder.dart';

void main() {
  group('SimpleZipEncoder & SimpleZipReader', () {
    test('computes standard IEEE 802.3 CRC-32 checksum', () {
      final crc = SimpleZipEncoder.crc32(utf8.encode('123456789'));
      expect(crc, 0xCBF43926);
    });

    test('round-trips compressed, stored, UTF-8, binary, and empty ZIP entries', () {
      final xmlBytes = Uint8List.fromList(
        utf8.encode('<?xml version="1.0"?><doc>Hello OJT — Peña!</doc>' * 10),
      );
      final binaryBytes = Uint8List.fromList(
        List<int>.generate(256, (i) => i),
      );
      final emptyBytes = Uint8List(0);

      final zipBytes = SimpleZipEncoder.encode(<SimpleZipEntry>[
        SimpleZipEntry(
          name: '[Content_Types].xml',
          bytes: xmlBytes,
          compress: true,
        ),
        SimpleZipEntry(
          name: 'word/media/logo.png',
          bytes: binaryBytes,
          compress: false,
        ),
        SimpleZipEntry(
          name: 'word/empty.txt',
          bytes: emptyBytes,
          compress: true,
        ),
      ]);

      // Standard ZIP local file header magic "PK\x03\x04"
      expect(zipBytes.length, greaterThan(100));
      expect(zipBytes[0], 0x50);
      expect(zipBytes[1], 0x4B);
      expect(zipBytes[2], 0x03);
      expect(zipBytes[3], 0x04);

      final extracted = SimpleZipReader.extractEntries(zipBytes);
      expect(extracted.keys, containsAll(<String>[
        '[Content_Types].xml',
        'word/media/logo.png',
        'word/empty.txt',
      ]));
      expect(extracted['[Content_Types].xml'], xmlBytes);
      expect(extracted['word/media/logo.png'], binaryBytes);
      expect(extracted['word/empty.txt'], emptyBytes);
    });
  });
}
