import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:docs_yaar/main.dart';
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

import 'office_colors_test.dart' show verifyPaint;

Uint8List fixture(String rules, {bool styles = false}) {
  final source = ZipReader.fromBytes(
    File('assets/marks.xlsx').readAsBytesSync(),
  );
  final out = ZipWriter();
  for (final path in source.fileNames) {
    var data = source.read(path);
    if (path == 'xl/worksheets/sheet1.xml') {
      var xml = utf8.decode(data);
      for (final (i, value) in [-20, 0, 20, 60, 60].indexed) {
        xml = xml.replaceFirst(
          '<c r="B${i + 2}" t="n"><v>0</v>',
          '<c r="B${i + 2}" t="n"><v>$value</v>',
        );
      }
      data = utf8.encode(
        xml.replaceFirst('</sheetData>', '</sheetData>$rules'),
      );
    }
    if (styles && path == 'xl/styles.xml') {
      data = utf8.encode(
        utf8
            .decode(data)
            .replaceFirst(
              '<colors>',
              '<dxfs count="2"><dxf><font><b/></font></dxf><dxf><font><color rgb="FFCC0000"/></font></dxf></dxfs><colors>',
            ),
      );
    }
    out.addFile(path, data);
  }
  return out.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const visuals =
      '<conditionalFormatting sqref="B2:B6">'
      '<cfRule type="dataBar" priority="1"><dataBar minLength="0" maxLength="100" showValue="0">'
      '<cfvo type="min"/><cfvo type="max"/><color rgb="FF3366CC"/></dataBar></cfRule>'
      '<cfRule type="iconSet" priority="2"><iconSet iconSet="3Arrows" reverse="1">'
      '<cfvo type="percent" val="0"/><cfvo type="num" val="0"/>'
      '<cfvo type="num" val="20" gte="0"/></iconSet></cfRule></conditionalFormatting>';

  testWidgets('Classic reader paints bars and arrows in both themes', (
    tester,
  ) async {
    final input = fixture(visuals);
    final book =
        await tester.runAsync(() => openSample('xlsx', input)) as PreviewBook;
    addTearDown(book.dispose);
    await verifyPaint(tester, book, 0x3366cc);
    await verifyPaint(tester, book, 0x16834b);
    await verifyPaint(tester, book, 0xc83232);
  });

  test('Signed bars, strict reversed arrows and hidden labels never change stored values', () async {
    final input = fixture(visuals);
    final book = await openSample('xlsx', input) as PreviewBook;
    addTearDown(book.dispose);
    book.setMode(OfficeInteractionMode.viewing);
    IndicatorCell cell(String ref) => book.sheet.cellA1(ref) as IndicatorCell;
    expect(book.hasIndicators, isTrue);
    expect(cell('B2').bar!.start, closeTo(.25, 1e-9));
    expect(cell('B2').bar!.end, 0);
    expect(cell('B3').bar!.end, cell('B3').bar!.start);
    expect(cell('B4').bar!.end, closeTo(.5, 1e-9));
    expect(cell('B5').bar!.end, 1);
    expect(cell('B2').icon!.level, 2);
    expect(cell('B3').icon!.level, 1);
    expect(cell('B4').icon!.level, 1);
    expect(cell('B5').icon!.level, 0);
    expect(book.cellDisplayText(cell('B4')), isEmpty);
    expect(cell('B4').value, 20);
    expect(await saveSample(book), orderedEquals(input));
    book.setMode(OfficeInteractionMode.editing);
    expect(book.hasIndicators, isFalse);
    expect(book.sheet.cellA1('B4'), isNot(isA<IndicatorCell>()));
    book.sheet.cellA1('B4').value = 100;
    book.recalculateWorkbook();
    book.setMode(OfficeInteractionMode.viewing);
    expect(cell('B4').bar!.end, 1);
    expect(cell('B4').icon!.level, 0);
  });

  test('Traffic lights follow percent boundaries and stopIfTrue', () async {
    final input = fixture(
      '<conditionalFormatting sqref="B2:B6">'
      '<cfRule type="cellIs" operator="lessThan" priority="1" dxfId="0" stopIfTrue="1"><formula>0</formula></cfRule>'
      '<cfRule type="iconSet" priority="2"><iconSet>'
      '<cfvo type="percent" val="0"/><cfvo type="percent" val="50"/><cfvo type="percent" val="75"/>'
      '</iconSet></cfRule></conditionalFormatting>',
      styles: true,
    );
    final book = await openSample('xlsx', input) as PreviewBook;
    addTearDown(book.dispose);
    book.setMode(OfficeInteractionMode.viewing);
    IndicatorCell cell(String ref) => book.sheet.cellA1(ref) as IndicatorCell;
    expect(cell('B2').icon, isNull);
    expect(cell('B3').icon!.level, 0);
    expect(cell('B4').icon!.level, 1);
    expect(cell('B5').icon!.level, 2);
    expect(cell('B5').icon!.arrows, isFalse);
    expect(book.cellDisplayText(cell('B4')), isNotEmpty);
  });

  test(
    'Unsupported icons and invalid bar thresholds leave labels alone',
    () async {
      final book = await openSample(
        'xlsx',
        fixture(
          visuals
              .replaceFirst('3Arrows', '5Rating')
              .replaceFirst('type="min"', 'type="formula" val="A1"'),
        ),
      ) as PreviewBook;
      addTearDown(book.dispose);
      book.setMode(OfficeInteractionMode.viewing);
      expect(book.hasIndicators, isFalse);
      expect(book.cellDisplayText(book.sheet.cellA1('B4')), isNotEmpty);
    },
  );

  test('Bars track grid coordinates after zoom and scrolling', () async {
    final book = await openSample('xlsx', fixture(visuals)) as PreviewBook;
    addTearDown(book.dispose);
    book.setMode(OfficeInteractionMode.viewing);
    for (final scale in [1.0, 1.5]) {
      book.viewport.setScale(scale);
      book.viewport.origin = scale == 1
          ? ui.Offset.zero
          : const ui.Offset(24, 10);
      final recorder = ui.PictureRecorder();
      SheetIndicators(book).paint(ui.Canvas(recorder), const ui.Size(800, 480));
      final picture = recorder.endRecording();
      final image = await picture.toImage(800, 480);
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      image.dispose();
      picture.dispose();
      final s = book.sheet;
      final x =
          ((book.config.showGridHeaders ? 28 : 0) +
                  (s.columnLeft(1) + s.columnWidth(1) * .8) *
                      book.viewport.scale -
                  book.viewport.origin.dx)
              .round();
      final y =
          ((book.config.showGridHeaders ? 20 : 0) +
                  (book.config.showFormulaBar ? 28 : 0) +
                  (s.rowTop(4) + s.rowHeightAt(4) * .5) * book.viewport.scale -
                  book.viewport.origin.dy)
              .round();
      expect(bytes.getUint32(4 * (y * 800 + x)), 0x3366ccff);
      expect(
        bytes.getUint32(
          4 *
              (y * 800 +
                  x -
                  (s.columnWidth(1) * .7 * book.viewport.scale).round()),
        ),
        0,
      );
    }
  });

  test('Two colors without dxfs: sparse column, negative, midpoint, recalculate and identical save', () async {
    final input = fixture(
      '<conditionalFormatting sqref="B1:B1048576"><cfRule type="colorScale" priority="1"><colorScale>'
      '<cfvo type="min"/><cfvo type="max"/><color rgb="FF000000"/><color rgb="FFFFFFFF"/>'
      '</colorScale></cfRule></conditionalFormatting>',
    );
    final book = await openSample('xlsx', input) as PreviewBook;
    addTearDown(book.dispose);
    book.setMode(OfficeInteractionMode.viewing);
    String fill(String ref) => book.sheet.cellA1(ref).fillRgb;
    expect(fill('B2'), '000000');
    expect(fill('B3'), '404040');
    expect(book.sheet.cellA1('B2').fontRgb, 'FFFFFF');
    expect(book.sheet.cellA1('B6').fontRgb, '000000');
    expect(fill('B4'), '808080');
    expect(fill('B6'), 'FFFFFF');
    expect(book.sheet.cellA1('B50000').value, isNull);
    expect(await saveSample(book), orderedEquals(input));
    book.setMode(OfficeInteractionMode.editing);
    expect(fill('B4'), isEmpty);
    book.sheet.cellA1('B2').value = 0;
    book.recalculateWorkbook();
    book.setMode(OfficeInteractionMode.viewing);
    expect(fill('B4'), '555555');
    expect(book.workbook.sheets.first.cellA1('B4').fillRgb, isEmpty);
  });
  test('Three colors with percentile center, rank ties, bottom percent and below average', () async {
    final input = fixture(
      '<conditionalFormatting sqref="B2:B6">'
      '<cfRule type="colorScale" priority="4"><colorScale>'
      '<cfvo type="min"/><cfvo type="percentile" val="50"/><cfvo type="max"/>'
      '<color rgb="FFFF0000"/><color rgb="FFFFFF00"/><color rgb="FF00FF00"/>'
      '</colorScale></cfRule>'
      '<cfRule type="top10" priority="1" rank="1" dxfId="0"/>'
      '<cfRule type="top10" priority="2" bottom="1" percent="1" rank="20" dxfId="0"/>'
      '<cfRule type="aboveAverage" priority="3" aboveAverage="0" dxfId="1"/>'
      '</conditionalFormatting>',
      styles: true,
    );
    final book = await openSample('xlsx', input) as PreviewBook;
    addTearDown(book.dispose);
    book.setMode(OfficeInteractionMode.viewing);
    final cell = book.sheet.cellA1;
    expect(cell('B2').fillRgb, 'FF0000');
    expect(cell('B3').fillRgb, 'FF8000');
    expect(cell('B4').fillRgb, 'FFFF00');
    expect(cell('B5').fillRgb, '00FF00');
    expect(cell('B5').fontBold, isTrue);
    expect(cell('B6').fontBold, isTrue);
    expect(cell('B2').fontBold, isTrue);
    expect(cell('B3').fontBold, isFalse);
    expect(cell('B4').fontRgb, 'CC0000');
    expect(cell('B5').fontRgb, isNot('CC0000'));
    expect(await saveSample(book), orderedEquals(input));
  });
}
