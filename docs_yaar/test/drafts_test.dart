import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:docs_yaar/drafts.dart';
import 'package:docs_yaar/main.dart' as app;
import 'package:docs_yaar/sample_preservation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late DraftStore store;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('docsyaar-test-');
    store = DraftStore(root, 'docx');
  });
  tearDown(() async {
    await root.delete(recursive: true);
  });

  test('A partial write never replaces the last complete draft', () async {
    await store.write(Uint8List.fromList([1, 2]));
    final file = root.listSync().single;
    await File('${file.path}.tmp').writeAsBytes([9]);
    final restarted = DraftStore(root, 'docx');
    expect(await restarted.read(), [1, 2]);
    expect(await DraftStore(root, 'xlsx').exists(), isFalse);
    await restarted.discard();
    expect(root.listSync(), isEmpty);
  });

  test('Damaged draft is rejected before parsing', () async {
    await store.write(Uint8List.fromList([1, 2]));
    final file = root.listSync().single as File;
    await file.writeAsBytes([3], mode: FileMode.append);
    await expectLater(store.read(), throwsFormatException);
    expect(await store.exists(), isTrue);
  });

  test(
    'Concurrent pause and timer preserve edits during a pending save',
    () async {
      final blocked = Completer<Uint8List>();
      var calls = 0;
      final writer = DraftWriter(store, () async {
        if (++calls == 1) return blocked.future;
        return Uint8List.fromList([2]);
      });
      writer.changed();
      final first = writer.flush();
      writer.changed();
      final second = writer.flush();
      blocked.complete(Uint8List.fromList([1]));
      await Future.wait([first, second]);
      expect(calls, 2);
      expect(writer.dirty, isFalse);
      expect(await store.read(), [2]);
    },
  );

  test('Failed save retains old draft and can be retried', () async {
    await store.write(Uint8List.fromList([1]));
    var fail = true;
    final writer = DraftWriter(store, () async {
      if (fail) throw UnsupportedError('unsupported edit');
      return Uint8List.fromList([2]);
    });
    writer.changed();
    await expectLater(writer.flush(), throwsUnsupportedError);
    expect(writer.dirty, isTrue);
    expect(await store.read(), [1]);
    fail = false;
    await writer.flush();
    expect(await store.read(), [2]);
  });

  test(
    'Restoring a workbook after disposing its editor keeps recalculation',
    () async {
      final before = await app.openSample('xlsx') as SheetEditorController;
      final sheetStore = DraftStore(root, 'xlsx');
      final writer = DraftWriter(sheetStore, () => saveSample(before));
      before.commands.addListener(writer.changed);
      before.moveSelectionTo(SmlCellRef.parse('B3'));
      before.applyValidationChoice('20');
      expect(writer.dirty, isTrue);
      await writer.flush();
      before.dispose();
      final recovered = await app.openSample(
        'xlsx',
        await DraftStore(root, 'xlsx').read(),
      ) as SheetEditorController;
      addTearDown(recovered.dispose);
      expect(recovered.sheet.cellA1('D3').value, 62);
      final original = await app.openSample('xlsx') as SheetEditorController;
      addTearDown(original.dispose);
      expect(original.sheet.cellA1('B3').value, 18);
    },
  );
}
