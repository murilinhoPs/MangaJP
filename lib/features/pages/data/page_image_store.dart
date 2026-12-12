import 'dart:typed_data';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'page_image_store_stub.dart'
    if (dart.library.io) 'page_image_store_io.dart'
    as impl;

part 'page_image_store.g.dart';

@Riverpod(keepAlive: true)
PageImageStore pageImageStore(Ref ref) => const PageImageStore();

/// Copies the captured page image into app storage and returns its path.
///
/// Native: writes `{documents}/pages/{pageId}.png` via `path_provider` and
/// returns the relative path `pages/{pageId}.png` so container UUID changes
/// (e.g. iOS reinstall/update) do not break saved pages.
/// Web: always `null` (no overlay image).
class PageImageStore {
  const PageImageStore({this.documentsPath});

  /// Test override. Production uses `getApplicationDocumentsDirectory()`.
  final String? documentsPath;

  Future<String?> savePageImage({
    required String pageId,
    required Uint8List bytes,
  }) {
    return impl.savePageImage(
      pageId: pageId,
      bytes: bytes,
      documentsPath: documentsPath,
    );
  }

  /// Resolves a stored [storedPath] (relative `pages/{id}.png` or legacy
  /// absolute path) to a readable local file path on native, or `null` on web.
  Future<String?> resolvePageImagePath(String? storedPath) {
    return impl.resolvePageImagePath(
      storedPath: storedPath,
      documentsPath: documentsPath,
    );
  }

  /// Deletes the stored page PNG after the database commit.
  ///
  /// A missing file is not an error. Other IO failures are ignored so a
  /// committed delete is not reported as a failure.
  Future<void> deleteStoredImage(String? storedPath) {
    return impl.deleteStoredImage(
      storedPath: storedPath,
      documentsPath: documentsPath,
    );
  }
}

/// Normalizes a legacy absolute `.../pages/<file>` path to `pages/<file>`.
/// Nested paths below `pages/` keep their subdirectories.
///
/// Leaves relative `pages/<file>` paths, `null`, empty strings, and unrelated
/// paths (such as test paths outside `pages/`) unchanged.
String? normalizePageImagePath(String? storedPath) {
  if (storedPath == null || storedPath.isEmpty) {
    return storedPath;
  }
  final normalized = storedPath.replaceAll('\\', '/');
  const marker = '/pages/';
  final idx = normalized.startsWith('pages/')
      ? 0
      : normalized.indexOf(marker) + 1;
  if (idx >= 0 && normalized.startsWith('pages/', idx)) {
    final relative = normalized.substring(idx);
    final parts = relative.substring(6).split('/');
    if (parts.every((part) => part.isNotEmpty && part != '.' && part != '..')) {
      return relative;
    }
  }
  return storedPath;
}
