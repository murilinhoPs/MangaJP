import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/features/dictionary/domain/svg_path_parser.dart';

void main() {
  test('absolute cubic ends at its last point', () {
    final path = parseSvgPathData('M10,10C20,20,30,30,40,40');
    final bounds = path.getBounds();
    expect(bounds.left, closeTo(10, 0.01));
    expect(bounds.bottom, closeTo(40, 0.01));
  });

  test('relative c and s chain from the current point', () {
    // KanjiVG style: compact negatives, implicit repeat of c.
    final path = parseSvgPathData('M60,55c0,10,0,20,0,30s10,10,30,0');
    final bounds = path.getBounds();
    expect(bounds.left, closeTo(60, 0.01));
    expect(bounds.right, closeTo(90, 0.01));
    expect(bounds.top, closeTo(55, 0.01));
  });

  test('implicit repetition and compact numbers', () {
    final path = parseSvgPathData(
      // Invented shape in the compact KanjiVG number style.
      'M30.5,20c0.1,0.5,0.2,1.5-0.1,2.5C28.25,30.8,26.6,38.4,24.5,45',
    );
    final bounds = path.getBounds();
    expect(bounds.bottom, closeTo(45, 0.01));
    expect(bounds.left, closeTo(24.5, 0.01));
  });

  test('m after a subpath is relative and lines repeat', () {
    final path = parseSvgPathData('M0,0l10,0 10,0m5,5h5v5z');
    final bounds = path.getBounds();
    expect(bounds.right, closeTo(30, 0.01));
    expect(bounds.bottom, closeTo(10, 0.01));
  });

  test('rejects arcs and data without a command', () {
    expect(() => parseSvgPathData('M0,0a1,1,0,0,1,2,2'), throwsFormatException);
    expect(() => parseSvgPathData('10,10'), throwsFormatException);
  });
}
