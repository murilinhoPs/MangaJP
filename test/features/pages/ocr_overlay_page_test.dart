import 'dart:io';
import 'dart:ui';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:manga_jp/app.dart';
import 'package:manga_jp/core/database/app_database.dart';
import 'package:manga_jp/core/database/app_database_provider.dart';
import 'package:manga_jp/core/router/routes.dart';
import 'package:manga_jp/core/shell/shell_layout.dart';
import 'package:manga_jp/core/theme/app_theme.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_provider.dart';
import 'package:manga_jp/features/dictionary/data/jmdict_service.dart';
import 'package:manga_jp/features/dictionary/presentation/lookup_sheet.dart';
import 'package:manga_jp/features/home/presentation/home_page.dart';
import 'package:manga_jp/features/pages/data/ocr_blocks_json.dart';
import 'package:manga_jp/features/pages/data/page_image_store.dart';
import 'package:manga_jp/features/pages/domain/ocr_block_geometry.dart';
import 'package:manga_jp/features/pages/domain/page_labels.dart';
import 'package:manga_jp/features/pages/presentation/ocr_overlay.dart';
import 'package:manga_jp/features/pages/presentation/page_detail_page.dart';
import 'package:manga_jp/features/pages/presentation/page_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';

import '../dictionary/bake_jmdict_fixture.dart';

const _phone = Size(390, 844);
const _desktop = Size(1280, 800);

/// Widget tests skip FileImage; a non-empty path is enough for hasImage.
const _imagePath = '/overlay-test.png';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  late String jmdictPath;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('overlay_page_');
    jmdictPath = await bakeJmdictFixture(tmp);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    debugPageImageUsePlaceholder = true;
  });

  tearDown(() {
    debugPageImageUsePlaceholder = false;
  });

  tearDownAll(() async {
    if (tmp.existsSync()) {
      await tmp.delete(recursive: true);
    }
  });

  for (final size in [_phone, _desktop]) {
    final label = '${size.width.toInt()}x${size.height.toInt()}';
    final wide = size.width >= 900;

    testWidgets('overlay on draws boxes on the page image at $label', (
      tester,
    ) async {
      await _openPage(
        tester,
        size: size,
        jmdictPath: jmdictPath,
        imagePath: _imagePath,
        cropId: 'box-on',
      );

      expect(find.byKey(PageDetailKeys.image), findsOneWidget);
      expect(find.byKey(PageDetailKeys.overlay), findsOneWidget);
      expect(find.byKey(PageOverlayKeys.box('box-on')), findsOneWidget);
      expect(find.byKey(PageDetailKeys.ocrText), findsNothing);
      expect(_toggle(wide), findsOneWidget);
      if (!wide) {
        expect(
          tester.getSize(find.byKey(PageDetailKeys.overlayToggle)),
          const Size(48, 48),
        );
      }

      final paint = tester.widget<CustomPaint>(
        find.byKey(PageOverlayKeys.boxPaint('box-on')),
      );
      final painter = paint.painter! as OcrBoxPainter;
      expect(painter.dashed, isFalse);
      expect(painter.borderWidth, 1.5);
      expect(painter.fill, AppColors.overlayOcrBoxFill);
      expect(painter.selected, isFalse);
    });

    testWidgets('overlay off hides boxes and keeps the image at $label', (
      tester,
    ) async {
      await _openPage(
        tester,
        size: size,
        jmdictPath: jmdictPath,
        imagePath: _imagePath,
        cropId: 'box-off',
      );

      await tester.tap(_toggle(wide));
      await tester.pumpAndSettle();

      expect(find.byKey(PageDetailKeys.image), findsOneWidget);
      expect(find.byKey(PageDetailKeys.overlay), findsNothing);
      expect(find.byKey(PageOverlayKeys.box('box-off')), findsNothing);
      expect(find.byKey(PageDetailKeys.ocrText), findsNothing);
    });

    testWidgets('toggle is hidden when the page has no image at $label', (
      tester,
    ) async {
      await _openPage(
        tester,
        size: size,
        jmdictPath: jmdictPath,
        cropId: 'no-img',
      );

      expect(find.byKey(PageDetailKeys.overlayToggle), findsNothing);
      expect(find.byKey(ShellKeys.command('ocr-overlay')), findsNothing);
      expect(find.byKey(PageDetailKeys.image), findsNothing);
      expect(find.byKey(PageDetailKeys.ocrText), findsOneWidget);
      expect(find.text('猫を食べた。'), findsOneWidget);
    });

    testWidgets('tap box opens lookup for the first term at $label', (
      tester,
    ) async {
      await _openPage(
        tester,
        size: size,
        jmdictPath: jmdictPath,
        imagePath: _imagePath,
        cropId: 'tap-box',
      );

      await tester.tap(find.byKey(PageOverlayKeys.box('tap-box')));
      await tester.pumpAndSettle();

      if (wide) {
        expect(find.byKey(LookupSheetKeys.drawer), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(LookupSheetKeys.drawer),
            matching: find.text('猫'),
          ),
          findsWidgets,
        );
      } else {
        expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(LookupSheetKeys.sheet),
            matching: find.text('猫'),
          ),
          findsWidgets,
        );
      }
      final paint = tester.widget<CustomPaint>(
        find.byKey(PageOverlayKeys.boxPaint('tap-box')),
      );
      expect((paint.painter! as OcrBoxPainter).selected, isTrue);
      expect((paint.painter! as OcrBoxPainter).borderWidth, 2);
    });

    testWidgets(
      'tap character in phrase header re-runs lookup from that index at $label',
      (tester) async {
        await _openPage(
          tester,
          size: size,
          jmdictPath: jmdictPath,
          imagePath: _imagePath,
          cropId: 'tap-phrase',
        );

        await tester.tap(find.byKey(PageOverlayKeys.box('tap-phrase')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data,
          '猫',
        );

        final phraseFinder = find.byKey(LookupSheetKeys.phrase);
        final paragraph = tester.renderObject<RenderParagraph>(phraseFinder);
        final targetIndex = '猫を食べた。'.indexOf('食');
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: targetIndex, extentOffset: targetIndex + 1),
        );
        expect(boxes, isNotEmpty);
        final center = paragraph.localToGlobal(boxes.first.toRect().center);
        await tester.tapAt(center);
        await tester.pumpAndSettle();

        expect(
          tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data,
          '食べる',
        );
      },
    );

    testWidgets(
      'phrase terms strip shows complete words and switches lookup at $label',
      (tester) async {
        await _openPage(
          tester,
          size: size,
          jmdictPath: jmdictPath,
          imagePath: _imagePath,
          cropId: 'terms-box',
        );

        await tester.tap(find.byKey(PageOverlayKeys.box('terms-box')));
        await tester.pumpAndSettle();

        expect(find.byKey(LookupSheetKeys.terms), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(LookupSheetKeys.terms),
            matching: find.text('猫'),
          ),
          findsOneWidget,
        );
        final eaten = find.descendant(
          of: find.byKey(LookupSheetKeys.terms),
          matching: find.text('食べた'),
        );
        expect(eaten, findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data,
          '猫',
        );

        await tester.tap(eaten);
        await tester.pumpAndSettle();

        expect(
          tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data,
          '食べる',
        );
        expect(find.byKey(LookupSheetKeys.terms), findsOneWidget);
      },
    );

    testWidgets(
      'tap box 1 then box 2 switches lookup without crash at $label',
      (tester) async {
        await _openPage(
          tester,
          size: size,
          jmdictPath: jmdictPath,
          imagePath: _imagePath,
          cropId: 'switch-a',
          extraCropId: 'switch-b',
        );

        await tester.tap(find.byKey(PageOverlayKeys.box('switch-a')));
        await tester.pumpAndSettle();
        expect(
          tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data,
          '猫',
        );

        await tester.tap(find.byKey(PageOverlayKeys.box('switch-b')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(LookupSheetKeys.lemma), findsOneWidget);
        expect(
          tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data,
          '高い',
        );
      },
    );

    testWidgets('low-confidence box is dashed at $label', (tester) async {
      await _openPage(
        tester,
        size: size,
        jmdictPath: jmdictPath,
        imagePath: _imagePath,
        cropId: 'low',
        blocks: const [
          OcrBlockGeometry(
            text: '猫',
            confidence: 0.3,
            left: 0.1,
            top: 0.1,
            width: 0.8,
            height: 0.8,
          ),
        ],
      );

      final paint = tester.widget<CustomPaint>(
        find.byKey(PageOverlayKeys.boxPaint('low#0')),
      );
      expect((paint.painter! as OcrBoxPainter).dashed, isTrue);
    });
  }

  testWidgets('Tab then Enter with lookup open switches term on 1280x800', (
    tester,
  ) async {
    await _openPage(
      tester,
      size: _desktop,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'enter-a',
      extraCropId: 'enter-b',
    );

    await tester.tap(find.byKey(PageOverlayKeys.box('enter-a')));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data, '猫');

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data, '高い');
  });

  testWidgets('B toggles overlay on 1280x800', (tester) async {
    await _openPage(
      tester,
      size: _desktop,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'key-b',
    );
    expect(find.byKey(PageDetailKeys.overlay), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    expect(find.byKey(PageDetailKeys.overlay), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    expect(find.byKey(PageDetailKeys.overlay), findsOneWidget);
  });

  testWidgets('Tab / Enter / Esc on 1280x800', (tester) async {
    await _openPage(
      tester,
      size: _desktop,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'key-tab',
      extraCropId: 'key-tab-2',
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    var paint = tester.widget<CustomPaint>(
      find.byKey(PageOverlayKeys.boxPaint('key-tab')),
    );
    expect((paint.painter! as OcrBoxPainter).selected, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.drawer), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(LookupSheetKeys.drawer),
        matching: find.text('猫'),
      ),
      findsWidgets,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    paint = tester.widget<CustomPaint>(
      find.byKey(PageOverlayKeys.boxPaint('key-tab')),
    );
    expect((paint.painter! as OcrBoxPainter).selected, isFalse);
    expect(find.text(PageLabels.toquePalavra), findsOneWidget);
  });

  testWidgets('desktop hover uses the hover fill token', (tester) async {
    await _openPage(
      tester,
      size: _desktop,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'hover',
    );

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await tester.pump();
    await gesture.moveTo(
      tester.getCenter(find.byKey(PageOverlayKeys.box('hover'))),
    );
    await tester.pumpAndSettle();

    final paint = tester.widget<CustomPaint>(
      find.byKey(PageOverlayKeys.boxPaint('hover')),
    );
    final painter = paint.painter! as OcrBoxPainter;
    expect(painter.hovered, isTrue);
    expect(painter.fill, AppColors.overlayPrimaria);
    expect(painter.border, AppColors.coral);
  });

  testWidgets('box Semantics is a selected button labeled with the text', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      await _openPage(
        tester,
        size: _phone,
        jmdictPath: jmdictPath,
        imagePath: _imagePath,
        cropId: 'sem',
      );
      expect(
        tester.getSemantics(find.byKey(PageOverlayKeys.box('sem'))),
        isSemantics(label: '猫を食べた。', isButton: true, isSelected: false),
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets('Tab marks the box selected for Semantics on 1280x800', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      await _openPage(
        tester,
        size: _desktop,
        jmdictPath: jmdictPath,
        imagePath: _imagePath,
        cropId: 'sem-tab',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.byKey(PageOverlayKeys.box('sem-tab'))),
        isSemantics(label: '猫を食べた。', isButton: true, isSelected: true),
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets('tap on letterboxed dest opens lookup; gutter does not', (
    tester,
  ) async {
    await _openPage(
      tester,
      size: _desktop,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'hit-box',
    );

    final destGlobal = tester.getRect(find.byKey(PageDetailKeys.image));
    expect(destGlobal.width / destGlobal.height, closeTo(200 / 300, 0.02));

    final visual = Rect.fromLTWH(
      destGlobal.left + 0.1 * destGlobal.width,
      destGlobal.top + 0.15 * destGlobal.height,
      0.4 * destGlobal.width,
      0.3 * destGlobal.height,
    );
    await tester.tapAt(visual.center);
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.lemma), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.lemma), findsNothing);
    expect(find.text(PageLabels.toquePalavra), findsOneWidget);

    final gutter = destGlobal.left > 24
        ? Offset(destGlobal.left - 12, destGlobal.center.dy)
        : Offset(destGlobal.center.dx, destGlobal.top - 12);
    expect(
      destGlobal.contains(gutter),
      isFalse,
      reason: 'gutter $gutter must sit outside dest $destGlobal',
    );
    await tester.tapAt(gutter);
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.lemma), findsNothing);
  });

  testWidgets('wide image sits above the command bar', (tester) async {
    await _openPage(
      tester,
      size: _desktop,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'bar-pad',
    );
    final image = tester.getRect(find.byKey(PageDetailKeys.image));
    final bar = tester.getRect(find.byKey(ShellKeys.commandBar));
    expect(image.bottom, lessThanOrEqualTo(bar.top + 0.5));
  });

  for (final size in [_phone, _desktop]) {
    testWidgets(
      'failed image path resolution falls back to usable text at $size',
      (tester) async {
        await _openPage(
          tester,
          size: size,
          jmdictPath: jmdictPath,
          imagePath: 'pages/old.png',
          cropId: 'failed-path',
          imageStore: _FailingImageStore(),
        );
        expect(find.byKey(PageDetailKeys.image), findsNothing);
        expect(_toggle(size.width >= 900), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('猫を食べた。'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(PageDetailKeys.ocrText));
        await tester.pumpAndSettle();
        expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);
      },
    );

    testWidgets('legacy PNG lost after reinstall keeps text at $size', (
      tester,
    ) async {
      debugPageImageUsePlaceholder = false;
      final current = Directory.systemTemp.createTempSync('page-reinstall-');
      addTearDown(() => current.deleteSync(recursive: true));
      await _openPage(
        tester,
        size: size,
        jmdictPath: jmdictPath,
        imagePath: '/old-ios-container/Documents/pages/book/lost.png',
        cropId: 'lost-png',
        imageStore: PageImageStore(documentsPath: current.path),
      );
      expect(File('${current.path}/pages/book/lost.png').existsSync(), isFalse);
      expect(find.byKey(PageDetailKeys.image), findsNothing);
      expect(_toggle(size.width >= 900), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('猫を食べた。'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('orphan image_path falls back to text cards', (tester) async {
    debugPageImageUsePlaceholder = false;
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: '/no-such-overlay.png',
      cropId: 'orphan',
    );
    expect(find.byKey(PageDetailKeys.image), findsNothing);
    expect(find.byKey(PageDetailKeys.overlayToggle), findsNothing);
    expect(find.byKey(PageDetailKeys.ocrText), findsOneWidget);
    expect(find.text('猫を食べた。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('X closes overlay lookup at 390x844', (tester) async {
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'close-x',
    );
    await tester.tap(find.byKey(PageOverlayKeys.box('close-x')));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);

    await tester.tap(find.byKey(LookupSheetKeys.close));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsNothing);
    expect(find.byType(PageDetailPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);
  });

  testWidgets('handle drag closes overlay lookup at 390x844', (tester) async {
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'close-handle',
    );
    await tester.tap(find.byKey(PageOverlayKeys.box('close-handle')));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);

    await tester.fling(
      find.byKey(LookupSheetKeys.handle),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsNothing);
    expect(find.byType(PageDetailPage), findsOneWidget);
  });

  testWidgets('PopScope back closes overlay lookup at 390x844', (tester) async {
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'close-back',
    );
    await tester.tap(find.byKey(PageOverlayKeys.box('close-back')));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsNothing);
    expect(find.byType(PageDetailPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);
  });

  testWidgets('Esc closes overlay lookup at 390x844', (tester) async {
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'close-esc',
    );
    await tester.tap(find.byKey(PageOverlayKeys.box('close-esc')));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsNothing);
    expect(find.byType(PageDetailPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);
  });

  testWidgets('AppBar back closes overlay lookup at 390x844', (tester) async {
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'close-appbar',
    );
    await tester.tap(find.byKey(PageOverlayKeys.box('close-appbar')));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);

    await tester.tap(find.byKey(PageDetailKeys.back));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsNothing);
    expect(find.byType(PageDetailPage), findsOneWidget);
    expect(find.byType(HomePage), findsNothing);

    await tester.tap(find.byKey(PageDetailKeys.back));
    await tester.pumpAndSettle();
    expect(find.byType(PageDetailPage), findsNothing);
    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('toggle overlay closes overlay lookup at 390x844', (
    tester,
  ) async {
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'close-toggle',
    );
    await tester.tap(find.byKey(PageOverlayKeys.box('close-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);

    await tester.tap(find.byKey(PageDetailKeys.overlayToggle));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsNothing);
    expect(find.byKey(PageDetailKeys.overlay), findsNothing);
    expect(find.byType(PageDetailPage), findsOneWidget);
  });

  testWidgets('B closes overlay lookup at 390x844', (tester) async {
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'close-b',
    );
    await tester.tap(find.byKey(PageOverlayKeys.box('close-b')));
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.pumpAndSettle();
    expect(find.byKey(LookupSheetKeys.sheet), findsNothing);
    expect(find.byKey(PageDetailKeys.overlay), findsNothing);
    expect(find.byType(PageDetailPage), findsOneWidget);
  });

  testWidgets(
    'dock toggle and lower box stay hittable with lookup open at 390x844',
    (tester) async {
      await _openPage(
        tester,
        size: _phone,
        jmdictPath: jmdictPath,
        imagePath: _imagePath,
        cropId: 'dock-top',
        extraCropId: 'dock-low',
        extraTop: 0.65,
        extraHeight: 0.28,
      );

      await tester.tap(find.byKey(PageOverlayKeys.box('dock-top')));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data, '猫');

      final sheet = tester.getRect(find.byKey(LookupSheetKeys.sheet));
      final toggle = tester.getRect(find.byKey(PageDetailKeys.overlayToggle));
      final edit = tester.getRect(find.byKey(PageDetailKeys.edit));
      final add = tester.getRect(find.byKey(PageDetailKeys.add));
      expect(toggle.overlaps(sheet), isFalse);
      expect(edit.overlaps(sheet), isFalse);
      expect(add.overlaps(sheet), isFalse);

      await tester.tap(find.byKey(PageOverlayKeys.box('dock-low')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(tester.widget<Text>(find.byKey(LookupSheetKeys.lemma)).data, '高い');

      await tester.tap(find.byKey(PageDetailKeys.overlayToggle));
      await tester.pumpAndSettle();
      expect(find.byKey(PageDetailKeys.overlay), findsNothing);
      expect(find.byKey(PageDetailKeys.overlayToggle), findsOneWidget);
      expect(find.byKey(LookupSheetKeys.sheet), findsNothing);
    },
  );

  testWidgets('overlay sheet height subtracts viewInsets at 390x844', (
    tester,
  ) async {
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'inset-sheet',
    );
    await tester.tap(find.byKey(PageOverlayKeys.box('inset-sheet')));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();

    final handleTop = tester.getTopLeft(find.byKey(LookupSheetKeys.handle)).dy;
    final sheetBottom = tester
        .getBottomLeft(find.byKey(LookupSheetKeys.sheet))
        .dy;
    expect(sheetBottom - handleTop, lessThanOrEqualTo((844 - 300) * 0.5 + 1));
    expect(
      tester.getSize(find.byKey(PageDetailKeys.image)).height,
      greaterThanOrEqualTo(150),
    );
    final close = tester.getSize(find.byKey(LookupSheetKeys.close));
    expect(close.width, greaterThanOrEqualTo(AppTargets.min));
    expect(close.height, greaterThanOrEqualTo(AppTargets.min));
  });

  testWidgets('reader.ocrOverlay persists across rebuilds', (tester) async {
    SharedPreferences.setMockInitialValues({'reader.ocrOverlay': false});
    await _openPage(
      tester,
      size: _phone,
      jmdictPath: jmdictPath,
      imagePath: _imagePath,
      cropId: 'pref',
    );
    expect(find.byKey(PageDetailKeys.overlay), findsNothing);
    expect(find.byKey(PageDetailKeys.image), findsOneWidget);
  });
}

Finder _toggle(bool wide) {
  return wide
      ? find.byKey(ShellKeys.command('ocr-overlay'))
      : find.byKey(PageDetailKeys.overlayToggle);
}

Future<void> _openPage(
  WidgetTester tester, {
  required Size size,
  required String jmdictPath,
  required String cropId,
  String? imagePath,
  PageImageStore? imageStore,
  String? extraCropId,
  double extraLeft = 0.55,
  double extraTop = 0.15,
  double extraWidth = 0.35,
  double extraHeight = 0.28,
  List<OcrBlockGeometry> blocks = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final db = AppDatabase(NativeDatabase.memory());
  addTearDown(db.close);
  const pageId = 'overlay-test';
  final now = DateTime.utc(2026, 4, 1);
  await db.pagesDao.insertPage(
    CapturedPagesCompanion.insert(
      id: pageId,
      sha256: 'sha',
      createdAt: now,
      imagePath: Value(imagePath),
    ),
  );
  await db.pagesDao.insertCrop(
    CapturedCropsCompanion.insert(
      id: cropId,
      pageId: pageId,
      ocrText: '猫を食べた。',
      engineId: 'test',
      left: 0.1,
      top: 0.15,
      width: 0.4,
      height: 0.3,
      createdAt: now,
      ocrBlocksJson: Value(OcrBlocksJson.encode(blocks)),
    ),
  );
  if (extraCropId != null) {
    await db.pagesDao.insertCrop(
      CapturedCropsCompanion.insert(
        id: extraCropId,
        pageId: pageId,
        ocrText: '高い',
        engineId: 'test',
        left: extraLeft,
        top: extraTop,
        width: extraWidth,
        height: extraHeight,
        createdAt: now.add(const Duration(seconds: 1)),
      ),
    );
  }

  await tester.pumpWidget(
    MangaJpApp(
      overrides: [
        appDatabaseProvider.overrideWith((ref) => db),
        if (imageStore != null)
          pageImageStoreProvider.overrideWith((ref) => imageStore),
        jmdictServiceProvider.overrideWith((ref) async {
          final service = JmdictService()..openFile(jmdictPath);
          ref.onDispose(service.close);
          return service;
        }),
      ],
    ),
  );
  await tester.pumpAndSettle();
  const PageDetailRoute(id: pageId).go(tester.element(find.byType(HomePage)));
  await tester.pumpAndSettle();
  expect(find.byType(PageDetailPage), findsOneWidget);
}

class _FailingImageStore extends PageImageStore {
  @override
  Future<String?> resolvePageImagePath(String? storedPath) async {
    throw MissingPlatformDirectoryException('Documents unavailable');
  }
}
