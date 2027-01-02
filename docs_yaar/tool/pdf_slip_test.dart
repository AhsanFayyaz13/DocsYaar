import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';
import 'package:docs_yaar/main.dart' show openReaderPdf;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('Local single page slip rendering diagnostic', () async {
    final bytes = File('../results/phone-025/slip.pdf').readAsBytesSync();
    final c = await openReaderPdf(bytes);
    addTearDown(c.dispose);
    expect(c.pageCount, 1);
    final list = c.lists.single;
    final images = list.ops.whereType<PdfDrawImage>().toList();
    expect(list.runs, isNotEmpty);
    expect(list.plainText.trim(), isNotEmpty);
    final word = RegExp(r'[A-Za-z]{4,}').firstMatch(list.plainText);
    expect(word, isNotNull);
    c.find(word!.group(0)!);
    expect(c.findMarks, isNotEmpty);
    expect(images, hasLength(3));
    for (final image in images) {
      expect(image.placeholder, isFalse);
      expect(image.bytes, isNotEmpty);
    }
    final page = c.file!.pageDict(0);
    expect(page['Contents'], isA<PdfCosRef>());
    expect(page['Resources'], isNull);
  });
  testWidgets('Slip renders visible marks inside the page', (tester) async {
    final bytes = File('../results/phone-025/slip.pdf').readAsBytesSync();
    final reader = (await tester.runAsync(() => openReaderPdf(bytes)))!;
    const key = Key('slip');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 408,
                height: 528,
                child: QudsPdfViewer(
                  controller: reader,
                  options: PdfViewerOptions(preventLinkNavigation: true),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(key),
    );
    final marks = await tester.runAsync(() async {
      final image = await boundary.toImage();
      try {
        final bytes = (await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        ))!;
        var count = 0;
        for (var y = 32; y < image.height - 32; y++) {
          for (var x = 32; x < image.width - 32; x++) {
            final i = 4 * (image.width * y + x);
            if (bytes.getUint8(i + 3) > 200 &&
                bytes.getUint8(i) < 150 &&
                bytes.getUint8(i + 1) < 150 &&
                bytes.getUint8(i + 2) < 150) {
              count++;
            }
          }
        }
        return count;
      } finally {
        image.dispose();
      }
    });
    expect(marks, greaterThan(500));
    await tester.pumpWidget(const SizedBox());
    reader.dispose();
    await tester.pump();
  });
}
