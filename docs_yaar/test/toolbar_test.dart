import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:docs_yaar/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  for (final ext in ['docx', 'xlsx', 'pptx']) {
    testWidgets('Mobile editing and recovery for $ext', (tester) async {
      final root = Directory.systemTemp.createTempSync('a2-');
      addTearDown(() => root.deleteSync(recursive: true));
      const channel = MethodChannel('docsyaar/storage');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => call.method == 'draftDirectory' ? root.path : null,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const render = bool.fromEnvironment('PREVIEW');
      if (render) {
        await tester.runAsync(() async {
          await OfficeHostFonts.ensureRegistered();
          final nastaliq = FontLoader('Nastaliq')
            ..addFont(
              Future.value(
                ByteData.sublistView(
                  File('fonts/NotoNastaliqUrdu.ttf').readAsBytesSync(),
                ),
              ),
            );
          await nastaliq.load();
          final pdfFont = FontLoader('Liberation Sans')
            ..addFont(
              rootBundle.load(
                'packages/quds_office_editor/fonts/LiberationSans-Regular.ttf',
              ),
            );
          await pdfFont.load();
          const dir = 'D:/Flutter/bin/cache/artifacts/material_fonts';
          for (final family in ['Roboto', 'MaterialIcons']) {
            final loader = FontLoader(family);
            for (final name
                in family == 'Roboto'
                    ? [
                        'roboto-regular.ttf',
                        'roboto-medium.ttf',
                        'roboto-bold.ttf',
                      ]
                    : ['materialicons-regular.otf']) {
              loader.addFont(
                Future.value(
                  ByteData.sublistView(File('$dir/$name').readAsBytesSync()),
                ),
              );
            }
            await loader.load();
          }
        });
      }
      Future<void> capture(String mode) async {
        if (!render) return;
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('preview')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory('../results').createSync(recursive: true);
          File('../results/docsyaar-$mode.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      await tester.pumpWidget(
        RepaintBoundary(
          key: const Key('preview'),
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            home: SampleEditor(ext),
          ),
        ),
      );
      Future<void> wait(Finder target) async {
        for (var i = 0; i < 100; i++) {
          await tester.pump(const Duration(milliseconds: 60));
          if (target.evaluate().isNotEmpty) return;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
        }
        fail(
          'Missing $target: ${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data)}',
        );
      }

      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.pump();
        await tester.tap(f);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));
      }

      await wait(find.text('Edit'));
      await tap(find.text('Edit'));
      await tap(find.text('Allow rebuilt drafts'));
      await wait(find.byType(EditorToolbar));
      await capture('a2-$ext');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pump();
      expect(
        tester.getBottomLeft(find.byType(EditorToolbar)).dy,
        lessThanOrEqualTo(440),
      );
      tester.view.resetViewInsets();
      await tester.pump();
      OfficeController current() =>
          tester.widget<EditorToolbar>(find.byType(EditorToolbar)).c;
      final c = current();
      if (c is WordEditorController) {
        c.selectWordAtCaret();
        await tap(find.byTooltip('Italic'));
        expect(c.commands.canUndo, isTrue);
        await tap(find.byTooltip('Insert table'));
        await tap(find.text('2 × 2'));
        expect(
          c.document.sections.first.blocks.whereType<WmlTable>().length,
          2,
        );
      } else if (c is SheetEditorController) {
        await tap(find.text('Notes'));
        expect(c.activeSheetIndex, 1);
        await tap(find.text(c.workbook.sheets.first.name));
        c.selection.selectCell(SmlCellRef.parse('B3'));
        c.refresh();
        await tester.pump();
        await tap(find.byTooltip('Edit cell'));
        await tester.enterText(find.byType(TextField), '=10+10');
        await tap(find.text('Apply'));
        expect(c.sheet.cellA1('B3').value, 20);
        expect(c.sheet.cellA1('D3').value, 62);
        await tap(find.byTooltip('Number format'));
        await tap(find.text('0.00'));
      } else if (c is SlideEditorController) {
        await tap(find.byTooltip('Present'));
        expect(c.isPresenting, isTrue);
        await tap(find.byTooltip('End show'));
        expect(c.isPresenting, isFalse);
        await tap(find.byTooltip('Duplicate slide'));
        expect(c.activeSlideIndex, 1);
        await tap(find.byTooltip('Speaker notes'));
        await tester.enterText(find.byType(TextField), 'Talk about churn');
        await tap(find.text('Apply'));
        expect(c.slide.notes, 'Talk about churn');
        await tap(find.byTooltip('Move earlier'));
        expect(c.activeSlideIndex, 0);
      }
      await tap(find.byTooltip('File actions'));
      await tap(find.text('Save draft & reopen'));
      await wait(find.text('Draft reopened'));
      final next = current();
      if (next is WordEditorController) {
        expect(
          next.document.sections.first.blocks.whereType<WmlTable>().length,
          2,
        );
      } else if (next is SheetEditorController) {
        expect(next.sheet.cellA1('B3').formula, contains('10+10'));
        expect(next.sheet.cellA1('D3').value, 62);
      } else if (next is SlideEditorController) {
        expect(next.slide.notes, contains('Talk about churn'));
      }
      final data = root
          .listSync()
          .whereType<File>()
          .firstWhere((f) => f.path.endsWith('.draft'))
          .readAsBytesSync()
          .sublist(32);
      // Check the Office package itself. Quds can reopen a presentation
      // even when PowerPoint rejects missing master/layout relationships.
      final zip = ZipReader.fromBytes(data);
      XmlElement part(String name) =>
          XmlDocument.parse(utf8.decode(zip.read(name))).root!;
      if (ext == 'xlsx') {
        final styles = part('xl/styles.xml')
            .firstChild('cellXfs')!
            .childrenNamed('xf');
        final rows = part('xl/worksheets/sheet1.xml')
            .firstChild('sheetData')!
            .childrenNamed('row');
        final cells = {
          for (final r in rows)
            for (final cell in r.childrenNamed('c'))
              cell.getAttribute('r'): cell,
        };
        String? format(String cell) =>
            styles[int.parse(cells[cell]!.getAttribute('s') ?? '0')]
                .getAttribute('numFmtId');
        expect(format('B3'), '2');
        expect(format('B4'), '0');
        expect(format('D6'), '2');
      } else if (ext == 'pptx') {
        final pres = part('ppt/presentation.xml');
        expect(pres.firstChild('sldMasterIdLst'), isNotNull);
        expect(pres.firstChild('notesSz'), isNotNull);
        expect(
          pres.firstChild('sldIdLst')!.childrenNamed('sldId'),
          hasLength(3),
        );
        for (final (index, layout) in [1, 1, 2].indexed) {
          final rels = part('ppt/slides/_rels/slide${index + 1}.xml.rels');
          expect(
            rels.childElements.map((r) => r.getAttribute('Target')),
            contains('../slideLayouts/slideLayout$layout.xml'),
          );
        }
        final back = part('ppt/notesSlides/_rels/notesSlide1.xml.rels');
        expect(
          back.childElements.map((r) => r.getAttribute('Target')),
          contains('../slides/slide1.xml'),
        );
      }
      if (render) {
        Directory('build/a2').createSync(recursive: true);
        File('build/a2/check.$ext').writeAsBytesSync(data);
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
