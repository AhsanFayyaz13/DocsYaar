import 'dart:io';

import 'package:docs_yaar/main.dart' as app;
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final type in app.fixtures.keys) {
    test('Open, edit and reopen Java-validated $type', () async {
      final input = await File('build/import-check/checked.$type')
          .readAsBytes();
      final editor = await app.openSample(type, input);
      addTearDown(editor.dispose);
      switch (editor) {
        case WordEditorController():
          editor.document.sections.last.blocks.add(
            WmlParagraph(
              inlines: [
                WmlRun(text: 'Reviewed by '),
                WmlRun(text: 'DocsYaar', properties: WmlRunProps(bold: true)),
              ],
            ),
          );
        case SheetEditorController():
          editor.moveSelectionTo(SmlCellRef.parse('B3'));
          editor.applyValidationChoice('20');
        case SlideEditorController():
          editor.presentation.slides.first.shapes.first.text =
              'ChurnGuard AI - Revised';
          editor.setActiveSlide(1);
          editor.selectShape(
            editor.presentation.slides[1].shapes.singleWhere(
              (s) => s.text.trim() == 'Demo Box',
            ),
          );
          editor.nudgeSelected(152400, 0);
      }
      final bytes = await saveSample(editor);
      final reopened = await app.openSample(type, bytes);
      addTearDown(reopened.dispose);
      expect(reopened.runtimeType, editor.runtimeType);
      await File('build/import-check/edited.$type').writeAsBytes(bytes);
    });
  }
}
