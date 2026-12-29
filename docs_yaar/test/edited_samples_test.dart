import 'dart:convert';
import 'dart:io';

import 'package:docs_yaar/main.dart' as app;
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

Future<T> roundTrip<T extends OfficeController>(String type, T editor) async {
  final bytes = await saveSample(editor);
  final dir = await Directory('build/fidelity').create(recursive: true);
  final file = await File('${dir.path}/edited.$type').writeAsBytes(bytes);
  final copy = await app.openSample(type, await file.readAsBytes()) as T;
  addTearDown(copy.dispose);
  return copy;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('DOCX keeps an appended paragraph and bold run', () async {
    final word = await app.openSample('docx') as WordEditorController;
    addTearDown(word.dispose);
    word.document.sections.last.blocks.add(
      WmlParagraph(
        inlines: [
          WmlRun(text: 'Reviewed by '),
          WmlRun(text: 'DocsYaar', properties: WmlRunProps(bold: true)),
        ],
      ),
    );
    final copy = await roundTrip('docx', word);
    final last = copy.document.paragraphs.last;
    expect(last.text, 'Reviewed by DocsYaar');
    expect(last.inlines.whereType<WmlRun>().last.properties.bold, isTrue);
  });

  test('XLSX updates marks and retains live formulas', () async {
    final book = await app.openSample('xlsx') as SheetEditorController;
    addTearDown(book.dispose);
    final sheet = book.sheet;
    expect(sheet.cellA1('B3').value, 18);
    sheet.cellA1('B3').value = 20;
    book.recalculateWorkbook();
    final copy = await roundTrip('xlsx', book);
    for (final s in [sheet, copy.sheet]) {
      expect(s.cellA1('D3').value, 62);
      expect(s.cellA1('D6').value, closeTo(179 / 3, 0.00001));
      expect(s.cellA1('D3').formula, contains('B3+C3'));
      expect(s.cellA1('D6').formula, contains('AVERAGE(D3:D5)'));
    }
  });

  test('PPTX keeps title edit and 12 point shape move', () async {
    final deck = await app.openSample('pptx') as SlideEditorController;
    addTearDown(deck.dispose);
    final slides = deck.presentation.slides;
    const title = 'ChurnGuard AI - Revised';
    slides.first.shapes
            .firstWhere((s) => s.text.startsWith('ChurnGuard'))
            .text =
        title;
    deck.setActiveSlide(1);
    final box = slides[1].shapes.singleWhere(
      (s) => s.text.trim() == 'Demo Box',
    );
    final before = box.transform;
    deck.selectShape(box);
    deck.nudgeSelected(152400, 0);
    final copy = await roundTrip('pptx', deck);
    final saved = copy.presentation.slides;
    expect(saved.first.shapes.map((s) => s.text), contains(title));
    final after = saved[1].shapes
        .singleWhere((s) => s.text.trim() == 'Demo Box')
        .transform;
    expect(
      [after.x, after.y, after.cx, after.cy],
      [before.x + 152400, before.y, before.cx, before.cy],
    );
  });

  test('Nested list survives repeated saves and text replacement', () async {
    final deck = await app.openSample('pptx') as SlideEditorController;
    addTearDown(deck.dispose);
    final list = deck.presentation.slides[1].shapes.singleWhere(
      (s) => s.text.contains('LightGBM'),
    );
    list.text = 'First & main\nUpdated <detail>';
    final reopened = await app.openSample(
      'pptx',
      await saveSample(deck),
    ) as SlideEditorController;
    addTearDown(reopened.dispose);
    final zip = ZipReader.fromBytes(await saveSample(reopened));
    final xml = XmlDocument.parse(
      utf8.decode(zip.read('ppt/slides/slide2.xml')),
    );
    final shape = xml.root!
        .firstChild('cSld')!
        .firstChild('spTree')!
        .childrenNamed('sp')
        .singleWhere((s) => s.text.contains('Updated'));
    final items = shape.firstChild('txBody')!.childrenNamed('p');
    expect(items.map((p) => p.text), ['First & main', 'Updated <detail>']);
    expect(items.last.firstChild('pPr')!.getAttribute('lvl'), '1');
    expect(
      shape.firstChild('nvSpPr')!.firstChild('nvPr')!.firstChild('ph'),
      isNotNull,
    );
    list.text = 'Flattened';
    await expectLater(saveSample(deck), throwsUnsupportedError);
  });

  test('Appending twice preserves Word list styles and numbering', () async {
    final original = ZipReader.fromBytes(
      await File('assets/sample.docx').readAsBytes(),
    );
    var word = await app.openSample('docx') as WordEditorController;
    addTearDown(word.dispose);
    for (final line in ['First note', 'Second note']) {
      word.document.sections.last.blocks.add(
        WmlParagraph(inlines: [WmlRun(text: line)]),
      );
      final bytes = await saveSample(word);
      final saved = ZipReader.fromBytes(bytes);
      for (final path in ['word/numbering.xml', 'word/styles.xml']) {
        expect(saved.read(path), original.read(path));
      }
      final body = XmlDocument.parse(
        utf8.decode(saved.read('word/document.xml')),
      ).root!.firstChild('body')!;
      final paragraphs = body.childrenNamed('p');
      expect(paragraphs.last.text, line);
      final styles = paragraphs.map(
        (p) => p.firstChild('pPr')?.firstChild('pStyle')?.getAttribute('val'),
      );
      expect(
        styles,
        containsAllInOrder(['ListBullet', 'ListBullet', 'ListNumber']),
      );
      expect(
        paragraphs.any((p) => p.firstChild('pPr')?.firstChild('numPr') != null),
        isFalse,
      );
      word = await app.openSample('docx', bytes) as WordEditorController;
      addTearDown(word.dispose);
    }
  });

  test(
    'Repeated marks edits keep the average cell style and formula',
    () async {
      final original = ZipReader.fromBytes(
        await File('assets/sample.xlsx').readAsBytes(),
      );
      var book = await app.openSample('xlsx') as SheetEditorController;
      addTearDown(book.dispose);
      for (final mark in [20, 17]) {
        book.sheet.cellA1('B3').value = mark;
        book.recalculateWorkbook();
        final bytes = await saveSample(book);
        final saved = ZipReader.fromBytes(bytes);
        expect(saved.read('xl/styles.xml'), original.read('xl/styles.xml'));
        final rows = XmlDocument.parse(
          utf8.decode(saved.read('xl/worksheets/sheet1.xml')),
        ).root!.firstChild('sheetData')!;
        final average = rows
            .childrenNamed('row')
            .expand((r) => r.childrenNamed('c'))
            .singleWhere((c) => c.getAttribute('r') == 'D6');
        expect(average.getAttribute('s'), '2');
        expect(average.firstChild('f')!.text, 'AVERAGE(D3:D5)');
        expect(
          double.parse(average.firstChild('v')!.text),
          closeTo((mark + 159) / 3, 0.00001),
        );
        book = await app.openSample('xlsx', bytes) as SheetEditorController;
        addTearDown(book.dispose);
      }
    },
  );
}
