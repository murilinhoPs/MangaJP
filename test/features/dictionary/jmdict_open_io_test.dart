import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_open_io.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late Directory destination;
  late Uint8List oldBytes;
  late Uint8List newBytes;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('jmdict-update-test-');
    destination = Directory('${root.path}/app');
    Uint8List dictionary(String name, String word) {
      final path = '${root.path}/$name.sqlite';
      final db = sqlite3.open(path);
      db.execute('CREATE TABLE forms (text TEXT NOT NULL)');
      db.execute('INSERT INTO forms (text) VALUES (?)', [word]);
      db.close();
      return File(path).readAsBytesSync();
    }

    oldBytes = dictionary('old', '古い');
    newBytes = dictionary('new', '散歩');
  });

  tearDown(() async => root.delete(recursive: true));

  Future<String> install(Uint8List bytes) => ensureJmdictFile(
    directory: destination,
    loadAsset: () async => ByteData.sublistView(bytes),
  );

  test('installs a missing file and finds a bundled entry', () async {
    final path = await install(newBytes);
    final service = JmdictService()..openFile(path);
    addTearDown(service.close);
    expect(service.hasForm('散歩'), isTrue);
    expect(await File('$path.sha256').exists(), isTrue);
  });

  test('unchanged asset does not rewrite the installed file', () async {
    final path = await install(newBytes);
    final file = File(path);
    final oldTime = DateTime.utc(2020);
    await file.setLastModified(oldTime);
    await install(newBytes);
    expect((await file.lastModified()).toUtc(), oldTime);
  });

  test('different builds keep independent readable dictionary paths', () async {
    final paths = await Future.wait([install(oldBytes), install(newBytes)]);
    expect(paths[0], isNot(paths[1]));
    final old = JmdictService()..openFile(paths[0]);
    final current = JmdictService()..openFile(paths[1]);
    addTearDown(old.close);
    addTearDown(current.close);
    expect(old.hasForm('古い'), isTrue);
    expect(current.hasForm('散歩'), isTrue);
  });

  test(
    'different builds in separate isolates cannot delete active staging',
    () async {
      final dir = destination.path;
      final first = oldBytes;
      final second = newBytes;
      final paths = await Future.wait([
        Isolate.run(() => _installSlow(dir, first)),
        Isolate.run(() => _installSlow(dir, second)),
      ]);
      expect(paths[0], isNot(paths[1]));
      expect(await File(paths[0]).readAsBytes(), first);
      expect(await File(paths[1]).readAsBytes(), second);
    },
  );

  test('removes staging left by an interrupted previous process', () async {
    final orphan = Directory(
      '${destination.path}/.jmdict.sqlite-update-999999-dead',
    );
    await orphan.create(recursive: true);
    await File('${orphan.path}/jmdict.sqlite').writeAsBytes([1, 2]);
    await install(newBytes);
    expect(await orphan.exists(), isFalse);
  });

  DictionaryManifest manifest(Uint8List bytes) => DictionaryManifest(
    sha256: sha256.convert(bytes).toString(),
    size: bytes.length,
  );

  test('warm open does not load bundled sqlite contents', () async {
    final identity = manifest(newBytes);
    final path = await ensureJmdictFile(
      directory: destination,
      loadAsset: () async => ByteData.sublistView(newBytes),
      loadManifest: () async => identity,
    );
    // A failing loader proves the unchanged asset is not read or hashed.
    final reopened = await ensureJmdictFile(
      directory: destination,
      loadManifest: () async => identity,
      loadAsset: () async => throw StateError('must not load unchanged asset'),
    );
    expect(reopened, path);
  });

  for (final phase in ['write', 'rename']) {
    test(
      '$phase failure keeps old build readable and retry succeeds',
      () async {
        final oldPath = await install(oldBytes);
        await expectLater(
          ensureJmdictFile(
            directory: destination,
            loadManifest: () async => manifest(newBytes),
            loadAsset: () async => ByteData.sublistView(newBytes),
            writeFile: phase == 'write'
                ? (file, bytes) async {
                    await file.writeAsBytes(bytes.sublist(0, 100));
                    throw const FileSystemException('interrupted write');
                  }
                : null,
            publishDirectory: phase == 'rename'
                ? (_, _) async {
                    throw const FileSystemException('interrupted rename');
                  }
                : null,
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(await File(oldPath).readAsBytes(), oldBytes);
        expect(
          await File('$oldPath.sha256').readAsString(),
          manifest(oldBytes).sha256,
        );
        final leftovers = await destination
            .list()
            .where(
              (entry) => entry.uri.pathSegments.any(
                (part) => part.startsWith('.jmdict.sqlite-update-'),
              ),
            )
            .toList();
        expect(leftovers, isEmpty);
        final updated = await install(newBytes);
        expect(await File(updated).readAsBytes(), newBytes);
      },
    );
  }

  test(
    'interruption after atomic publish is reusable without loading asset',
    () async {
      final oldPath = await install(oldBytes);
      await expectLater(
        ensureJmdictFile(
          directory: destination,
          loadManifest: () async => manifest(newBytes),
          loadAsset: () async => ByteData.sublistView(newBytes),
          publishDirectory: (staging, path) async {
            await staging.rename(path);
            throw const FileSystemException('interrupted after rename');
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      final recovered = await ensureJmdictFile(
        directory: destination,
        loadManifest: () async => manifest(newBytes),
        loadAsset: () async =>
            throw StateError('published version must be reusable'),
      );
      expect(await File(recovered).readAsBytes(), newBytes);
      expect(await File(oldPath).readAsBytes(), oldBytes);
    },
  );

  test('stale manifest fails closed without publishing wrong bytes', () async {
    final oldPath = await install(oldBytes);
    await expectLater(
      ensureJmdictFile(
        directory: destination,
        loadManifest: () async => manifest(newBytes),
        loadAsset: () async => ByteData.sublistView(oldBytes),
      ),
      throwsFormatException,
    );
    expect(await File(oldPath).readAsBytes(), oldBytes);
  });

  test('truncated installed version is repaired', () async {
    final path = await install(newBytes);
    await File(path).writeAsBytes([1, 2]);
    final repaired = await ensureJmdictFile(
      directory: destination,
      loadManifest: () async => manifest(newBytes),
      loadAsset: () async => ByteData.sublistView(newBytes),
    );
    expect(await File(repaired).readAsBytes(), newBytes);
  });

  test('hashes the entire asset across chunk boundaries', () async {
    final bytes = Uint8List.fromList(
      List<int>.generate(600000, (index) => index % 251),
    );
    final path = await install(bytes);
    expect(
      await File('$path.sha256').readAsString(),
      sha256.convert(bytes).toString(),
    );
  });

  test('replaces a legacy unversioned dictionary and finds 散歩', () async {
    await destination.create(recursive: true);
    final file = File('${destination.path}/jmdict.sqlite');
    await file.writeAsBytes(oldBytes);
    final path = await install(newBytes);
    final service = JmdictService()..openFile(path);
    addTearDown(service.close);
    expect(service.hasForm('散歩'), isTrue);
    expect(service.hasForm('古い'), isFalse);
  });

  test('replaces the copy when the bundled bytes change', () async {
    await install(oldBytes);
    final updated = await install(newBytes);
    final service = JmdictService()..openFile(updated);
    addTearDown(service.close);
    expect(service.hasForm('散歩'), isTrue);
  });

  test('asset load failure leaves the existing copy intact', () async {
    final path = await install(oldBytes);
    await expectLater(
      ensureJmdictFile(
        directory: destination,
        loadAsset: () async => throw StateError('asset unavailable'),
      ),
      throwsStateError,
    );
    expect(await File(path).readAsBytes(), oldBytes);
  });
}

Future<String> _installSlow(String directory, Uint8List bytes) =>
    ensureJmdictFile(
      directory: Directory(directory),
      loadAsset: () async => ByteData.sublistView(bytes),
      writeFile: (file, content) async {
        await file.writeAsBytes(content.sublist(0, 100));
        await Future<void>.delayed(const Duration(milliseconds: 100));
        await file.writeAsBytes(
          content.sublist(100),
          mode: FileMode.append,
          flush: true,
        );
      },
    );
