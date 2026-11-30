import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Probe of Keychain / Keystore / libsecret.
///
/// [slow] is a hang: the plugin never returned within [pluginTimeout] plus
/// [interactiveTimeout]. The key is not treated as missing.
/// [locked] is a cancelled / failed GNOME unlock: catchable, retryable.
/// [unavailable] is an error or a missing plugin (nothing is saved in plaintext).
enum KeyringAvailability { available, slow, locked, unavailable }

/// Plugin read/write did not finish within [FlutterCloudVisionStore.pluginTimeout].
final class KeyringSlowException implements Exception {
  const KeyringSlowException();

  @override
  String toString() => 'keyring slow';
}

/// GNOME keyring dialog cancelled, or unlock returned false.
///
/// Distinct from [KeyringUnavailableException]: the plugin is present, the
/// user can try again. Native `throw "Failed to unlock the keyring"` used to
/// kill the Linux process (`terminate called after throwing 'char const*'`).
final class KeyringLockedException implements Exception {
  const KeyringLockedException();

  @override
  String toString() => 'keyring locked';
}

/// Plugin missing, threw, or platform has no secure storage (including web).
final class KeyringUnavailableException implements Exception {
  const KeyringUnavailableException();

  @override
  String toString() => 'keyring unavailable';
}

/// Linux plugin `PlatformException(code: KeyringLocked)` or the old
/// «Failed to unlock the keyring» C-string message, now mapped on the channel.
bool isKeyringLockedError(Object error) {
  if (error is KeyringLockedException) {
    return true;
  }
  if (error is PlatformException) {
    final blob = '${error.code} ${error.message ?? ''} ${error.details ?? ''}'
        .toLowerCase();
    return blob.contains('keyringlocked') ||
        blob.contains('failed to unlock the keyring');
  }
  final text = error.toString().toLowerCase();
  return text.contains('keyringlocked') ||
      text.contains('failed to unlock the keyring');
}

/// Key + toggle + privacy. The API key never goes to Drift / prefs / backup.
abstract class CloudVisionStore {
  Future<KeyringAvailability> get keyringAvailability;
  Future<bool> get isKeyringAvailable;
  Future<String?> readApiKey({Duration? interactiveTimeout});
  Future<void> writeApiKey(String value);
  Future<void> deleteApiKey();
  Future<bool> get isEnabled;
  Future<void> setEnabled(bool value);
  Future<bool> get privacyAccepted;
  Future<void> setPrivacyAccepted(bool value);

  /// Whether a key was saved. Boolean only — never the key itself.
  ///
  /// Used when the plugin is [KeyringAvailability.slow] or `.locked` and the
  /// toggle is off: a slow read must not blank «Chave salva».
  Future<bool> get hasKeyHint;
}

/// In-memory store for tests and `--dart-define=MANGAJP_CLOUD_VISION_SHOT=…`.
/// Never used as a production fallback when the keyring is missing.
class MemoryCloudVisionStore implements CloudVisionStore {
  MemoryCloudVisionStore({
    this.keyringAvailable = true,
    this.keyringSlow = false,
    this.keyringLocked = false,
    this.storedKey,
    this.enabledFlag = false,
    this.privacyAcceptedFlag = false,
  });

  bool keyringAvailable;
  bool keyringSlow;
  bool keyringLocked;
  String? storedKey;
  bool enabledFlag;
  bool privacyAcceptedFlag;
  int availabilityProbes = 0;

  @override
  Future<KeyringAvailability> get keyringAvailability async {
    availabilityProbes++;
    if (!keyringAvailable) {
      return KeyringAvailability.unavailable;
    }
    if (keyringSlow) {
      return KeyringAvailability.slow;
    }
    if (keyringLocked) {
      return KeyringAvailability.locked;
    }
    return KeyringAvailability.available;
  }

  @override
  Future<bool> get isKeyringAvailable async =>
      await keyringAvailability != KeyringAvailability.unavailable;

  @override
  Future<String?> readApiKey({Duration? interactiveTimeout}) async {
    if (keyringSlow) {
      throw const KeyringSlowException();
    }
    if (keyringLocked) {
      throw const KeyringLockedException();
    }
    return storedKey;
  }

  @override
  Future<void> writeApiKey(String value) async {
    if (!keyringAvailable) {
      throw const KeyringUnavailableException();
    }
    if (keyringSlow) {
      throw const KeyringSlowException();
    }
    if (keyringLocked) {
      throw const KeyringLockedException();
    }
    storedKey = value;
  }

  @override
  Future<void> deleteApiKey() async {
    if (keyringSlow) {
      throw const KeyringSlowException();
    }
    if (keyringLocked) {
      throw const KeyringLockedException();
    }
    storedKey = null;
  }

  @override
  Future<bool> get isEnabled async => enabledFlag;

  @override
  Future<void> setEnabled(bool value) async {
    enabledFlag = value;
  }

  @override
  Future<bool> get privacyAccepted async => privacyAcceptedFlag;

  @override
  Future<void> setPrivacyAccepted(bool value) async {
    privacyAcceptedFlag = value;
  }

  @override
  Future<bool> get hasKeyHint async =>
      storedKey != null && storedKey!.isNotEmpty;
}

/// Keychain / Keystore / libsecret for the key; SharedPreferences for flags.
class FlutterCloudVisionStore implements CloudVisionStore {
  FlutterCloudVisionStore({
    FlutterSecureStorage? storage,
    Future<SharedPreferences> Function()? prefs,
    Future<String?> Function()? readPlugin,
    Future<void> Function(String value)? writePlugin,
    Future<void> Function()? deletePlugin,
    Duration? pluginTimeout,
    Duration? interactiveTimeout,
  }) : _prefs = prefs ?? SharedPreferences.getInstance,
       _pluginTimeout = pluginTimeout ?? FlutterCloudVisionStore.pluginTimeout,
       _interactiveTimeout =
           interactiveTimeout ?? FlutterCloudVisionStore.interactiveTimeout {
    final plugin = storage ?? const FlutterSecureStorage();
    _readPlugin = readPlugin ?? () => plugin.read(key: apiKeyStorageKey);
    _writePlugin =
        writePlugin ??
        (value) => plugin.write(key: apiKeyStorageKey, value: value);
    _deletePlugin = deletePlugin ?? () => plugin.delete(key: apiKeyStorageKey);
  }

  static const apiKeyStorageKey = 'cloud_vision_api_key';
  static const enabledPref = 'ocr.cloud_vision.enabled';
  static const privacyPref = 'ocr.cloud_vision.privacy_accepted';
  static const hasKeyPref = 'ocr.cloud_vision.has_key';
  static const pluginTimeout = Duration(milliseconds: 400);

  /// Extra wait after [pluginTimeout] so a GNOME Cancel (~12 s) or a slow
  /// Keystore read is not classified as a hang. `Duration.zero` = hang at
  /// [pluginTimeout] (tests).
  static const interactiveTimeout = Duration(seconds: 45);

  /// Shorter wait after [pluginTimeout] when reading the key during OCR
  /// capture, so a hung keyring falls back to `manga-ocr` quickly.
  static const captureInteractiveTimeout = Duration(seconds: 3);

  final Future<SharedPreferences> Function() _prefs;
  final Duration _pluginTimeout;
  final Duration _interactiveTimeout;
  late final Future<String?> Function() _readPlugin;
  late final Future<void> Function(String value) _writePlugin;
  late final Future<void> Function() _deletePlugin;

  Future<_GuardOutcome<T>> _guard<T>(
    Future<T> Function() run, {
    Duration? interactiveTimeout,
  }) async {
    final effectiveInteractive = interactiveTimeout == null
        ? _interactiveTimeout
        : (interactiveTimeout < _interactiveTimeout
            ? interactiveTimeout
            : _interactiveTimeout);
    final future = run();
    try {
      return _GuardOutcome.ok(await future.timeout(_pluginTimeout));
    } on TimeoutException {
      // Interactive keyring prompt (GNOME) can sit open well past 400 ms.
      // Keep waiting for Cancel / unlock / a late success instead of racing
      // it. A future that never completes still becomes a hang.
      if (effectiveInteractive <= Duration.zero) {
        future.ignore();
        return const _GuardOutcome.timeout();
      }
      try {
        return _GuardOutcome.ok(await future.timeout(effectiveInteractive));
      } on TimeoutException {
        future.ignore();
        return const _GuardOutcome.timeout();
      } catch (error) {
        return _mapGuardError(error);
      }
    } catch (error) {
      return _mapGuardError(error);
    }
  }

  _GuardOutcome<T> _mapGuardError<T>(Object error) {
    if (isKeyringLockedError(error)) {
      return _GuardOutcome<T>.locked();
    }
    return _GuardOutcome<T>.failed();
  }

  Future<_GuardOutcome<String?>> _readRaw({Duration? interactiveTimeout}) {
    return _guard(_readPlugin, interactiveTimeout: interactiveTimeout);
  }

  @override
  Future<KeyringAvailability> get keyringAvailability async {
    if (kIsWeb) {
      return KeyringAvailability.unavailable;
    }
    final result = await _readRaw();
    if (result.timedOut) {
      return KeyringAvailability.slow;
    }
    if (result.locked) {
      return KeyringAvailability.locked;
    }
    if (result.failed) {
      return KeyringAvailability.unavailable;
    }
    return KeyringAvailability.available;
  }

  @override
  Future<bool> get isKeyringAvailable async =>
      await keyringAvailability != KeyringAvailability.unavailable;

  @override
  Future<String?> readApiKey({Duration? interactiveTimeout}) async {
    if (kIsWeb) {
      return null;
    }
    final result = await _readRaw(interactiveTimeout: interactiveTimeout);
    if (result.timedOut) {
      throw const KeyringSlowException();
    }
    if (result.locked) {
      throw const KeyringLockedException();
    }
    if (result.failed) {
      return null;
    }
    final value = result.value;
    if (value == null || value.isEmpty) {
      await _setHasKeyHint(false);
      return null;
    }
    await _setHasKeyHint(true);
    return value;
  }

  @override
  Future<void> writeApiKey(String value) async {
    if (kIsWeb) {
      throw const KeyringUnavailableException();
    }
    final ok = await _guard(() async {
      await _writePlugin(value);
      return true;
    });
    if (ok.timedOut) {
      throw const KeyringSlowException();
    }
    if (ok.locked) {
      throw const KeyringLockedException();
    }
    if (ok.failed || ok.value != true) {
      throw const KeyringUnavailableException();
    }
    await _setHasKeyHint(true);
  }

  @override
  Future<void> deleteApiKey() async {
    if (kIsWeb) {
      throw const KeyringUnavailableException();
    }
    final ok = await _guard(() async {
      await _deletePlugin();
      return true;
    });
    if (ok.timedOut) {
      throw const KeyringSlowException();
    }
    if (ok.locked) {
      throw const KeyringLockedException();
    }
    if (ok.failed || ok.value != true) {
      throw const KeyringUnavailableException();
    }
    await _setHasKeyHint(false);
  }

  @override
  Future<bool> get isEnabled async {
    final prefs = await _guard(_prefs);
    return prefs.value?.getBool(enabledPref) ?? false;
  }

  @override
  Future<void> setEnabled(bool value) async {
    final prefs = await _guard(_prefs);
    await prefs.value?.setBool(enabledPref, value);
  }

  @override
  Future<bool> get privacyAccepted async {
    final prefs = await _guard(_prefs);
    return prefs.value?.getBool(privacyPref) ?? false;
  }

  @override
  Future<void> setPrivacyAccepted(bool value) async {
    final prefs = await _guard(_prefs);
    await prefs.value?.setBool(privacyPref, value);
  }

  @override
  Future<bool> get hasKeyHint async {
    final prefs = await _guard(_prefs);
    return prefs.value?.getBool(hasKeyPref) ?? false;
  }

  Future<void> _setHasKeyHint(bool value) async {
    final prefs = await _guard(_prefs);
    await prefs.value?.setBool(hasKeyPref, value);
  }
}

final class _GuardOutcome<T> {
  const _GuardOutcome.ok(T this.value)
    : timedOut = false,
      locked = false,
      failed = false;
  const _GuardOutcome.timeout()
    : value = null,
      timedOut = true,
      locked = false,
      failed = false;
  const _GuardOutcome.locked()
    : value = null,
      timedOut = false,
      locked = true,
      failed = false;
  const _GuardOutcome.failed()
    : value = null,
      timedOut = false,
      locked = false,
      failed = true;

  final T? value;
  final bool timedOut;
  final bool locked;
  final bool failed;
}
