import 'dart:io';

import 'package:docs_yaar/main.dart' as app;
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'Mixed Urdu and English text keeps paragraph direction and undo history',
    () async {
      final editor = await app.openSample('docx') as WordEditorController;
      addTearDown(editor.dispose);
      final last = editor.document.paragraphs.last.text;
      editor.jumpToParagraph(editor.document.paragraphs.length - 1);
      const prefix = 'میری فائل DocsYaar 2026 — ';
      editor.insertText(prefix);
      expect(editor.document.paragraphs.last.text, prefix + last);
      editor.undo();
      expect(editor.document.paragraphs.last.text, last);
      editor.redo();
      editor.setParagraphDirection(rtl: true);
      final data = await saveSample(editor);
      final after = await app.openSample('docx', data) as WordEditorController;
      addTearDown(after.dispose);
      expect(after.document.paragraphs.last.text, prefix + last);
      expect(after.document.paragraphs.last.properties.rightToLeft, true);
      await Directory('build/fidelity').create(recursive: true);
      await File('build/fidelity/mixed-urdu.docx').writeAsBytes(data);
      after.jumpToParagraph(after.document.paragraphs.length - 1);
      after.setParagraphDirection(rtl: false);
      final copy = await app.openSample(
        'docx',
        await saveSample(after),
      ) as WordEditorController;
      addTearDown(copy.dispose);
      expect(copy.document.paragraphs.last.properties.rightToLeft, false);
      expect(copy.document.paragraphs.last.text, prefix + last);
    },
  );
}
