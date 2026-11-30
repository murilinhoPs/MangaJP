import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/ocr/data/cloud_vision_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _fakeKey = 'cv-test-key';

FlutterCloudVisionStore _hangStore({
  Future<String?> Function()? readPlugin,
  Future<void> Function(String value)? writePlugin,
  Future<void> Function()? deletePlugin,
}) {
  return FlutterCloudVisionStore(
    readPlugin: readPlugin ?? () => Completer<String?>().future,
    writePlugin: writePlugin ?? (_) async {},
    deletePlugin: deletePlugin ?? () async {},
    interactiveTimeout: Duration.zero,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      FlutterCloudVisionStore.enabledPref: true,
    });
  });

  testWidgets('plugin timeout of 400 ms is slow, not unavailable', (
    tester,
  ) async {
    final store = _hangStore();

    var done = false;
    KeyringAvailability? got;
    final pending = store.keyringAvailability.then((value) {
      done = true;
      got = value;
      return value;
    });

    await tester.pump();
    expect(done, isFalse);
    await tester.pump(
      FlutterCloudVisionStore.pluginTimeout - const Duration(milliseconds: 1),
    );
    expect(done, isFalse);

    final wall = Stopwatch()..start();
    await tester.pump(const Duration(milliseconds: 1));
    await pending;
    expect(wall.elapsedMilliseconds, lessThan(100));
    expect(done, isTrue);
    expect(got, KeyringAvailability.slow);
    expect(got, isNot(KeyringAvailability.unavailable));
  });

  testWidgets('slow read throws KeyringSlowException, not missing key', (
    tester,
  ) async {
    final store = _hangStore();

    Object? error;
    final pending = store.readApiKey().then<void>((_) {}).catchError((
      Object e,
    ) {
      error = e;
    });

    final wall = Stopwatch()..start();
    await tester.pump(FlutterCloudVisionStore.pluginTimeout);
    await pending;
    expect(wall.elapsedMilliseconds, lessThan(100));
    expect(error, isA<KeyringSlowException>());
    expect(await store.isEnabled, isTrue);
  });

  testWidgets('slow delete throws KeyringSlowException after 400 ms', (
    tester,
  ) async {
    final store = _hangStore(
      readPlugin: () async => _fakeKey,
      deletePlugin: () => Completer<void>().future,
    );

    Object? error;
    final pending = store.deleteApiKey().then<void>((_) {}).catchError((
      Object e,
    ) {
      error = e;
    });

    await tester.pump();
    expect(error, isNull);
    final wall = Stopwatch()..start();
    await tester.pump(FlutterCloudVisionStore.pluginTimeout);
    await pending;
    expect(wall.elapsedMilliseconds, lessThan(100));
    expect(error, isA<KeyringSlowException>());
  });

  testWidgets('late plugin success after 400 ms is available, not slow', (
    tester,
  ) async {
    final delayed = Completer<String?>();
    final store = FlutterCloudVisionStore(
      readPlugin: () => delayed.future,
      writePlugin: (_) async {},
      deletePlugin: () async {},
      interactiveTimeout: const Duration(seconds: 2),
    );

    String? key;
    Object? error;
    final pending = store
        .readApiKey()
        .then<void>((value) {
          key = value;
        })
        .catchError((Object e) {
          error = e;
        });

    await tester.pump(FlutterCloudVisionStore.pluginTimeout);
    expect(key, isNull);
    expect(error, isNull);

    delayed.complete(_fakeKey);
    await tester.pump();
    await pending;
    expect(error, isNull);
    expect(key, _fakeKey);
  });

  testWidgets('late KeyringLocked after 400 ms is locked, not timeout', (
    tester,
  ) async {
    final delayed = Completer<String?>();
    final store = FlutterCloudVisionStore(
      readPlugin: () => delayed.future,
      writePlugin: (_) async {},
      deletePlugin: () async {},
      interactiveTimeout: const Duration(seconds: 2),
    );

    KeyringAvailability? got;
    Object? error;
    final pending = store.keyringAvailability.then((value) {
      got = value;
      return value;
    });
    final readPending = store.readApiKey().then<void>((_) {}).catchError((
      Object e,
    ) {
      error = e;
    });

    await tester.pump(FlutterCloudVisionStore.pluginTimeout);
    expect(got, isNull);
    expect(error, isNull);

    delayed.completeError(
      PlatformException(code: 'KeyringLocked', message: 'KeyringLocked'),
    );
    await tester.pump();
    await pending;
    await readPending;
    expect(got, KeyringAvailability.locked);
    expect(got, isNot(KeyringAvailability.slow));
    expect(error, isA<KeyringLockedException>());
  });

  testWidgets('real hang still times out after interactive wait', (
    tester,
  ) async {
    final store = FlutterCloudVisionStore(
      readPlugin: () => Completer<String?>().future,
      writePlugin: (_) async {},
      deletePlugin: () async {},
      interactiveTimeout: const Duration(milliseconds: 50),
    );

    Object? error;
    final pending = store.readApiKey().then<void>((_) {}).catchError((
      Object e,
    ) {
      error = e;
    });

    await tester.pump(FlutterCloudVisionStore.pluginTimeout);
    expect(error, isNull);
    await tester.pump(const Duration(milliseconds: 50));
    await pending;
    expect(error, isA<KeyringSlowException>());
  });

  testWidgets('slow write throws KeyringSlowException after 400 ms', (
    tester,
  ) async {
    final store = _hangStore(
      readPlugin: () async => _fakeKey,
      writePlugin: (_) => Completer<void>().future,
    );

    Object? error;
    final pending = store.writeApiKey(_fakeKey).then<void>((_) {}).catchError((
      Object e,
    ) {
      error = e;
    });

    await tester.pump();
    expect(error, isNull);
    final wall = Stopwatch()..start();
    await tester.pump(FlutterCloudVisionStore.pluginTimeout);
    await pending;
    expect(wall.elapsedMilliseconds, lessThan(100));
    expect(error, isA<KeyringSlowException>());
  });

  testWidgets('write that finishes after 400 ms succeeds', (tester) async {
    final delayed = Completer<void>();
    final store = FlutterCloudVisionStore(
      readPlugin: () async => null,
      writePlugin: (_) => delayed.future,
      deletePlugin: () async {},
      interactiveTimeout: const Duration(seconds: 2),
    );

    Object? error;
    final pending = store.writeApiKey(_fakeKey).then<void>((_) {}).catchError((
      Object e,
    ) {
      error = e;
    });

    await tester.pump(FlutterCloudVisionStore.pluginTimeout);
    expect(error, isNull);
    delayed.complete();
    await tester.pump();
    await pending;
    expect(error, isNull);
    expect(await store.hasKeyHint, isTrue);
  });

  testWidgets('read that finishes just under 400 ms is available', (
    tester,
  ) async {
    final store = FlutterCloudVisionStore(
      readPlugin: () async {
        await Future<void>.delayed(
          FlutterCloudVisionStore.pluginTimeout -
              const Duration(milliseconds: 1),
        );
        return _fakeKey;
      },
      writePlugin: (_) async {},
      deletePlugin: () async {},
    );

    KeyringAvailability? got;
    final pending = store.keyringAvailability.then((value) {
      got = value;
      return value;
    });

    await tester.pump();
    expect(got, isNull);
    await tester.pump(
      FlutterCloudVisionStore.pluginTimeout - const Duration(milliseconds: 1),
    );
    await pending;
    expect(got, KeyringAvailability.available);

    final keyPending = store.readApiKey();
    await tester.pump(
      FlutterCloudVisionStore.pluginTimeout - const Duration(milliseconds: 1),
    );
    expect(await keyPending, _fakeKey);
  });

  test(
    'KeyringLocked PlatformException is locked, not a crash or missing key',
    () async {
      final store = FlutterCloudVisionStore(
        readPlugin: () async => throw PlatformException(
          code: 'KeyringLocked',
          message: 'KeyringLocked',
        ),
        writePlugin: (_) async => throw PlatformException(
          code: 'KeyringLocked',
          message: 'Failed to unlock the keyring',
        ),
        deletePlugin: () async => throw PlatformException(
          code: 'KeyringLocked',
          message: 'KeyringLocked',
        ),
      );

      expect(await store.keyringAvailability, KeyringAvailability.locked);
      expect(await store.isKeyringAvailable, isTrue);
      await expectLater(
        store.readApiKey(),
        throwsA(isA<KeyringLockedException>()),
      );
      await expectLater(
        store.writeApiKey(_fakeKey),
        throwsA(isA<KeyringLockedException>()),
      );
      await expectLater(
        store.deleteApiKey(),
        throwsA(isA<KeyringLockedException>()),
      );
    },
  );

  test('C-string unlock message from the old plugin is locked', () async {
    final store = FlutterCloudVisionStore(
      readPlugin: () async => throw PlatformException(
        code: 'Libsecret error',
        message: 'Failed to unlock the keyring',
      ),
      writePlugin: (_) async {},
      deletePlugin: () async {},
    );
    expect(await store.keyringAvailability, KeyringAvailability.locked);
    expect(isKeyringLockedError(const KeyringLockedException()), isTrue);
  });

  test('hasKeyHint is a boolean flag, never the key', () async {
    SharedPreferences.setMockInitialValues({});
    var stored = _fakeKey;
    final store = FlutterCloudVisionStore(
      readPlugin: () async => stored,
      writePlugin: (value) async => stored = value,
      deletePlugin: () async => stored = '',
      interactiveTimeout: Duration.zero,
    );

    expect(await store.readApiKey(), _fakeKey);
    expect(await store.hasKeyHint, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(FlutterCloudVisionStore.hasKeyPref), isTrue);
    expect(
      prefs.getKeys(),
      isNot(contains(FlutterCloudVisionStore.apiKeyStorageKey)),
    );

    await store.deleteApiKey();
    expect(await store.hasKeyHint, isFalse);
    expect(prefs.getBool(FlutterCloudVisionStore.hasKeyPref), isFalse);
  });

  test('plugin error is unavailable, not slow', () async {
    final store = FlutterCloudVisionStore(
      readPlugin: () async => throw StateError('missing plugin'),
      writePlugin: (_) async => throw StateError('missing plugin'),
      deletePlugin: () async {},
    );

    expect(await store.keyringAvailability, KeyringAvailability.unavailable);
    expect(await store.isKeyringAvailable, isFalse);
    expect(await store.readApiKey(), isNull);
    await expectLater(
      store.writeApiKey(_fakeKey),
      throwsA(isA<KeyringUnavailableException>()),
    );
  });

  test('MemoryCloudVisionStore keeps slow distinct from unavailable', () async {
    final slow = MemoryCloudVisionStore(
      storedKey: _fakeKey,
      enabledFlag: true,
      keyringSlow: true,
    );
    expect(await slow.keyringAvailability, KeyringAvailability.slow);
    expect(await slow.isKeyringAvailable, isTrue);
    await expectLater(slow.readApiKey(), throwsA(isA<KeyringSlowException>()));
    expect(slow.storedKey, _fakeKey);
    expect(await slow.isEnabled, isTrue);
    await expectLater(
      slow.writeApiKey(_fakeKey),
      throwsA(isA<KeyringSlowException>()),
    );
    await expectLater(
      slow.deleteApiKey(),
      throwsA(isA<KeyringSlowException>()),
    );
    expect(slow.storedKey, _fakeKey);

    final locked = MemoryCloudVisionStore(
      storedKey: _fakeKey,
      enabledFlag: true,
      keyringLocked: true,
    );
    expect(await locked.keyringAvailability, KeyringAvailability.locked);
    expect(await locked.isKeyringAvailable, isTrue);
    await expectLater(
      locked.readApiKey(),
      throwsA(isA<KeyringLockedException>()),
    );
    expect(locked.storedKey, _fakeKey);
    await expectLater(
      locked.writeApiKey(_fakeKey),
      throwsA(isA<KeyringLockedException>()),
    );
    expect(locked.storedKey, _fakeKey);
    expect(await locked.hasKeyHint, isTrue);

    final missing = MemoryCloudVisionStore(keyringAvailable: false);
    expect(await missing.keyringAvailability, KeyringAvailability.unavailable);
    expect(await missing.isKeyringAvailable, isFalse);
    await expectLater(
      missing.writeApiKey(_fakeKey),
      throwsA(isA<KeyringUnavailableException>()),
    );
  });

  test('readApiKey(interactiveTimeout:) uses shorter capture timeout without waiting 45s', () async {
    SharedPreferences.setMockInitialValues({});
    final neverCompletes = Completer<String?>();
    final store = FlutterCloudVisionStore(
      readPlugin: () => neverCompletes.future,
      pluginTimeout: const Duration(milliseconds: 5),
      interactiveTimeout: const Duration(seconds: 45),
    );

    final sw = Stopwatch()..start();
    await expectLater(
      store.readApiKey(interactiveTimeout: const Duration(milliseconds: 20)),
      throwsA(isA<KeyringSlowException>()),
    );
    sw.stop();
    expect(sw.elapsedMilliseconds, lessThan(2000));
  });
}
