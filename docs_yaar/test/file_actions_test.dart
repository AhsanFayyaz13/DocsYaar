import 'dart:io';

import 'package:docs_yaar/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final path in templates.values) {
    test('Open $path and export readable PDF', () async {
      final bytes = await File('assets/$path').readAsBytes();
      final type = path.split('.').last;
      final editor = await openSample(type, bytes);
      addTearDown(editor.dispose);
      if (path == 'marks.xlsx') {
        expect(
          (editor as SheetEditorController).sheet.cellA1('D2').formula,
          contains('SUM'),
        );
      }
      final data = await officePdf(type, bytes);
      expect(String.fromCharCodes(data.take(5)), '%PDF-');
      final viewer = PdfViewerController();
      addTearDown(viewer.dispose);
      await viewer.loadBytesAsync(data);
      expect(viewer.pageCount, greaterThan(0));
    });
  }
}
