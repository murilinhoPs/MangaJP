import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/ocr/data/cloud_vision_store.dart';
import 'package:manga_jp/features/ocr/data/ocr_repository.dart';
import 'package:manga_jp/features/ocr/presentation/cloud_vision_settings_controller.dart';

class _DelayedWriteStore extends MemoryCloudVisionStore {
  _DelayedWriteStore({super.storedKey});

  Completer<void>? writeGate;
  Completer<void>? deleteGate;
  Completer<KeyringAvailability>? probeGate;

  @override
  Future<KeyringAvailability> get keyringAvailability async {
    final gate = probeGate;
    if (gate != null) {
      return gate.future;
    }
    return super.keyringAvailability;
  }

  @override
  Future<void> writeApiKey(String value) async {
    final gate = writeGate;
    if (gate != null) {
      await gate.future;
    }
    await super.writeApiKey(value);
  }

  @override
  Future<void> deleteApiKey() async {
    final gate = deleteGate;
    if (gate != null) {
      await gate.future;
    }
    await super.deleteApiKey();
  }
}

void main() {
  test('saveKey after provider dispose does not throw and still persists key', () async {
    final store = _DelayedWriteStore();
    final container = ProviderContainer(
      overrides: [cloudVisionStoreProvider.overrideWithValue(store)],
    );

    final sub = container.listen(cloudVisionSettingsProvider, (_, _) {});
    await container.read(cloudVisionSettingsProvider.future);

    final writeGate = Completer<void>();
    store.writeGate = writeGate;
    final notifier = container.read(cloudVisionSettingsProvider.notifier);

    final pendingSave = notifier.saveKey('AIzaSyFakeKey1234567890');
    sub.close();
    container.dispose();

    writeGate.complete();
    await expectLater(pendingSave, completes);
    expect(store.storedKey, 'AIzaSyFakeKey1234567890');
  });

  test('removeKey after provider dispose does not throw', () async {
    final store = _DelayedWriteStore(storedKey: 'AIzaSyFakeKey1234567890');
    final container = ProviderContainer(
      overrides: [cloudVisionStoreProvider.overrideWithValue(store)],
    );

    final sub = container.listen(cloudVisionSettingsProvider, (_, _) {});
    await container.read(cloudVisionSettingsProvider.future);

    final deleteGate = Completer<void>();
    store.deleteGate = deleteGate;
    final notifier = container.read(cloudVisionSettingsProvider.notifier);

    final pendingRemove = notifier.removeKey();
    sub.close();
    container.dispose();

    deleteGate.complete();
    await expectLater(pendingRemove, completes);
    expect(store.storedKey, isNull);
  });

  test('reload after provider dispose does not throw', () async {
    final store = _DelayedWriteStore();
    final container = ProviderContainer(
      overrides: [cloudVisionStoreProvider.overrideWithValue(store)],
    );

    final sub = container.listen(cloudVisionSettingsProvider, (_, _) {});
    await container.read(cloudVisionSettingsProvider.future);

    final probeGate = Completer<KeyringAvailability>();
    store.probeGate = probeGate;
    final notifier = container.read(cloudVisionSettingsProvider.notifier);

    final pendingReload = notifier.reload();
    sub.close();
    container.dispose();

    probeGate.complete(KeyringAvailability.available);
    await expectLater(pendingReload, completes);
  });
}
