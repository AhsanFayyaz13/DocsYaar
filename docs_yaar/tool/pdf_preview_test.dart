import 'dart:io';

import 'package:docs_yaar/main.dart' show ReaderThumbnail;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  for (final path in ['step2/in.pdf', 'DocsYaar-Reading/Word-reference.pdf']) {
    testWidgets('Load all pages and paint PDF thumbnails for $path', (
      tester,
    ) async {
      final controller = PdfViewerController();
      addTearDown(controller.dispose);
      final bytes = File('../results/$path').readAsBytesSync();
      await tester.runAsync(() => controller.loadBytesAsync(bytes));
      expect(controller.pageCount, greaterThan(0));
      expect(controller.lists, hasLength(controller.pageCount));
      expect(controller.lists.any((p) => p.ops.isNotEmpty), isTrue);
      for (final page in controller.lists) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 240,
                  height: 320,
                  child: ReaderThumbnail(key: ObjectKey(page), list: page),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      printOnFailure('Checked ${controller.pageCount} pages for $path');
    });
  }
}
