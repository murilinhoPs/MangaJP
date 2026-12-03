import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'page_image_store.dart';

Future<String?> savePageImage({
  required String pageId,
  required Uint8List bytes,
  String? documentsPath,
}) async {
  final root = await _documents(documentsPath);
  final dir = Directory('${root.path}/pages');
  dir.createSync(recursive: true);
  final file = File('${dir.path}/$pageId.png');
  // Sync IO so widget tests (fake async) can persist without runAsync.
  file.writeAsBytesSync(bytes, flush: true);
  return 'pages/$pageId.png';
}

Future<String?> resolvePageImagePath({
  required String? storedPath,
  String? documentsPath,
}) async {
  if (storedPath == null || storedPath.isEmpty) {
    return null;
  }
  final normalized = storedPath.replaceAll('\\', '/');
  if (_isRelativePath(normalized)) {
    final root = await _documents(documentsPath);
    return '${root.path}/$normalized';
  }
  if (File(storedPath).existsSync()) {
    return storedPath;
  }
  final relative = normalizePageImagePath(storedPath);
  if (relative != null && relative != storedPath) {
    final root = await _documents(documentsPath);
    return '${root.path}/$relative';
  }
  return storedPath;
}

Future<void> deleteStoredImage({
  required String? storedPath,
  String? documentsPath,
}) async {
  final resolved = await resolvePageImagePath(
    storedPath: storedPath,
    documentsPath: documentsPath,
  );
  if (resolved == null || resolved.isEmpty) {
    return;
  }
  final file = File(resolved);
  if (!file.existsSync()) {
    return;
  }
  try {
    file.deleteSync();
  } catch (_) {}
}

bool _isRelativePath(String path) {
  if (path.startsWith('/') || path.startsWith(r'\')) {
    return false;
  }
  if (path.length >= 2 && path[1] == ':') {
    final code = path.codeUnitAt(0);
    final isLetter = (code >= 65 && code <= 90) || (code >= 97 && code <= 122);
    if (isLetter) {
      return false;
    }
  }
  return true;
}

Future<Directory> _documents(String? documentsPath) async {
  if (documentsPath != null && documentsPath.isNotEmpty) {
    return Directory(documentsPath);
  }
  if (_inWidgetTest) {
    final dir = Directory('${Directory.systemTemp.path}/mangajp-page-images');
    dir.createSync(recursive: true);
    return dir;
  }
  try {
    return await getApplicationDocumentsDirectory();
  } catch (_) {
    final dir = Directory('${Directory.systemTemp.path}/mangajp-page-images');
    dir.createSync(recursive: true);
    return dir;
  }
}

bool get _inWidgetTest {
  try {
    return WidgetsBinding.instance.runtimeType.toString().contains('Test');
  } catch (_) {
    return true;
  }
}
