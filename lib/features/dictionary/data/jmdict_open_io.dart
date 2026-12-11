import 'dart:async';
import 'dart:convert';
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

/// Identity generated beside the asset at build time, not on every app open.
class DictionaryManifest {
  final String sha256;
  final int size;

  const DictionaryManifest({required this.sha256, required this.size});

  factory DictionaryManifest.parse(String json) {
    final value = jsonDecode(json) as Map<String, dynamic>;
    final digest = value['sha256'] as String;
    final size = value['size'] as int;
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) || size <= 0) {
      throw const FormatException('Invalid dictionary manifest');
    }
    return DictionaryManifest(sha256: digest, size: size);
  }
}

/// Keeps the filesystem copy in sync with the dictionary bundled in this build.
/// A matching manifest and file size avoid loading the bundled sqlite again.
Future<String> ensureJmdictFile({
  Directory? directory,
  Future<ByteData> Function()? loadAsset,
  Future<DictionaryManifest> Function()? loadManifest,
  Future<void> Function(File, Uint8List)? writeFile,
  Future<void> Function(Directory, String)? publishDirectory,
}) {
  return ensureBundledSqliteFile(
    fileName: 'jmdict.sqlite',
    loadAsset: loadAsset ?? () => rootBundle.load(JmdictService.assetPath),
    loadManifest:
        loadManifest ??
        (loadAsset == null
            ? () async => DictionaryManifest.parse(
                await rootBundle.loadString(
                  '${JmdictService.assetPath}.manifest.json',
                ),
              )
            : null),
    directory: directory,
    writeFile: writeFile,
    publishDirectory: publishDirectory,
  );
}

// Avoid blocking this isolate on a lock held by its own pending install.
Future<void> _installation = Future<void>.value();

/// Publishes an immutable directory per asset digest. Builds sharing app support
/// never replace each other's open database or pair a database with another hash.
/// Custom assets without a manifest retain the hash-on-load fallback.
Future<String> ensureBundledSqliteFile({
  required String fileName,
  required Future<ByteData> Function() loadAsset,
  Future<DictionaryManifest> Function()? loadManifest,
  Directory? directory,
  Future<void> Function(File, Uint8List)? writeFile,
  Future<void> Function(Directory, String)? publishDirectory,
}) async {
  final previous = _installation;
  final done = Completer<void>();
  _installation = done.future;
  await previous;
  try {
    ByteData? data;
    final DictionaryManifest manifest;
    if (loadManifest != null) {
      manifest = await loadManifest();
    } else {
      data = await loadAsset();
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      manifest = DictionaryManifest(
        sha256: await _assetDigest(bytes),
        size: bytes.length,
      );
    }
    final dir = directory ?? await _jmdictDiskDirectory();
    await dir.create(recursive: true);
    // SQLite locks coordinate processes AND isolates (POSIX file locks do not).
    final lock = sqlite3.open('${dir.path}/.$fileName-install-lock.sqlite');
    try {
      // A competing build must not freeze the UI isolate while it installs.
      final waiting = Stopwatch()..start();
      while (true) {
        try {
          lock.execute('BEGIN IMMEDIATE');
          break;
        } on SqliteException catch (error) {
          if (error.resultCode != 5 ||
              waiting.elapsed >= const Duration(seconds: 30)) {
            rethrow;
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }
      // The transaction releases on close or process death. No live installer
      // can own staging while we clean remnants from a previous interruption.
      await for (final entry in dir.list()) {
        final name = entry.uri.pathSegments.where((s) => s.isNotEmpty).last;
        if (entry is Directory && name.startsWith('.$fileName-update-')) {
          await entry.delete(recursive: true);
        }
      }
      final installed = Directory('${dir.path}/.$fileName-${manifest.sha256}');
      final file = File('${installed.path}/$fileName');
      final marker = File('${installed.path}/$fileName.sha256');
      Future<bool> complete() async =>
          await file.exists() &&
          await file.length() == manifest.size &&
          await marker.exists() &&
          (await marker.readAsString()).trim() == manifest.sha256;
      if (await complete()) return file.path;
      data ??= await loadAsset();
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (bytes.length != manifest.size ||
          await _assetDigest(bytes) != manifest.sha256) {
        throw const FormatException(
          'Dictionary asset does not match its manifest',
        );
      }
      final staging = await dir.createTemp('.$fileName-update-$pid-');
      try {
        final stagedFile = File('${staging.path}/$fileName');
        if (writeFile != null) {
          await writeFile(stagedFile, bytes);
        } else {
          await stagedFile.writeAsBytes(bytes, flush: true);
        }
        await File('${staging.path}/$fileName.sha256')
            .writeAsString(manifest.sha256, flush: true);
        // Only an incomplete copy of this exact digest can be replaced.
        if (await installed.exists() && !await complete()) {
          await installed.delete(recursive: true);
        }
        if (publishDirectory != null) {
          await publishDirectory(staging, installed.path);
        } else {
          await staging.rename(installed.path);
        }
      } finally {
        if (await staging.exists()) await staging.delete(recursive: true);
      }
      return file.path;
    } finally {
      lock.close();
    }
  } finally {
    done.complete();
  }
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
    loadManifest: () async => DictionaryManifest.parse(
      await rootBundle.loadString('$assetPath.manifest.json'),
    ),
  );
  return sqlite3.open(path, mode: OpenMode.readOnly);
}
