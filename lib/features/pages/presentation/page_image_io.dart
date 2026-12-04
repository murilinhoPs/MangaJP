import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../domain/image_magic.dart';

/// Prefix read for [pageImagePixelSize]. [kPageImageHeaderCap] covers PNG
/// IHDR, WebP VP8/VP8L/VP8X dimension bytes, and a typical JPEG APP1
/// (max 64 KiB) plus SOF.
///
bool pageImageFileExists(String? path) {
  if (path == null || path.isEmpty) {
    return false;
  }
  return File(path).existsSync();
}

/// Magic-bytes size. Missing / unreadable / unknown format → null.
Size? pageImagePixelSize(String? path) {
  if (!pageImageFileExists(path)) {
    return null;
  }
  final raf = File(path!).openSync();
  try {
    final length = raf.lengthSync();
    final n = math.min(length, kPageImageHeaderCap);
    final header = raf.readSync(n);
    final size = imageSizeFromHeader(header);
    if (size != null || detectImageMagic(header) != ImageMagic.jpeg) {
      return size;
    }
    final jpegHeader = _jpegHeaderPastLargeMetadata(raf, length);
    return jpegHeader == null ? null : jpegSizeFromHeader(jpegHeader);
  } finally {
    raf.closeSync();
  }
}

/// Skips JPEG segments without loading large ICC/XMP payloads into memory.
List<int>? _jpegHeaderPastLargeMetadata(RandomAccessFile file, int fileLength) {
  final prefix = <int>[0xff, 0xd8];
  var offset = 2;
  while (offset + 4 <= fileLength) {
    file.setPositionSync(offset);
    final markerBytes = file.readSync(2);
    if (markerBytes.length != 2 || markerBytes[0] != 0xff) return null;
    final marker = markerBytes[1];
    if (marker == 0xff) {
      offset++;
      continue;
    }
    if (marker == 0xd9 || marker == 0xda || marker == 0x00) return null;
    if ((marker >= 0xd0 && marker <= 0xd8) || marker == 0x01) {
      offset += 2;
      continue;
    }
    final lengthBytes = file.readSync(2);
    if (lengthBytes.length != 2) return null;
    final length = (lengthBytes[0] << 8) | lengthBytes[1];
    if (length < 2 || offset + 2 + length > fileLength) return null;
    final isSof = const {
      0xc0,
      0xc1,
      0xc2,
      0xc3,
      0xc5,
      0xc6,
      0xc7,
      0xc9,
      0xca,
      0xcb,
      0xcd,
      0xce,
      0xcf,
    }.contains(marker);
    if (marker == 0xe1 || isSof) {
      final payload = file.readSync(length - 2);
      if (isSof ||
          (payload.length >= 6 &&
              payload[0] == 0x45 &&
              payload[1] == 0x78 &&
              payload[2] == 0x69 &&
              payload[3] == 0x66 &&
              payload[4] == 0 &&
              payload[5] == 0)) {
        prefix.addAll([0xff, marker, ...lengthBytes, ...payload]);
      }
      if (isSof) return prefix;
    }
    offset += 2 + length;
  }
  return null;
}

int pageImageExifOrientation(String? path) {
  if (!pageImageFileExists(path)) return 1;
  final file = File(path!).openSync();
  try {
    final header = file.readSync(
      math.min(file.lengthSync(), kPageImageHeaderCap),
    );
    if (detectImageMagic(header) != ImageMagic.jpeg) return 1;
    final complete = _jpegHeaderPastLargeMetadata(file, file.lengthSync());
    return complete == null ? 1 : jpegOrientationFromHeader(complete);
  } finally {
    file.closeSync();
  }
}

Widget buildPageImage(String path) {
  return Image.file(
    File(path),
    fit: BoxFit.fill,
    filterQuality: FilterQuality.medium,
    gaplessPlayback: true,
  );
}
