import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/core/database/app_database.dart';
import 'package:manga_jp/features/pages/data/page_image_store.dart';

void main() {
  test('savePageImage stores under documents/pages and returns relative path', () async {
    final dir = Directory.systemTemp.createTempSync('page-image-store-');
    addTearDown(() => dir.deleteSync(recursive: true));

    final store = PageImageStore(documentsPath: dir.path);
    final stored = await store.savePageImage(
      pageId: 'page-1',
      bytes: Uint8List.fromList([1, 2, 3, 4]),
    );

    expect(stored, 'pages/page-1.png');
    final file = File('${dir.path}/pages/page-1.png');
    expect(file.existsSync(), isTrue);
    expect(file.readAsBytesSync(), [1, 2, 3, 4]);
  });

  test('resolvePageImagePath resolves relative path and legacy iOS container path', () async {
    final oldContainer = Directory.systemTemp.createTempSync('ios-old-');
    final newContainer = Directory.systemTemp.createTempSync('ios-new-');
    addTearDown(() {
      oldContainer.deleteSync(recursive: true);
      newContainer.deleteSync(recursive: true);
    });

    final oldStore = PageImageStore(documentsPath: oldContainer.path);
    await oldStore.savePageImage(
      pageId: 'page-ios',
      bytes: Uint8List.fromList([9, 8, 7]),
    );

    // Simulate iOS reinstall/update: files moved to new container UUID,
    // old container path no longer exists.
    Directory('${newContainer.path}/pages').createSync(recursive: true);
    File('${oldContainer.path}/pages/page-ios.png').renameSync(
      '${newContainer.path}/pages/page-ios.png',
    );
    oldContainer.deleteSync(recursive: true);
    oldContainer.createSync(recursive: true);

    final newStore = PageImageStore(documentsPath: newContainer.path);

    // Relative path resolves to new container.
    expect(
      await newStore.resolvePageImagePath('pages/page-ios.png'),
      '${newContainer.path}/pages/page-ios.png',
    );

    // Legacy absolute path from old container also resolves to new container.
    expect(
      await newStore.resolvePageImagePath(
        '${oldContainer.path}/pages/page-ios.png',
      ),
      '${newContainer.path}/pages/page-ios.png',
    );

    // Null/empty returns null; unrelated missing path stays unchanged.
    expect(await newStore.resolvePageImagePath(null), isNull);
    expect(await newStore.resolvePageImagePath(''), isNull);
    expect(
      await newStore.resolvePageImagePath('/no-such-overlay.png'),
      '/no-such-overlay.png',
    );
  });

  test('normalizePageImagePath handles iOS, Android, macOS, Windows and relative paths', () {
    expect(
      normalizePageImagePath(
        '/var/mobile/Containers/Data/Application/OLD-UUID/Documents/pages/p1.png',
      ),
      'pages/p1.png',
    );
    expect(
      normalizePageImagePath(
        '/data/user/0/dev.murilinhops.mangajp/app_flutter/pages/p2.png',
      ),
      'pages/p2.png',
    );
    expect(
      normalizePageImagePath(r'C:\Users\u\Documents\pages\p3.png'),
      'pages/p3.png',
    );
    expect(normalizePageImagePath('pages/p4.png'), 'pages/p4.png');
    expect(normalizePageImagePath('/tmp/other.png'), '/tmp/other.png');
    expect(normalizePageImagePath(''), '');
    expect(normalizePageImagePath(null), isNull);
  });

  test('migrateAbsolutePageImagePaths migrates legacy rows and is idempotent', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final now = DateTime.utc(2026, 11, 30);

    await db.pagesDao.insertPage(
      CapturedPagesCompanion.insert(
        id: 'legacy-ios',
        sha256: 's1',
        createdAt: now,
        imagePath: const Value(
          '/var/mobile/Containers/Data/Application/1111/Documents/pages/legacy-ios.png',
        ),
      ),
    );
    await db.pagesDao.insertPage(
      CapturedPagesCompanion.insert(
        id: 'already-rel',
        sha256: 's2',
        createdAt: now,
        imagePath: const Value('pages/already-rel.png'),
      ),
    );
    await db.pagesDao.insertPage(
      CapturedPagesCompanion.insert(
        id: 'no-image',
        sha256: 's3',
        createdAt: now,
      ),
    );

    await migrateAbsolutePageImagePaths(db);
    await migrateAbsolutePageImagePaths(db);

    final rows = {
      for (final p in await db.pagesDao.listPages()) p.id: p.imagePath,
    };
    expect(rows['legacy-ios'], 'pages/legacy-ios.png');
    expect(rows['already-rel'], 'pages/already-rel.png');
    expect(rows['no-image'], isNull);
  });
}
