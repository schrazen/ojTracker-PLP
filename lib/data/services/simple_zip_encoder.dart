import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Single file entry to package into a standard ZIP archive.
class SimpleZipEntry {
  const SimpleZipEntry({
    required this.name,
    required this.bytes,
    this.compress = true,
  });

  final String name;
  final Uint8List bytes;
  final bool compress;
}

class _ByteWriter {
  final BytesBuilder builder = BytesBuilder();

  void writeUint8(int v) {
    builder.add([v & 0xFF]);
  }

  void writeUint16(int v) {
    builder.add([v & 0xFF, (v >> 8) & 0xFF]);
  }

  void writeUint32(int v) {
    builder.add([
      v & 0xFF,
      (v >> 8) & 0xFF,
      (v >> 16) & 0xFF,
      (v >> 24) & 0xFF,
    ]);
  }

  void add(List<int> bytes) {
    builder.add(bytes);
  }

  Uint8List takeBytes() => builder.toBytes();
}

class _ByteReader {
  _ByteReader(this.bytes);
  final Uint8List bytes;
  int offset = 0;

  int readUint8() {
    return bytes[offset++];
  }

  int readUint16() {
    final v = bytes[offset] | (bytes[offset + 1] << 8);
    offset += 2;
    return v;
  }

  int readUint32() {
    final v = bytes[offset] |
        (bytes[offset + 1] << 8) |
        (bytes[offset + 2] << 16) |
        (bytes[offset + 3] << 24);
    offset += 4;
    return v;
  }

  Uint8List readBytes(int length) {
    final slice = Uint8List.sublistView(bytes, offset, offset + length);
    offset += length;
    return slice;
  }
}

/// Zero-dependency RFC 1951/ZIP archive writer for generating `.docx` files offline.
class SimpleZipEncoder {
  const SimpleZipEncoder._();

  static final List<int> _crcTable = List<int>.generate(256, (i) {
    int c = i;
    for (int j = 0; j < 8; j++) {
      if ((c & 1) != 0) {
        c = 0xEDB88320 ^ (c >> 1);
      } else {
        c = c >> 1;
      }
    }
    return c;
  });

  /// Computes standard IEEE 802.3 CRC-32 checksum for [data].
  static int crc32(List<int> data) {
    int crc = 0xFFFFFFFF;
    for (final byte in data) {
      crc = (crc >> 8) ^ _crcTable[(crc ^ byte) & 0xFF];
    }
    return crc ^ 0xFFFFFFFF;
  }

  /// Encodes [entries] into a valid ZIP archive byte array.
  static Uint8List encode(List<SimpleZipEntry> entries) {
    final writer = _ByteWriter();
    final List<Map<String, dynamic>> centralDirectoryRecords = [];

    for (final entry in entries) {
      final nameBytes = utf8.encode(entry.name);
      final uncompressedBytes = entry.bytes;
      final uncompressedSize = uncompressedBytes.length;
      final crc = crc32(uncompressedBytes);

      Uint8List dataBytes = uncompressedBytes;
      int compressionMethod = 0; // Store

      if (entry.compress && uncompressedSize > 0) {
        try {
          final compressed = ZLibCodec(raw: true).encode(uncompressedBytes);
          if (compressed.length < uncompressedSize) {
            dataBytes = Uint8List.fromList(compressed);
            compressionMethod = 8; // Deflate
          }
        } catch (_) {
          // Fallback to store
        }
      }

      final compressedSize = dataBytes.length;
      final localHeaderOffset = writer.builder.length;

      // Local File Header
      writer.writeUint32(0x04034b50);
      writer.writeUint16(20);
      writer.writeUint16(0x0800); // UTF-8 flag
      writer.writeUint16(compressionMethod);
      writer.writeUint16(0); // mod time
      writer.writeUint16(0); // mod date
      writer.writeUint32(crc);
      writer.writeUint32(compressedSize);
      writer.writeUint32(uncompressedSize);
      writer.writeUint16(nameBytes.length);
      writer.writeUint16(0); // extra length
      writer.add(nameBytes);
      writer.add(dataBytes);

      centralDirectoryRecords.add({
        'compressionMethod': compressionMethod,
        'crc': crc,
        'compressedSize': compressedSize,
        'uncompressedSize': uncompressedSize,
        'nameBytes': nameBytes,
        'localHeaderOffset': localHeaderOffset,
      });
    }

    final centralDirectoryOffset = writer.builder.length;

    for (final record in centralDirectoryRecords) {
      writer.writeUint32(0x02014b50); // Central directory header signature
      writer.writeUint16(20);
      writer.writeUint16(20);
      writer.writeUint16(0x0800); // UTF-8 flag
      writer.writeUint16(record['compressionMethod'] as int);
      writer.writeUint16(0);
      writer.writeUint16(0);
      writer.writeUint32(record['crc'] as int);
      writer.writeUint32(record['compressedSize'] as int);
      writer.writeUint32(record['uncompressedSize'] as int);
      final nameBytes = record['nameBytes'] as List<int>;
      writer.writeUint16(nameBytes.length);
      writer.writeUint16(0);
      writer.writeUint16(0);
      writer.writeUint16(0);
      writer.writeUint16(0);
      writer.writeUint32(0);
      writer.writeUint32(record['localHeaderOffset'] as int);
      writer.add(nameBytes);
    }

    final centralDirectorySize = writer.builder.length - centralDirectoryOffset;

    // End of Central Directory Record
    writer.writeUint32(0x06054b50);
    writer.writeUint16(0);
    writer.writeUint16(0);
    writer.writeUint16(entries.length);
    writer.writeUint16(entries.length);
    writer.writeUint32(centralDirectorySize);
    writer.writeUint32(centralDirectoryOffset);
    writer.writeUint16(0);

    return writer.takeBytes();
  }
}

/// Lightweight ZIP archive reader used to verify generated `.docx` archives.
class SimpleZipReader {
  const SimpleZipReader._();

  /// Extracts all file entries from [zipBytes] keyed by entry path.
  static Map<String, Uint8List> extractEntries(Uint8List zipBytes) {
    final Map<String, Uint8List> entries = {};
    if (zipBytes.length < 22) return entries;

    int eocdOffset = -1;
    for (int i = zipBytes.length - 22; i >= 0; i--) {
      if (zipBytes[i] == 0x50 &&
          zipBytes[i + 1] == 0x4B &&
          zipBytes[i + 2] == 0x05 &&
          zipBytes[i + 3] == 0x06) {
        eocdOffset = i;
        break;
      }
    }

    if (eocdOffset == -1) return entries;

    final reader = _ByteReader(zipBytes);
    reader.offset = eocdOffset + 4;

    reader.readUint16(); // disk
    reader.readUint16(); // CD disk
    final totalRecords = reader.readUint16();
    reader.readUint16(); // total records
    reader.readUint32(); // CD size
    final cdOffset = reader.readUint32();

    reader.offset = cdOffset;

    for (int i = 0; i < totalRecords; i++) {
      final cdSig = reader.readUint32();
      if (cdSig != 0x02014b50) break;

      reader.readUint16(); // version made by
      reader.readUint16(); // version needed
      reader.readUint16(); // flags
      final compressionMethod = reader.readUint16();
      reader.readUint16(); // time
      reader.readUint16(); // date
      reader.readUint32(); // crc
      final compressedSize = reader.readUint32();
      reader.readUint32(); // uncompressed size
      final fileNameLength = reader.readUint16();
      final extraFieldLength = reader.readUint16();
      final fileCommentLength = reader.readUint16();
      reader.readUint16(); // disk start
      reader.readUint16(); // internal attrs
      reader.readUint32(); // external attrs
      final localHeaderOffset = reader.readUint32();

      final nameBytes = reader.readBytes(fileNameLength);
      final fileName = utf8.decode(nameBytes);

      reader.offset += extraFieldLength + fileCommentLength;
      final savedOffset = reader.offset;

      reader.offset = localHeaderOffset;
      final localSig = reader.readUint32();
      if (localSig == 0x04034b50) {
        reader.readUint16();
        reader.readUint16();
        reader.readUint16();
        reader.readUint16();
        reader.readUint16();
        reader.readUint32();
        reader.readUint32();
        reader.readUint32();
        final localFileNameLength = reader.readUint16();
        final localExtraFieldLength = reader.readUint16();

        reader.offset += localFileNameLength + localExtraFieldLength;
        final compressedData = reader.readBytes(compressedSize);

        Uint8List uncompressedData;
        if (compressionMethod == 8 && compressedSize > 0) {
          try {
            uncompressedData = Uint8List.fromList(
              ZLibCodec(raw: true).decode(compressedData),
            );
          } catch (_) {
            uncompressedData = compressedData;
          }
        } else {
          uncompressedData = compressedData;
        }

        entries[fileName] = uncompressedData;
      }

      reader.offset = savedOffset;
    }

    return entries;
  }
}
