import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:mecab_for_dart/mecab_dart.dart';
import 'package:path_provider/path_provider.dart';

import '../domain/morphological_terms.dart';

enum SegmenterStatus { pending, ready, failed }

/// Keeps MeCab and IPADIC off the UI isolate. Failures leave lookup available.
class MecabSegmenter extends ChangeNotifier {
  SegmenterStatus status = SegmenterStatus.pending;
  Isolate? _isolate;
  SendPort? _commands;
  final _responses = ReceivePort();
  final _pending = <int, Completer<List<MorphToken>>>{};
  int _nextId = 0;
  bool _disposed = false;

  Future<void> initialize() async {
    if (kIsWeb) {
      _setStatus(SegmenterStatus.failed);
      return;
    }
    try {
      final data = await rootBundle.load('assets/dict/ipadic.zip');
      final dir = await getApplicationSupportDirectory();
      if (_disposed) return;
      _responses.listen(_receive);
      final isolate = await Isolate.spawn(
        _worker,
        [
          _responses.sendPort,
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          dir.path,
        ],
        onError: _responses.sendPort,
        onExit: _responses.sendPort,
      );
      if (_disposed) {
        isolate.kill(priority: Isolate.immediate);
      } else {
        _isolate = isolate;
      }
    } catch (_) {
      _setStatus(SegmenterStatus.failed);
    }
  }

  Future<List<MorphToken>> parse(String text) {
    if (status != SegmenterStatus.ready || _commands == null) {
      return Future.error(StateError('Segmenter is not ready'));
    }
    final id = _nextId++;
    final result = Completer<List<MorphToken>>();
    _pending[id] = result;
    _commands!.send([id, text]);
    return result.future;
  }

  void _receive(dynamic message) {
    if (message is SendPort) {
      _commands = message;
      _setStatus(SegmenterStatus.ready);
    } else if (message is List && message.length == 2 && message[0] is int) {
      final completer = _pending.remove(message[0]);
      if (message[1] is String) {
        completer?.completeError(StateError(message[1] as String));
      } else {
        completer?.complete((message[1] as List).cast<MorphToken>());
      }
    } else {
      _setStatus(SegmenterStatus.failed);
      for (final request in _pending.values) {
        request.completeError(StateError('MeCab isolate stopped'));
      }
      _pending.clear();
    }
  }

  void _setStatus(SegmenterStatus next) {
    if (_disposed) return;
    status = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _commands?.send(null);
    _isolate?.kill(priority: Isolate.immediate);
    _responses.close();
    for (final request in _pending.values) {
      request.completeError(StateError('Segmenter disposed'));
    }
    _pending.clear();
    super.dispose();
  }
}

Future<void> _worker(List<Object> args) async {
  final reply = args[0] as SendPort;
  try {
    final bytes = args[1] as Uint8List;
    final digest = sha256.convert(bytes).toString();
    final destination = Directory('${args[2]}/ipadic-$digest');
    final marker = File('${destination.path}/.complete');
    if (!marker.existsSync() || marker.readAsStringSync() != digest) {
      final temp = await Directory(args[2] as String).createTemp('ipadic-');
      try {
        final archive = ZipDecoder().decodeBytes(bytes, verify: true);
        for (final file in archive.files) {
          if (!file.isFile || !file.name.startsWith('ipadic/')) continue;
          final name = file.name.substring('ipadic/'.length);
          if (name.isEmpty ||
              name.contains('/') ||
              name.contains('\\') ||
              name == '..') {
            throw const FormatException('Invalid IPADIC path');
          }
          await File('${temp.path}/$name')
              .writeAsBytes(file.content as List<int>);
        }
        for (final name in [
          'sys.dic',
          'unk.dic',
          'matrix.bin',
          'char.bin',
          'dicrc',
          'mecabrc',
        ]) {
          if (!File('${temp.path}/$name').existsSync()) {
            throw StateError('Missing $name');
          }
        }
        await File('${temp.path}/.complete').writeAsString(digest, flush: true);
        try {
          await temp.rename(destination.path);
        } on FileSystemException {
          if (!marker.existsSync() || marker.readAsStringSync() != digest) {
            rethrow;
          }
        }
      } finally {
        if (temp.existsSync()) await temp.delete(recursive: true);
      }
    }
    final mecab = await Mecab.create(dictDir: destination.path);
    final requests = ReceivePort();
    reply.send(requests.sendPort);
    await for (final dynamic request in requests) {
      if (request == null) break;
      final id = request[0] as int;
      final text = request[1] as String;
      try {
        var cursor = 0;
        final tokens = <MorphToken>[];
        for (final item in mecab.parse(text)) {
          if (item.surface == 'EOS' || item.surface.isEmpty) continue;
          final start = text.indexOf(item.surface, cursor);
          if (start < 0) {
            throw const FormatException('Token not found in source text');
          }
          final features = item.features;
          String feature(int index) =>
              index < features.length ? features[index] : '';
          cursor = start + item.surface.length;
          tokens.add(
            MorphToken(
              surface: item.surface,
              start: start,
              end: cursor,
              pos: feature(0),
              subtype: feature(1),
              base: feature(6),
              reading: feature(7),
            ),
          );
        }
        reply.send([id, tokens]);
      } catch (error) {
        reply.send([id, error.toString()]);
      }
    }
    mecab.dispose();
    requests.close();
  } catch (error) {
    reply.send(error.toString());
  }
}
