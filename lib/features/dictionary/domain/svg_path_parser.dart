import 'dart:ui';

/// Parses the SVG path `d` subset used by KanjiVG strokes into a [Path].
///
/// Supports M/m, L/l, H/h, V/v, C/c, S/s, Q/q, T/t and Z/z, with implicit
/// command repetition. Arcs are not used by KanjiVG and throw.
Path parseSvgPathData(String data) {
  final path = Path();
  final tokens = _tokenize(data);
  var i = 0;
  var command = '';
  var x = 0.0, y = 0.0;
  var startX = 0.0, startY = 0.0;
  // Last control point, for S/s and T/t reflection.
  double? ctrlX, ctrlY;
  var lastCommand = '';

  double next() {
    final token = tokens[i++];
    if (token is! double) {
      throw FormatException('Expected number in path data', data);
    }
    return token;
  }

  while (i < tokens.length) {
    final token = tokens[i];
    if (token is String) {
      command = token;
      i++;
    } else if (command.isEmpty) {
      throw FormatException('Path data must start with a command', data);
    }
    final relative = command == command.toLowerCase();
    final dx = relative ? x : 0.0;
    final dy = relative ? y : 0.0;
    switch (command.toUpperCase()) {
      case 'M':
        x = dx + next();
        y = dy + next();
        path.moveTo(x, y);
        startX = x;
        startY = y;
        // Extra pairs after M are implicit L.
        command = relative ? 'l' : 'L';
        ctrlX = ctrlY = null;
      case 'L':
        x = dx + next();
        y = dy + next();
        path.lineTo(x, y);
        ctrlX = ctrlY = null;
      case 'H':
        x = dx + next();
        path.lineTo(x, y);
        ctrlX = ctrlY = null;
      case 'V':
        y = dy + next();
        path.lineTo(x, y);
        ctrlX = ctrlY = null;
      case 'C':
        final x1 = dx + next(), y1 = dy + next();
        final x2 = dx + next(), y2 = dy + next();
        x = dx + next();
        y = dy + next();
        path.cubicTo(x1, y1, x2, y2, x, y);
        ctrlX = x2;
        ctrlY = y2;
      case 'S':
        final reflect = 'CS'.contains(lastCommand.toUpperCase());
        final x1 = reflect && ctrlX != null ? 2 * x - ctrlX : x;
        final y1 = reflect && ctrlY != null ? 2 * y - ctrlY : y;
        final x2 = dx + next(), y2 = dy + next();
        x = dx + next();
        y = dy + next();
        path.cubicTo(x1, y1, x2, y2, x, y);
        ctrlX = x2;
        ctrlY = y2;
      case 'Q':
        final x1 = dx + next(), y1 = dy + next();
        x = dx + next();
        y = dy + next();
        path.quadraticBezierTo(x1, y1, x, y);
        ctrlX = x1;
        ctrlY = y1;
      case 'T':
        final reflect = 'QT'.contains(lastCommand.toUpperCase());
        final x1 = reflect && ctrlX != null ? 2 * x - ctrlX : x;
        final y1 = reflect && ctrlY != null ? 2 * y - ctrlY : y;
        x = dx + next();
        y = dy + next();
        path.quadraticBezierTo(x1, y1, x, y);
        ctrlX = x1;
        ctrlY = y1;
      case 'Z':
        path.close();
        x = startX;
        y = startY;
        ctrlX = ctrlY = null;
      default:
        throw FormatException('Unsupported path command "$command"', data);
    }
    lastCommand = command;
    if (command.toUpperCase() == 'Z' &&
        i < tokens.length &&
        tokens[i] is double) {
      throw FormatException('Numbers after Z', data);
    }
  }
  return path;
}

final _token = RegExp(
  r'[MmLlHhVvCcSsQqTtZzAa]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?',
);

List<Object> _tokenize(String data) {
  return [
    for (final match in _token.allMatches(data))
      _isCommand(match[0]!) ? match[0]! : double.parse(match[0]!),
  ];
}

bool _isCommand(String token) =>
    token.length == 1 && RegExp('[A-Za-z]').hasMatch(token);
