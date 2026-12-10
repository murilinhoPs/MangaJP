import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'jmdict_open.dart';
import 'jmnedict_service.dart';

part 'jmnedict_provider.g.dart';

/// Opens `jmnedict.sqlite` the first time a name is queried. Not at startup.
///
/// A missing or broken asset resolves to null. Lookup then stays on JMdict
/// and does not crash. [retry] is off so a missing file is not retried.
@Riverpod(keepAlive: true, retry: _noRetry)
Future<JmnedictService?> jmnedictService(Ref ref) async {
  try {
    final db = await openBundledSqlite(
      assetPath: JmnedictService.assetPath,
      fileName: JmnedictService.fileName,
    );
    final service = JmnedictService(db);
    ref.onDispose(service.close);
    return service;
  } catch (_) {
    return null;
  }
}

Duration? _noRetry(int retryCount, Object error) => null;
