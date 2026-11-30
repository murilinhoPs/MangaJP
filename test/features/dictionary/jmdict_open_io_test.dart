import 'dart:io';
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
    await install(newBytes);
    final service = JmdictService()..openFile(file.path);
    addTearDown(service.close);
    expect(service.hasForm('散歩'), isTrue);
    expect(service.hasForm('古い'), isFalse);
  });

  test('replaces the copy when the bundled bytes change', () async {
    final path = await install(oldBytes);
    await install(newBytes);
    final service = JmdictService()..openFile(path);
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
