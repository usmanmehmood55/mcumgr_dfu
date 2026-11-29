import 'dart:typed_data';

/// The version and hash in a signed MCUboot image. The hash is the one the
/// device reports for the image in its slot list.
class McubootImage {
  const McubootImage(this.version, this.hash);

  /// Throws a [FormatException] that says what is wrong with [bytes].
  factory McubootImage.parse(Uint8List bytes) {
    const headerMagic = 0x96f3b83d, tlvMagic = 0x6907, protectedTlvMagic = 0x6908;
    final data = ByteData.sublistView(bytes);
    if (bytes.length < 32 || data.getUint32(0, Endian.little) != headerMagic) {
      throw const FormatException(
        'This isn’t a signed MCUboot image. Choose the signed .bin, not the .hex or the unsigned build.',
      );
    }
    final major = data.getUint8(20), minor = data.getUint8(21);
    final revision = data.getUint16(22, Endian.little), build = data.getUint32(24, Endian.little);
    final version = '$major.$minor.$revision${build == 0 ? '' : '.$build'}';

    // Header, firmware, then type-length-value records: an optional protected
    // area, and the area that holds the hash and the signature.
    var at = data.getUint16(8, Endian.little) + data.getUint32(12, Endian.little);
    try {
      if (data.getUint16(at, Endian.little) == protectedTlvMagic) at += data.getUint16(at + 2, Endian.little);
      if (data.getUint16(at, Endian.little) == tlvMagic) {
        final end = at + data.getUint16(at + 2, Endian.little);
        for (at += 4; at < end;) {
          final type = data.getUint16(at, Endian.little), length = data.getUint16(at + 2, Endian.little);
          // 0x10, 0x11 and 0x12 are SHA-256, SHA-384 and SHA-512.
          if (type >= 0x10 && type <= 0x12) return McubootImage(version, Uint8List.sublistView(bytes, at + 4, at + 4 + length));
          at += 4 + length;
        }
      }
    } on RangeError {
      throw const FormatException('The image is cut short. Build it again, or copy the whole file.');
    }
    throw const FormatException('The image has no hash, so MCUboot won’t boot it. Sign it with imgtool.');
  }

  final String version;
  final Uint8List hash;
}
