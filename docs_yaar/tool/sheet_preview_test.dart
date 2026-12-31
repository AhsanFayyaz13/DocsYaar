import 'dart:convert';
import 'dart:io';

import 'package:docs_yaar/main.dart';
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

import '../test/office_colors_test.dart' show verifyPaint;

void main() {
  test('Unresolved chart reference uses saved points and refuses unverified changes', () async {
    final original = ZipReader.fromBytes(
      File('../results/sheet-preview.xlsx').readAsBytesSync(),
    );
    final writer = ZipWriter();
    for (final part in original.fileNames) {
      final bytes = original.read(part);
      writer.addFile(
        part,
        part == 'xl/charts/chart1.xml'
            ? utf8.encode(
                utf8
                    .decode(bytes)
                    .replaceFirst(r'Results!$B$2:$B$5', r'Missing!$B$2:$B$5'),
              )
            : bytes,
      );
    }
    final input = writer.close();
    final book = await openSample('xlsx', input) as PreviewBook;
    addTearDown(book.dispose);
    final snapshot = book.charts.single.points(book.workbook);
    expect(snapshot.cached, isTrue);
    expect(snapshot.bars[1], ('South', 31));
    expect(await saveSample(book), orderedEquals(input));
    book.sheet.cellA1('B3').value = 92;
    book.recalculateWorkbook();
    // If Quds also leaves the unlinked chart unchanged, preserving it is safe.
    try {
      final output = ZipReader.fromBytes(await saveSample(book));
      expect(
        output.read('xl/charts/chart1.xml'),
        orderedEquals(ZipReader.fromBytes(input).read('xl/charts/chart1.xml')),
      );
    } on UnsupportedError catch (e) {
      expect(e.message, contains('chart'));
    }
  });
  testWidgets(
    'Classic preview shows conditional colors and saved chart values without editing',
    (tester) async {
      final input = File('../results/sheet-preview.xlsx').readAsBytesSync();
      final c = await tester.runAsync(
        () => openSample('xlsx', input),
      ) as SheetEditorController;
      addTearDown(c.dispose);
      c.setMode(OfficeInteractionMode.viewing);
      expect(c.sheet.cellA1('B3').fillRgb, 'FECACA');
      expect(c.sheet.cellA1('B3').fontRgb, '991B1B');
      expect(c.sheet.cellA1('B3').fontBold, isTrue);
      expect(c.sheet.cellA1('B2').fillRgb, 'BBF7D0');
      expect(c.sheet.cellA1('B4').fillRgb, 'FDE68A');
      expect(c.sheet.cellA1('B6').fillRgb, 'BBF7D0');
      expect(c.sheet.cellA1('C3').fillRgb, 'FECACA');
      expect(c.sheet.cellA1('C2').fillRgb, isEmpty);
      expect(c.workbook.sheets.first.cellA1('B3').fillRgb, isEmpty);
      await verifyPaint(tester, c, 0xfecaca);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DocumentReader(c, onMoved: () {})),
        ),
      );
      await tester.pump();
      await tester.tap(find.byTooltip('Chart data'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Regional scores'), findsOneWidget);
      expect(find.text('North'), findsOneWidget);
      expect(find.text('85'), findsOneWidget);
      expect(find.text('-10'), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.byTooltip('Next'));
      await tester.pump();
      expect(c.sheet.cellA1('B3').fillRgb, isEmpty);
      await tester.tap(find.byTooltip('Previous'));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      expect(c.commands.canUndo, isFalse);
      await tester.runAsync(() async {
        expect(await saveSample(c), orderedEquals(input));
        c.setMode(OfficeInteractionMode.editing);
        expect(c.sheet.cellA1('B3').fillRgb, isEmpty);
        c.sheet.cellA1('B3').value = 92;
        c.recalculateWorkbook();
        c.setMode(OfficeInteractionMode.viewing);
        expect(c.sheet.cellA1('B3').fillRgb, 'BBF7D0');
        expect(c.sheet.cellA1('B6').fillRgb, isEmpty);
        final points = (c as PreviewBook).charts.single.points(c.workbook);
        expect(points.cached, isFalse);
        expect(points.bars[1], ('South', 92));
        final edited = await saveSample(c);
        await File('../results/sheet-preview-edited.xlsx').writeAsBytes(edited);
        final saved = ZipReader.fromBytes(edited);
        final chart = utf8.decode(saved.read('xl/charts/chart1.xml'));
        expect(chart, contains(r'Results!$B$2:$B$5'));
        expect(chart, contains('<c:v>92.0</c:v>'));
        for (final part in ['xl/styles.xml', 'xl/drawings/drawing1.xml']) {
          expect(
            saved.read(part),
            orderedEquals(ZipReader.fromBytes(input).read(part)),
          );
        }
        final copy = await openSample('xlsx', edited) as SheetEditorController;
        addTearDown(copy.dispose);
        copy.setMode(OfficeInteractionMode.viewing);
        expect(copy.sheet.cellA1('B3').fillRgb, 'BBF7D0');
        expect(copy.sheet.cellA1('B6').value, 227);
      });
    },
  );
}
