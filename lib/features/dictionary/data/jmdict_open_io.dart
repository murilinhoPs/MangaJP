import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/common.dart';
import 'package:sqlite3/sqlite3.dart';

import '../../../core/database/linux_app_support_migration.dart';
import 'jmdict_service.dart';

/// Opens a JMdict sqlite file from a real filesystem path (tests + native).
CommonDatabase openJmdictFile(String path) {
  return sqlite3.open(path, mode: OpenMode.readOnly);
}

class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

Future<String> _assetDigest(Uint8List bytes) async {
  final result = _DigestSink();
  final sink = sha256.startChunkedConversion(result);
  const chunkSize = 256 * 1024;
  for (var start = 0; start < bytes.length; start += chunkSize) {
    final end = (start + chunkSize).clamp(0, bytes.length);
    sink.add(Uint8List.sublistView(bytes, start, end));
    // Avoid a long synchronous hash on the UI isolate or a second 110 MB copy.
    await Future<void>.delayed(Duration.zero);
  }
  sink.close();
  return result.value.toString();
}

/// Keeps the filesystem copy in sync with the dictionary bundled in this build.
/// The asset is hashed on each open, but an unchanged dictionary is not written.
Future<String> ensureJmdictFile({
  Directory? directory,
  Future<ByteData> Function()? loadAsset,
}) {
  return ensureBundledSqliteFile(
    fileName: 'jmdict.sqlite',
    loadAsset: loadAsset ?? () => rootBundle.load(JmdictService.assetPath),
    directory: directory,
  );
}

/// Copies a read-only sqlite asset to disk (sqlite needs a real path) and
/// returns that path. The asset loads first, so a missing asset fails before
/// any disk access.
Future<String> ensureBundledSqliteFile({
  required String fileName,
  required Future<ByteData> Function() loadAsset,
  Directory? directory,
}) async {
  final data = await loadAsset();
  final dir = directory ?? await _jmdictDiskDirectory();
  await dir.create(recursive: true);
  final file = File('${dir.path}/$fileName');
  final marker = File('${dir.path}/$fileName.sha256');
  final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  final digest = await _assetDigest(bytes);
  if (await file.exists() &&
      await marker.exists() &&
      (await marker.readAsString()).trim() == digest) {
    return file.path;
  }

  // Stage both files in the same directory so each rename is atomic. Commit
  // the marker last: an interruption causes a safe retry on the next open.
  final staging = await dir.createTemp('.$fileName-update-');
  try {
    final stagedFile = File('${staging.path}/$fileName');
    final stagedMarker = File('${staging.path}/$fileName.sha256');
    await stagedFile.writeAsBytes(bytes, flush: true);
    await stagedMarker.writeAsString(digest, flush: true);
    await stagedFile.rename(file.path);
    await stagedMarker.rename(marker.path);
  } finally {
    await staging.delete(recursive: true);
  }
  return file.path;
}

Future<Directory> _jmdictDiskDirectory() async {
  if (Platform.isLinux) {
    return resolveLinuxAppSupportDirectory();
  }
  try {
    return await getApplicationSupportDirectory();
  } catch (_) {
    try {
      return await getApplicationDocumentsDirectory();
    } catch (_) {
      return Directory.systemTemp;
    }
  }
}

/// Native: copy the Flutter asset out of the bundle, then open it read-only.
Future<CommonDatabase> openJmdictFromAsset() async {
  final path = await ensureJmdictFile();
  return openJmdictFile(path);
}

/// Native: copy a read-only sqlite asset out of the bundle and open it.
Future<CommonDatabase> openBundledSqlite({
  required String assetPath,
  required String fileName,
}) async {
  final path = await ensureBundledSqliteFile(
    fileName: fileName,
    loadAsset: () => rootBundle.load(assetPath),
  );
  return sqlite3.open(path, mode: OpenMode.readOnly);
}
