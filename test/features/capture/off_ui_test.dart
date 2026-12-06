import 'dart:isolate';

import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/capture/domain/off_ui.dart';

int _isolateIdentity(int _) => Isolate.current.hashCode;

void main() {
  test('offUiCompute executes on a different isolate by default', () async {
    final caller = Isolate.current.hashCode;
    final worker = await offUiCompute(_isolateIdentity, 0);
    expect(worker, isNot(caller));
  });
}
