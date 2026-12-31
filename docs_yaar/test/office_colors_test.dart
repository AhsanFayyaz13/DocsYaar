import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:docs_yaar/design.dart';

import 'package:docs_yaar/main.dart';
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

Uint8List fixture(String type, Map<String, String Function(String)> changes) {
  final zip = ZipReader.fromBytes(
    File('assets/sample.$type').readAsBytesSync(),
  );
  final writer = ZipWriter();
  for (final path in zip.fileNames) {
    final data = zip.read(path);
    final change = changes[path];
    writer.addFile(
      path,
      change == null ? data : utf8.encode(change(utf8.decode(data))),
    );
  }
  return writer.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'Word theme run overrides stale RGB, while explicit run color survives',
    (tester) async {
      final original = fixture('docx', {
        'word/document.xml': (xml) => xml.replaceFirst(
          '<w:body>',
          '<w:body><w:p>'
              '<w:r><w:rPr><w:color w:val="FFFF00" w:themeColor="accent1" w:themeTint="99"/></w:rPr><w:t>Tint</w:t></w:r>'
              '<w:r><w:rPr><w:color w:val="F01234"/></w:rPr><w:t>Direct</w:t></w:r>'
              '<w:r><w:rPr><w:rStyle w:val="Important"/></w:rPr><w:t>Styled</w:t></w:r>'
              '<w:r><w:rPr><w:rStyle w:val="Important"/><w:b w:val="0"/><w:color w:val="00BB11"/></w:rPr><w:t>Override</w:t></w:r></w:p>',
        ),
        'word/styles.xml': (xml) => xml.replaceFirst(
          '</w:styles>',
          '<w:style w:type="character" w:styleId="BaseText"><w:rPr><w:b/><w:color w:themeColor="accent2" w:val="FF0000"/></w:rPr></w:style>'
              '<w:style w:type="character" w:styleId="Important"><w:basedOn w:val="BaseText"/><w:rPr><w:i/></w:rPr></w:style></w:styles>',
        ),
      });
      final c = await tester.runAsync(
        () => openSample('docx', original),
      ) as WordEditorController;
      addTearDown(c.dispose);
      final runs = c.document.paragraphs.first.inlines
          .whereType<WmlRun>()
          .map((r) => r.properties)
          .toList();
      expect(runs.first.color, '95B3D7');
      expect(runs[1].color, 'F01234');
      expect(runs[2].color, 'C0504D');
      expect(runs[2].italic, isTrue);
      expect(runs[2].bold, isTrue);
      expect(runs[3].bold, isFalse);
      expect(runs[3].color, '00BB11');
      await verifyPaint(tester, c, 0x95b3d7);
      await tester.runAsync(() async {
        expect(await saveSample(c), orderedEquals(original));
        c.document.sections.last.blocks.add(
          WmlParagraph(inlines: [WmlRun(text: 'Reviewed')]),
        );
        final edited = await saveSample(c);
        final copy = await openSample('docx', edited) as WordEditorController;
        addTearDown(copy.dispose);
        expect(copy.document.paragraphs.last.text, 'Reviewed');
        expect(
          copy.document.paragraphs.first.inlines
              .whereType<WmlRun>()
              .first
              .properties
              .color,
          '95B3D7',
        );
        expect(
          utf8.decode(ZipReader.fromBytes(edited).read('word/document.xml')),
          contains('w:themeTint="99"'),
        );
      });
    },
  );
  testWidgets(
    'Spreadsheet tint adjusts lightness for cell fills and font colors',
    (tester) async {
      final original = fixture('xlsx', {
        'xl/styles.xml': (xml) => xml
            .replaceFirst('rgb="002E75B6"', 'theme="4" tint="-0.5"')
            .replaceFirst('rgb="00FFFFFF"', 'rgb="FFFF0000" tint="-0.5"'),
      });
      final c = await tester.runAsync(
        () => openSample('xlsx', original),
      ) as SheetEditorController;
      addTearDown(c.dispose);
      final styles = c.workbook.styles!;
      expect(styles.fillRgbs[2], '254061');
      expect(styles.fontRgbs[1], '800000');
      await verifyPaint(tester, c, 0x254061);
      await tester.runAsync(() async {
        expect(await saveSample(c), orderedEquals(original));
        c.setMode(OfficeInteractionMode.editing);
        c.sheet.cellA1('B3').value = 20;
        c.recalculateWorkbook();
        final edited = await saveSample(c);
        final copy = await openSample('xlsx', edited) as SheetEditorController;
        addTearDown(copy.dispose);
        expect(copy.sheet.cellA1('B3').value, 20);
        expect(copy.sheet.cellA1('D3').value, 62);
        expect(copy.sheet.cellA1('D3').formula, contains('B3+C3'));
        expect(copy.workbook.styles!.fillRgbs[2], '254061');
        expect(
          ZipReader.fromBytes(edited).read('xl/styles.xml'),
          orderedEquals(ZipReader.fromBytes(original).read('xl/styles.xml')),
        );
        c.sheet.cellA1('E1').value = 123;
        await expectLater(saveSample(c), throwsUnsupportedError);
      });
    },
  );
}

Future<void> verifyPaint(
  WidgetTester tester,
  OfficeController c,
  int expected,
) async {
  const key = Key('document');
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1100, 800);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  c.setMode(OfficeInteractionMode.viewing);
  for (final brightness in Brightness.values) {
    c.config = c.config.copyWith(
      theme: documentTheme(brightness),
      showFormulaBar: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: officeTheme(brightness),
        home: Scaffold(
          body: RepaintBoundary(
            key: key,
            child: DocumentReader(c, onMoved: () {}),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(key),
    );
    final found = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final rgba = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      image.dispose();
      var count = 0;
      for (var i = 0; i < rgba!.lengthInBytes; i += 4) {
        if (rgba.getUint32(i) >>> 8 == expected) count++;
      }
      return count;
    });
    expect(
      found,
      greaterThan(3),
      reason: 'Missing ${expected.toRadixString(16)} under $brightness',
    );
  }
  await tester.pumpWidget(const SizedBox());
}
