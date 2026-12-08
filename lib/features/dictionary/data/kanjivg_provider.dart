import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'jmdict_open.dart';
import 'kanjivg_service.dart';

part 'kanjivg_provider.g.dart';

/// Opens `kanjivg.sqlite` read-only (ADR-0007). Offline: asset only.
///
/// Returns `null` when the asset is missing or unreadable (e.g. a build
/// without the bake step): the kanji ficha then hides stroke order without
/// an error. Tests override with a fixture database.
@Riverpod(keepAlive: true, retry: _noRetry)
Future<KanjivgService?> kanjivgService(Ref ref) async {
  try {
    final db = await openBundledSqlite(
      assetPath: KanjivgService.assetPath,
      fileName: KanjivgService.fileName,
    );
    final service = KanjivgService(db);
    ref.onDispose(service.close);
    return service;
  } catch (_) {
    return null;
  }
}

Duration? _noRetry(int retryCount, Object error) => null;
