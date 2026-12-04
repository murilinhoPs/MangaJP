import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'dictionary_lookup.dart';
import 'jmdict_open.dart';
import 'jmdict_service.dart';

part 'jmdict_provider.g.dart';

/// The bundled dictionary could not be opened on this installation.
class DictionaryUnavailable implements Exception {
  const DictionaryUnavailable(this.cause);
  final Object cause;
}

/// Missing or invalid bundled assets cannot recover through automatic retries.
Duration? noDictionaryRetry(int retryCount, Object error) => null;

/// Opens the M0.5 JMdict asset read-only. Tests override with a fixture file.
@Riverpod(keepAlive: true, retry: noDictionaryRetry)
Future<JmdictService> jmdictService(Ref ref) async {
  final db = await openJmdictFromAsset().catchError((
    Object error,
    StackTrace stack,
  ) {
    Error.throwWithStackTrace(DictionaryUnavailable(error), stack);
  });
  final service = JmdictService()..open(db);
  ref.onDispose(service.close);
  return service;
}

@Riverpod(keepAlive: true, retry: noDictionaryRetry)
Future<DictionaryLookup> dictionaryLookup(Ref ref) async {
  final jmdict = await ref.watch(jmdictServiceProvider.future);
  return DictionaryLookup(jmdict);
}
