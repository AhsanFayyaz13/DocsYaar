import 'dart:io';

import 'package:docs_yaar/main.dart';
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  for (final name in [
    'Field-reports.docx',
    'Shipment-ledger.xlsx',
    'Depot-review.pptx',
  ]) {
    testWidgets('Navigate $name on a phone-sized screen', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = (await tester.runAsync(() async {
        final data = await File('../results/DocsYaar-Reading/$name')
            .readAsBytes();
        return openSample(name.split('.').last, data);
      }))!;
      addTearDown(c.dispose);
      var moved = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DocumentReader(c, onMoved: () => moved = true)),
        ),
      );
      await tester.pump();
      Future<void> jump(String tooltip, String number) async {
        await tester.tap(find.byTooltip(tooltip));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.enterText(find.byType(TextFormField), number);
        await tester.tap(find.text('Go'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
      }

      if (c is WordEditorController) {
        final paragraphs = c.document.paragraphs.toList();
        final reports = [
          for (final (index, p) in paragraphs.indexed)
            if (p.text.contains('field report')) index,
        ];
        final positions = [
          for (final index in reports)
            c.documentLaidOut.pages.indexWhere(
              (page) => page.lines.any((line) => line.paragraphIndex == index),
            ),
        ];
        // The generated source and Word-reference.pdf have one report per page.
        expect(reports.length, 30);
        expect(positions, List.generate(30, (i) => i));
        expect(c.documentLaidOut.pages.length, 30);
        await tester.runAsync(() async {
          final source = await File('../results/DocsYaar-Reading/$name')
              .readAsBytes();
          expect(await saveSample(c), orderedEquals(source));
          final edited =
              await openSample('docx', source) as WordEditorController;
          addTearDown(edited.dispose);
          edited.document.sections.last.blocks.add(
            WmlParagraph(inlines: [WmlRun(text: 'Reviewed')]),
          );
          final copy = await openSample(
            'docx',
            await saveSample(edited),
          ) as WordEditorController;
          addTearDown(copy.dispose);
          expect(copy.document.paragraphs.last.text, 'Reviewed');
          expect(copy.documentLaidOut.pages.length, 30);
        });
        debugPrint('Word pages ${c.documentLaidOut.pages.length}');
        final count = c.documentLaidOut.pages.length;
        final scale = c.viewport.scale;
        await jump('Go to page', '$count');
        expect(find.text('$count / $count'), findsOneWidget);
        expect(c.viewport.scale, scale);
        expect(c.viewport.origin.dy, greaterThan(740));
        await tester.tap(find.byTooltip('Previous'));
        await tester.pump();
        expect(find.text('${count - 1} / $count'), findsOneWidget);
        await jump('Go to page', '1');
        expect(c.viewport.origin.dy, 0);
        c.viewport.setScale(.4);
        c.refresh();
        await tester.pump();
        await jump('Go to page', '$count');
        expect(find.text('$count / $count'), findsOneWidget);
        expect(c.viewport.scale, closeTo(.4, .001));
        await jump('Go to page', '1');
        c.viewport.setScale(scale);
        c.refresh();
        await tester.pump();
        expect(moved, isTrue);
        moved = false;
      }
      if (c is SlideEditorController) {
        expect(c.presentation.slides.length, 30);
        await tester.tap(find.byTooltip('Next'));
        await tester.pump();
        expect(c.activeSlideIndex, 1);
        await jump('Go to slide', '۳۰');
        expect(c.activeSlideIndex, 29);
        expect(find.text('30 / 30'), findsOneWidget);
      } else {
        await tester.timedDragFrom(
          const Offset(270, 500),
          const Offset(-140, -260),
          const Duration(milliseconds: 350),
        );
        await tester.pump();
        expect(c.viewport.origin.dx, greaterThan(80));
        expect(c.viewport.origin.dy, greaterThan(180));
        if (c is SheetEditorController) {
          expect(c.workbook.sheets.length, 3);
          await tester.tap(find.byTooltip('Next'));
          await tester.pump();
          expect(c.sheet.name, 'Returns');
        }
      }
      expect(moved, isTrue);
      expect(c.commands.canUndo, isFalse);
      await tester.pumpWidget(const SizedBox());
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
