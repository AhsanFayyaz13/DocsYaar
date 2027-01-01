import 'dart:convert';
import 'dart:io';

import 'package:docs_yaar/main.dart';
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Picture offsets use page coordinates for wrapNone and margins for square and tight', () async {
    final source = ZipReader.fromBytes(
      File('assets/sample.docx').readAsBytesSync(),
    );
    final out = ZipWriter();
    String picture(String wrap, String origin) =>
        '<w:p><w:r><w:drawing><wp:anchor>'
        '<wp:positionH relativeFrom="$origin"><wp:posOffset>1270000</wp:posOffset></wp:positionH>'
        '<wp:positionV relativeFrom="margin"><wp:align>bottom</wp:align></wp:positionV>'
        '<wp:extent cx="1270000" cy="1270000"/><wp:$wrap/>'
        '<a:graphic><a:graphicData><pic:pic/></a:graphicData></a:graphic>'
        '</wp:anchor></w:drawing></w:r></w:p>';
    final xml =
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main" '
        'xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing" '
        'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" '
        'xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture"><w:body>'
        '${picture("wrapNone", "margin")}${picture("wrapSquare", "page")}${picture("wrapTight", "page")}'
        '<w:sectPr><w:pgSz w:w="12240" w:h="15840"/>'
        '<w:pgMar w:left="1440" w:right="1440" w:top="720" w:bottom="1440"/></w:sectPr>'
        '</w:body></w:document>';
    for (final name in source.fileNames) {
      out.addFile(
        name,
        name == 'word/document.xml' ? utf8.encode(xml) : source.read(name),
      );
    }
    final (copy, _) = await displayCopy('docx', out.close());
    final body = XmlDocument.parse(
      utf8.decode(ZipReader.fromBytes(copy).read('word/document.xml')),
    ).root!.firstChild('body')!;
    for (final (i, p) in body.childrenNamed('p').indexed) {
      final anchor = p
          .firstChild('r')!
          .firstChild('drawing')!
          .firstChild('anchor')!;
      final h = anchor.firstChild('positionH')!;
      expect(h.getAttribute('relativeFrom'), i == 0 ? 'page' : 'margin');
      expect(h.firstChild('posOffset')!.text, i == 0 ? '2184400' : '355600');
      final v = anchor.firstChild('positionV')!;
      if (i == 0) {
        expect(v.firstChild('posOffset')!.text, '7874000');
      } else {
        expect(v.firstChild('align')!.text, 'bottom');
      }
    }
  });

  test(
    'Word resolves Latin and complex script theme fonts for display',
    () async {
      final input = ZipReader.fromBytes(
        File('assets/sample.docx').readAsBytesSync(),
      );
      final out = ZipWriter();
      for (final path in input.fileNames) {
        if (path == 'word/theme/theme1.xml') {
          out.addFile(
            path,
            utf8.encode(
              '<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main">'
              '<a:themeElements><a:fontScheme><a:majorFont><a:latin typeface="Cambria"/>'
              '</a:majorFont><a:minorFont><a:cs typeface="Noto Nastaliq Urdu"/>'
              '</a:minorFont></a:fontScheme></a:themeElements></a:theme>',
            ),
          );
        } else if (path == 'word/document.xml') {
          out.addFile(
            path,
            utf8.encode(
              utf8
                  .decode(input.read(path))
                  .replaceFirst(
                    '<w:body>',
                    '<w:body><w:p><w:r><w:rPr><w:rFonts w:asciiTheme="majorHAnsi" '
                        'w:cstheme="minorBidi"/></w:rPr><w:t>Title نور</w:t></w:r></w:p>',
                  ),
            ),
          );
        } else {
          out.addFile(path, input.read(path));
        }
      }
      final original = out.close();
      final (bytes, _) = await displayCopy('docx', original);
      final xml = utf8.decode(
        ZipReader.fromBytes(bytes).read('word/document.xml'),
      );
      expect(xml, contains('w:ascii="Cambria"'));
      expect(xml, contains('w:cs="Noto Nastaliq Urdu"'));
      final c = await openSample('docx', original);
      addTearDown(c.dispose);
      expect(await saveSample(c), orderedEquals(original));
    },
  );

  test(
    'Picture report retains media and centers the floating picture',
    () async {
      final input = await File('../results/step2/picture.docx').readAsBytes();
      final c = await openSample('docx', input) as WordEditorController;
      addTearDown(c.dispose);
      final pictures = c.document.sections
          .expand((s) => s.blocks)
          .whereType<WmlVisual>()
          .toList();
      expect(pictures.length, 10);
      final floating = pictures.singleWhere(
        (p) => (p.visual.offsetY - .5).abs() < .01,
      );
      final frame = c.documentLaidOut.pages
          .expand((p) => p.frames)
          .singleWhere((box) => identical(box.visual, floating.visual));
      expect(frame.y, greaterThan(72));
      expect(floating.visual.offsetY, closeTo(.5, .01));
      final position = frame.y;
      c.relayout();
      expect(
        c.documentLaidOut.pages
            .expand((p) => p.frames)
            .singleWhere((box) => identical(box.visual, floating.visual))
            .y,
        position,
      );
      final x = (11906 * 635 - 4248885) / 2 / 12700;
      expect(pictures.any((p) => (p.visual.offsetX - x).abs() < .01), isTrue);
      expect(await saveSample(c), orderedEquals(input));
    },
  );
  test(
    'Edited picture report keeps wrap settings and all media on reopen',
    () async {
      final input = await File('../results/step2/picture.docx').readAsBytes();
      final c = await openSample('docx', input) as WordEditorController;
      addTearDown(c.dispose);
      c.document.sections.last.blocks.add(
        WmlParagraph(
          inlines: [
            WmlRun(
              text: 'DocsYaar verification',
              properties: WmlRunProps(bold: true),
            ),
          ],
        ),
      );
      final saved = await saveSample(c);
      final original = ZipReader.fromBytes(input);
      final copy = ZipReader.fromBytes(saved);
      for (final path in original.fileNames.where(
        (p) => p != 'word/document.xml',
      )) {
        expect(
          copy.read(path),
          orderedEquals(original.read(path)),
          reason: path,
        );
      }
      final reopened = await openSample('docx', saved) as WordEditorController;
      addTearDown(reopened.dispose);
      expect(reopened.document.paragraphs.last.text, 'DocsYaar verification');
      expect(
        reopened.document.sections
            .expand((s) => s.blocks)
            .whereType<WmlVisual>(),
        hasLength(10),
      );
      await File('../results/step2/edited-picture.docx').writeAsBytes(saved);
    },
  );

  test('Working copy resolves paper and header/footer theme RGB', () async {
    final z = ZipReader.fromBytes(
      await File('assets/sample.docx').readAsBytes(),
    );
    final out = ZipWriter();
    for (final path in z.fileNames) {
      if (path == 'word/document.xml') {
        out.addFile(
          path,
          utf8.encode(
            utf8
                .decode(z.read(path))
                .replaceFirst(
                  '<w:body>',
                  '<w:background w:color="D6E6F4"/><w:body>',
                ),
          ),
        );
      } else if (!['word/header1.xml', 'word/footer1.xml'].contains(path)) {
        out.addFile(path, z.read(path));
      }
    }
    for (final tag in ['header', 'footer']) {
      final name = tag == 'header' ? 'hdr' : 'ftr';
      out.addFile(
        'word/${tag}1.xml',
        utf8.encode(
          '<w:$name xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:p><w:r><w:rPr><w:color w:val="000000" w:themeColor="accent1"/></w:rPr><w:t>Title</w:t></w:r></w:p></w:$name>',
        ),
      );
    }
    final (bytes, color) = await displayCopy('docx', out.close());
    expect(color, 0xd6e6f4);
    final copy = ZipReader.fromBytes(bytes);
    for (final tag in ['header', 'footer']) {
      expect(utf8.decode(copy.read('word/${tag}1.xml')), contains('4F81BD'));
    }
  });
  test('Working copy resolves themeColor page background with tint', () async {
    final z = ZipReader.fromBytes(
      await File('assets/sample.docx').readAsBytes(),
    );
    final out = ZipWriter();
    for (final path in z.fileNames) {
      if (path == 'word/document.xml') {
        out.addFile(
          path,
          utf8.encode(
            utf8
                .decode(z.read(path))
                .replaceFirst(
                  '<w:body>',
                  '<w:background w:color="FFFFFF" w:themeColor="accent1" w:themeTint="33"/><w:body>',
                ),
          ),
        );
      } else {
        out.addFile(path, z.read(path));
      }
    }
    final (_, color) = await displayCopy('docx', out.close());
    expect(color, isNotNull);
    expect(color, isNot(0xFFFFFF));
  });
  test(
    'Picture report moves trailing cover page break onto ABSTRACT',
    () async {
      final input = await File('../results/step2/picture.docx').readAsBytes();
      final (copy, _) = await displayCopy('docx', input);
      final doc = XmlDocument.parse(
        utf8.decode(ZipReader.fromBytes(copy).read('word/document.xml')),
      );
      final paragraphs = doc.root!.firstChild('body')!.childrenNamed('p');
      final abstractPara = paragraphs.firstWhere(
        (p) => p.childrenNamed('r').any((r) => r.text.contains('ABSTRACT')),
      );
      expect(
        abstractPara.firstChild('pPr')?.firstChild('pageBreakBefore'),
        isNotNull,
      );
    },
  );
}
