import 'dart:convert';
import 'dart:io';

import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  test(
    'Mixed shared and inline rich text keeps old indices and Urdu runs',
    () async {
      final base = (await viewerWorkbook(
        File('assets/marks.xlsx').readAsBytesSync(),
      ))!;
      final zip = ZipReader.fromBytes(base);
      const sheet = 'xl/worksheets/sheet1.xml';
      const strings = 'xl/sharedStrings.xml';
      final previous = XmlDocument.parse(utf8.decode(zip.read(strings))).root!
          .childrenNamed('si')
          .length;
      final writer = ZipWriter();
      for (final path in zip.fileNames) {
        if (path != sheet) {
          writer.addFile(path, zip.read(path));
          continue;
        }
        final xml = utf8
            .decode(zip.read(path))
            .replaceFirst(
              '</sheetData>',
              '<row r="22"><c r="A22" t="inlineStr"><is><r><rPr><b/></rPr><t>اردو</t></r><r><t>🙂</t></r></is></c></row></sheetData>',
            );
        writer.addFile(path, utf8.encode(xml));
      }
      final result = ZipReader.fromBytes(
        (await viewerWorkbook(writer.close()))!,
      );
      final rows = XmlDocument.parse(utf8.decode(result.read(sheet))).root!
          .firstChild('sheetData')!
          .childrenNamed('row');
      expect(rows.first.firstChild('c')!.firstChild('v')!.text, '0');
      expect(rows.last.firstChild('c')!.firstChild('v')!.text, '$previous');
      final runs = XmlDocument.parse(utf8.decode(result.read(strings))).root!
          .childrenNamed('si')
          .last
          .childrenNamed('r');
      expect(runs.map((r) => r.firstChild('t')!.text), ['اردو', '🙂']);
      expect(runs.first.firstChild('rPr')!.firstChild('b'), isNotNull);
    },
  );

  test(
    'Stage adjacent inline headings without changing source data or formulas',
    () async {
      final input = File('assets/marks.xlsx').readAsBytesSync();
      final original = ZipReader.fromBytes(input);
      const path = 'xl/worksheets/sheet1.xml';
      final result = (await viewerWorkbook(input))!;
      final copy = ZipReader.fromBytes(result);
      final sheet = XmlDocument.parse(utf8.decode(copy.read(path)));
      final rows = sheet.root!.firstChild('sheetData')!.childrenNamed('row');
      final table = XmlDocument.parse(
        utf8.decode(copy.read('xl/sharedStrings.xml')),
      ).root!.childrenNamed('si');
      expect(
        rows.first
            .childrenNamed('c')
            .map((c) => table[int.parse(c.firstChild('v')!.text)].text),
        ['Student', 'Quiz', 'Exam', 'Total'],
      );
      expect(
        rows[1].childrenNamed('c').last.firstChild('f')!.text,
        'SUM(B2:C2)',
      );
      expect(utf8.decode(original.read(path)), contains('inlineStr'));
      expect(
        copy.read('xl/styles.xml'),
        orderedEquals(original.read('xl/styles.xml')),
      );
      expect(await viewerWorkbook(result), orderedEquals(result));
      await File('../results/marks-staged.xlsx').writeAsBytes(result);
    },
  );
}
