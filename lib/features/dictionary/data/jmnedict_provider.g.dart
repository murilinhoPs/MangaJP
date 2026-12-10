// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'jmnedict_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Opens `jmnedict.sqlite` the first time a name is queried. Not at startup.
///
/// A missing or broken asset resolves to null. Lookup then stays on JMdict
/// and does not crash. [retry] is off so a missing file is not retried.

@ProviderFor(jmnedictService)
final jmnedictServiceProvider = JmnedictServiceProvider._();

/// Opens `jmnedict.sqlite` the first time a name is queried. Not at startup.
///
/// A missing or broken asset resolves to null. Lookup then stays on JMdict
/// and does not crash. [retry] is off so a missing file is not retried.

final class JmnedictServiceProvider
    extends
        $FunctionalProvider<
          AsyncValue<JmnedictService?>,
          JmnedictService?,
          FutureOr<JmnedictService?>
        >
    with $FutureModifier<JmnedictService?>, $FutureProvider<JmnedictService?> {
  /// Opens `jmnedict.sqlite` the first time a name is queried. Not at startup.
  ///
  /// A missing or broken asset resolves to null. Lookup then stays on JMdict
  /// and does not crash. [retry] is off so a missing file is not retried.
  JmnedictServiceProvider._()
    : super(
        from: null,
        argument: null,
        retry: _noRetry,
        name: r'jmnedictServiceProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$jmnedictServiceHash();

  @$internal
  @override
  $FutureProviderElement<JmnedictService?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<JmnedictService?> create(Ref ref) {
    return jmnedictService(ref);
  }
}

String _$jmnedictServiceHash() => r'8d9d46d9bb298cd1015b07abf8c6a7ba9188f16f';
