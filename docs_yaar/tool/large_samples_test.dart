import 'dart:io';

import 'package:docs_yaar/main.dart' as app;
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

Future<T> measure<T>(String label, Future<T> Function() operation) async {
  final clock = Stopwatch()..start();
  final value = await operation();
  debugPrint(
    '$label ${clock.elapsedMilliseconds} ms, process RSS ${ProcessInfo.currentRss ~/ 1048576} MiB',
  );
  return value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const limit = Timeout(Duration(minutes: 4));

  test('Open, append and reopen a 50+ page document', () async {
    final seed = WordEditorController();
    for (var page = 1; page <= 51; page++) {
      seed.document.sections.last.blocks.add(
        WmlParagraph(
          properties: WmlParagraphProps(pageBreakBefore: page > 1),
          inlines: [
            WmlRun(text: 'Page $page. ${'Semester assignment notes. ' * 45}'),
          ],
        ),
      );
    }
    final input = await seed.saveBytesAsync();
    seed.dispose();
    final editor = await measure(
      'DOCX open',
      () => app.openSample('docx', input),
    ) as WordEditorController;
    addTearDown(editor.dispose);
    expect(editor.pageCount, greaterThanOrEqualTo(50));
    editor.document.sections.last.blocks.add(
      WmlParagraph(inlines: [WmlRun(text: 'End of review')]),
    );
    final output = await measure('DOCX save', () => saveSample(editor));
    final copy = await measure(
      'DOCX reopen',
      () => app.openSample('docx', output),
    ) as WordEditorController;
    addTearDown(copy.dispose);
    expect(copy.pageCount, greaterThanOrEqualTo(50));
    expect(copy.document.paragraphs.last.text, 'End of review');
    debugPrint('DOCX pages ${copy.pageCount}');
  }, timeout: limit);

  test('Open, recalculate, save and reopen 10,000 rows', () async {
    final seed = SheetEditorController();
    for (var i = 0; i < 10000; i++) {
      seed.sheet.cell(SmlCellRef(0, i)).value = i + 1;
      seed.sheet.cell(SmlCellRef(1, i))
        ..type = SmlCellType.formula
        ..formula = 'A${i + 1}*2'
        ..value = (i + 1) * 2;
    }
    final input = await seed.saveBytesAsync();
    seed.dispose();
    final editor = await measure(
      'XLSX open',
      () => app.openSample('xlsx', input),
    ) as SheetEditorController;
    addTearDown(editor.dispose);
    expect(editor.sheet.cellA1('B10000').value, 20000);
    await measure('XLSX recalculate', () async {
      editor.moveSelectionTo(SmlCellRef.parse('A10000'));
      editor.applyValidationChoice('10001');
    });
    expect(editor.sheet.cellA1('B10000').value, 20002);
    final output = await measure('XLSX save', () => saveSample(editor));
    final copy = await measure(
      'XLSX reopen',
      () => app.openSample('xlsx', output),
    ) as SheetEditorController;
    addTearDown(copy.dispose);
    expect(copy.sheet.cellA1('B10000').value, 20002);
    expect(copy.sheet.cellA1('B10000').formula, contains('A10000*2'));
  }, timeout: limit);
}
