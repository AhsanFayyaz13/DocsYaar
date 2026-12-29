import 'dart:io';

import 'package:docs_yaar/document_picker.dart';
import 'package:docs_yaar/drafts.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('docsyaar/storage');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Draft identity separates locations and revisions', () async {
    final root = await Directory.systemTemp.createTemp('docsyaar-picker-');
    addTearDown(() => root.delete(recursive: true));
    final bytes = Uint8List.fromList([1, 2, 3]);
    DraftStore store(String uri, Uint8List data) =>
        DraftStore(root, 'docx', identity: documentKey(uri, data));
    await store('content://first/report.docx', bytes).write(bytes);
    expect(await store('content://first/report.docx', bytes).read(), bytes);
    expect(
      await store('content://second/report.docx', bytes).exists(),
      isFalse,
    );
    expect(
      await store(
        'content://first/report.docx',
        Uint8List.fromList([4]),
      ).exists(),
      isFalse,
    );
    expect(await DraftStore(root, 'docx').exists(), isFalse);
  });

  test('Picking and exporting a copy use separate channel requests', () async {
    final sample = await File('assets/sample.xlsx').readAsBytes();
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'pick') {
        return {
          'name': 'marks.xlsx',
          'source': 'content://test/42',
          'bytes': sample,
          'type': 'xlsx',
        };
      }
      expect(call.arguments['source'], 'content://test/42');
      expect(call.arguments['bytes'], sample);
      return true;
    });
    final doc = (await PickedDocument.pick())!;
    expect(doc.name, 'marks.xlsx');
    expect(doc.identity, documentKey(doc.source, sample));
    expect(await saveCopy(doc.type, doc.source, doc.bytes), isTrue);
    expect(calls, ['pick', 'saveCopy']);
  });

  test('Cancellation does not report a successful export', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    expect(await PickedDocument.pick(), isNull);
    expect(await saveCopy('xlsx', null, Uint8List(1)), isFalse);
  });
}
