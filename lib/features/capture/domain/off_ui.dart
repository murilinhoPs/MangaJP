import 'package:flutter/foundation.dart';

/// Runs [callback] off the UI isolate in production.
///
/// Widget tests that cannot pump isolate completions may explicitly opt into
/// inline execution. Ordinary tests exercise the production [compute] path.
@visibleForTesting
bool debugOffUiRunInline = false;

Future<R> offUiCompute<Q, R>(ComputeCallback<Q, R> callback, Q message) {
  if (debugOffUiRunInline) {
    return Future<R>(() => callback(message));
  }
  return compute(callback, message);
}
