import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../data/cloud_vision_store.dart';
import '../data/ocr_repository.dart';
import '../domain/cloud_vision_exception.dart';

part 'cloud_vision_settings_controller.g.dart';

class CloudVisionSettingsState {
  const CloudVisionSettingsState({
    required this.keyringAvailability,
    required this.hasKey,
    required this.enabled,
    required this.privacyAccepted,
  });

  final KeyringAvailability keyringAvailability;
  final bool hasKey;
  final bool enabled;
  final bool privacyAccepted;

  /// Field and toggle stay usable unless the plugin is missing / errored.
  bool get keyringAvailable =>
      keyringAvailability != KeyringAvailability.unavailable;

  bool get keyringSlow => keyringAvailability == KeyringAvailability.slow;

  bool get keyringLocked => keyringAvailability == KeyringAvailability.locked;
}

@Riverpod()
class CloudVisionSettings extends _$CloudVisionSettings {
  @override
  Future<CloudVisionSettingsState> build() {
    ref.watch(cloudVisionStoreProvider);
    return _load();
  }

  /// Re-probe the keyring. Leaving Ajustes disposes this provider; calling
  /// this (or opening Ajustes again) must not reuse a cached locked/slow.
  Future<void> reload() async {
    state = const AsyncLoading();
    await _refreshStateIfMounted();
  }

  Future<void> _refreshStateIfMounted() async {
    if (!ref.mounted) {
      return;
    }
    final next = await _load();
    if (!ref.mounted) {
      return;
    }
    state = AsyncData(next);
  }

  Future<CloudVisionSettingsState> _load() async {
    final store = ref.read(cloudVisionStoreProvider);
    final availability = await store.keyringAvailability;

    if (availability == KeyringAvailability.unavailable) {
      if (await store.isEnabled) {
        await store.setEnabled(false);
      }
      return CloudVisionSettingsState(
        keyringAvailability: availability,
        hasKey: false,
        enabled: false,
        privacyAccepted: await store.privacyAccepted,
      );
    }

    if (availability == KeyringAvailability.slow) {
      final enabled = await store.isEnabled;
      return CloudVisionSettingsState(
        keyringAvailability: availability,
        // A slow read does not mean the key is gone. Toggle on (legacy) or
        // the saved-key hint (toggle off) both keep «Chave salva».
        hasKey: enabled || await store.hasKeyHint,
        enabled: enabled,
        privacyAccepted: await store.privacyAccepted,
      );
    }

    if (availability == KeyringAvailability.locked) {
      final enabled = await store.isEnabled;
      return CloudVisionSettingsState(
        keyringAvailability: availability,
        hasKey: enabled || await store.hasKeyHint,
        enabled: enabled,
        privacyAccepted: await store.privacyAccepted,
      );
    }

    late final String? key;
    try {
      key = await store.readApiKey();
    } on KeyringSlowException {
      final enabled = await store.isEnabled;
      return CloudVisionSettingsState(
        keyringAvailability: KeyringAvailability.slow,
        hasKey: enabled || await store.hasKeyHint,
        enabled: enabled,
        privacyAccepted: await store.privacyAccepted,
      );
    } on KeyringLockedException {
      final enabled = await store.isEnabled;
      return CloudVisionSettingsState(
        keyringAvailability: KeyringAvailability.locked,
        hasKey: enabled || await store.hasKeyHint,
        enabled: enabled,
        privacyAccepted: await store.privacyAccepted,
      );
    }
    final hasKey = key != null && key.isNotEmpty;
    final enabled = hasKey && await store.isEnabled;
    if (!hasKey && await store.isEnabled) {
      await store.setEnabled(false);
    }
    return CloudVisionSettingsState(
      keyringAvailability: availability,
      hasKey: hasKey,
      enabled: enabled,
      privacyAccepted: await store.privacyAccepted,
    );
  }

  Future<void> saveKey(String value) async {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      return;
    }
    try {
      await ref.read(cloudVisionStoreProvider).writeApiKey(trimmed);
    } on KeyringSlowException {
      await _refreshStateIfMounted();
      rethrow;
    } on KeyringLockedException {
      await _refreshStateIfMounted();
      rethrow;
    } on KeyringUnavailableException {
      await _refreshStateIfMounted();
      rethrow;
    }
    await _refreshStateIfMounted();
  }

  Future<void> removeKey() async {
    final store = ref.read(cloudVisionStoreProvider);
    try {
      await store.deleteApiKey();
    } on KeyringSlowException {
      await _refreshStateIfMounted();
      rethrow;
    } on KeyringLockedException {
      await _refreshStateIfMounted();
      rethrow;
    } on KeyringUnavailableException {
      await _refreshStateIfMounted();
      rethrow;
    }
    await store.setEnabled(false);
    await _refreshStateIfMounted();
  }

  Future<void> acceptPrivacy() async {
    await ref.read(cloudVisionStoreProvider).setPrivacyAccepted(true);
    await _refreshStateIfMounted();
  }

  /// Returns false when the toggle cannot turn on (no key / keyring).
  Future<bool> setEnabled(bool value) async {
    final current = state.value;
    if (current == null) {
      return false;
    }
    if (value) {
      if (!current.keyringAvailable || !current.hasKey) {
        return false;
      }
      await ref.read(cloudVisionStoreProvider).setEnabled(true);
    } else {
      await ref.read(cloudVisionStoreProvider).setEnabled(false);
    }
    if (!ref.mounted) {
      return false;
    }
    final next = await _load();
    if (!ref.mounted) {
      return false;
    }
    state = AsyncData(next);
    return next.enabled;
  }

  Future<CloudVisionException?> testKey() async {
    try {
      await ref.read(cloudVisionOcrEngineProvider).testKey();
      return null;
    } on CloudVisionException catch (error) {
      return error;
    }
  }
}
