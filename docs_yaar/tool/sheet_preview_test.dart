import 'dart:convert';
import 'dart:io';

import 'package:docs_yaar/main.dart';
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

import '../test/office_colors_test.dart' show verifyPaint;

void main() {
  for (final kind in ['lineChart', 'pieChart', 'doughnutChart']) {
    testWidgets('$kind shows point values without editing the sheet', (
      tester,
    ) async {
      final bytes = File('../results/sheet-preview.xlsx').readAsBytesSync();
      final book =
          await tester.runAsync(() => openSample('xlsx', bytes)) as PreviewBook;
      addTearDown(book.dispose);
      final source = ZipReader.fromBytes(bytes);
      final out = ZipWriter();
      for (final path in source.fileNames) {
        final raw = source.read(path);
        out.addFile(
          path,
          path == 'xl/charts/chart1.xml'
              ? utf8.encode(
                  utf8.decode(raw).replaceAll('c:barChart', 'c:$kind'),
                )
              : raw,
        );
      }
      final preview = out.close();
      await tester.runAsync(() => book.preparePreview(preview));
      expect(book.charts.single.kind, kind);
      book.setMode(OfficeInteractionMode.viewing);
      // Pie series require positive magnitudes. Negative values stay list-only.
      if (kind != 'lineChart') {
        book.workbook.sheets.first.cellA1('B5').value = 10;
      }
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SheetTabs(book, onMoved: () {})),
        ),
      );
      await tester.tap(find.byTooltip('Chart data'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Show graph'));
      await tester.pumpAndSettle();
      expect(find.textContaining('North'), findsOneWidget);
      expect(
        find.textContaining('45.7%'),
        kind == 'lineChart' ? findsNothing : findsOneWidget,
      );
      await tester.tap(find.byTooltip('Next').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('South'), findsOneWidget);
      if (kind != 'lineChart') {
        expect(find.textContaining('16.7%'), findsOneWidget);
      }
      final graph = find.byKey(const ValueKey('series-plot'));
      if (kind == 'doughnutChart') {
        await tester.tapAt(tester.getCenter(graph) + const Offset(3, 0));
        await tester.pumpAndSettle();
        expect(find.textContaining('South'), findsOneWidget);
      } else if (kind == 'lineChart') {
        final rect = tester.getRect(graph);
        await tester.dragFrom(
          rect.centerLeft + const Offset(5, 0),
          Offset(rect.width - 10, 0),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('West'), findsOneWidget);
      }
      expect(book.commands.canUndo, isFalse);
      await tester.pumpWidget(const SizedBox());
    });
  }

  test(
    'Excel references use the original cells and shift relative rows',
    () async {
      final input = ZipReader.fromBytes(
        File('../results/sheet-preview.xlsx').readAsBytesSync(),
      );
      final out = ZipWriter();
      for (final path in input.fileNames) {
        final data = input.read(path);
        if (path == 'xl/worksheets/sheet1.xml') {
          out.addFile(
            path,
            utf8.encode(
              utf8
                  .decode(data)
                  .replaceFirst(
                    '<conditionalFormatting ',
                    '<conditionalFormatting sqref="A2:A5">'
                        '<cfRule type="expression" dxfId="0" priority="1">'
                        r'<formula>$B2&lt;50</formula></cfRule></conditionalFormatting>'
                        '<conditionalFormatting ',
                  ),
            ),
          );
        } else {
          out.addFile(path, data);
        }
      }
      final original = out.close();
      final book = await openSample('xlsx', original) as PreviewBook;
      addTearDown(book.dispose);
      book.setMode(OfficeInteractionMode.viewing);
      expect(book.sheet.cellA1('A2').fillRgb, isNot('FECACA'));
      expect(book.sheet.cellA1('A3').fillRgb, 'FECACA');
      expect(book.sheet.cellA1('A4').fillRgb, isNot('FECACA'));
      expect(book.sheet.cellA1('A5').fillRgb, 'FECACA');
      expect(await saveSample(book), orderedEquals(original));
    },
  );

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
      await tester.tap(find.byTooltip('Show graph'));
      await tester.pumpAndSettle();
      expect(find.textContaining('North'), findsOneWidget);
      await tester.tap(find.byTooltip('Next').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('South'), findsOneWidget);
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
