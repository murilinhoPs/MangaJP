// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'kanjivg_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Opens `kanjivg.sqlite` read-only (ADR-0007). Offline: asset only.
///
/// Returns `null` when the asset is missing or unreadable (e.g. a build
/// without the bake step): the kanji ficha then hides stroke order without
/// an error. Tests override with a fixture database.

@ProviderFor(kanjivgService)
final kanjivgServiceProvider = KanjivgServiceProvider._();

/// Opens `kanjivg.sqlite` read-only (ADR-0007). Offline: asset only.
///
/// Returns `null` when the asset is missing or unreadable (e.g. a build
/// without the bake step): the kanji ficha then hides stroke order without
/// an error. Tests override with a fixture database.

final class KanjivgServiceProvider
    extends
        $FunctionalProvider<
          AsyncValue<KanjivgService?>,
          KanjivgService?,
          FutureOr<KanjivgService?>
        >
    with $FutureModifier<KanjivgService?>, $FutureProvider<KanjivgService?> {
  /// Opens `kanjivg.sqlite` read-only (ADR-0007). Offline: asset only.
  ///
  /// Returns `null` when the asset is missing or unreadable (e.g. a build
  /// without the bake step): the kanji ficha then hides stroke order without
  /// an error. Tests override with a fixture database.
  KanjivgServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: _noRetry,
        name: r'kanjivgServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$kanjivgServiceHash();

  @$internal
  @override
  $FutureProviderElement<KanjivgService?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<KanjivgService?> create(Ref ref) {
    return kanjivgService(ref);
  }
}

String _$kanjivgServiceHash() => r'5dfba318314afb8f0657a447b7c672f2879d5e7f';
