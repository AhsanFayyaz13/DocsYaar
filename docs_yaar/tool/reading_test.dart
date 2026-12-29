import 'dart:io';

import 'package:docs_yaar/main.dart';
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
      if (c is WordEditorController) {
        expect(c.documentLaidOut.pages.length, greaterThan(1));
        debugPrint('Word pages ${c.documentLaidOut.pages.length}');
      }
      if (c is SlideEditorController) {
        expect(c.presentation.slides.length, 30);
        await tester.tap(find.byTooltip('Next'));
        await tester.pump();
        expect(c.activeSlideIndex, 1);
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
