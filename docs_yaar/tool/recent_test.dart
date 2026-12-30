import 'dart:convert';
import 'dart:io';

import 'package:docs_yaar/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  testWidgets('Browse, pan, restart and use Recent without picking again', (
    tester,
  ) async {
    const channel = MethodChannel('docsyaar/storage');
    const name = 'Shipment-ledger.xlsx';
    const source = 'content://test/ledger';
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final root = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('dy-reading-'),
    ))!;
    addTearDown(() => root.delete(recursive: true));
    final bytes = (await tester.runAsync(
      () => File('../results/DocsYaar-Reading/$name').readAsBytes(),
    ))!;
    String? library;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'library') return library;
      if (call.method == 'updateLibrary') library = call.arguments as String;
      if (call.method == 'draftDirectory') return root.path;
      if (call.method == 'pick' || call.method == 'reopen') {
        calls.add(call.method);
        if (call.method == 'reopen') expect(call.arguments, source);
        return {'name': name, 'type': 'xlsx', 'source': source, 'bytes': bytes};
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Future<void> until(Finder target) async {
      for (var n = 0; n < 160; n++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (target.evaluate().isNotEmpty) return;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
      }
      fail('Did not show $target');
    }

    Future<void> launch(String label) async {
      await tester.pumpWidget(const DocsYaarApp());
      await until(find.text(label));
      // Home renders Browse before the async draft-directory checks finish.
      for (
        var n = 0;
        n < 160 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
        n++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(CircularProgressIndicator), findsNothing);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await until(find.byType(DocumentReader));
      await tester.pumpAndSettle();
    }

    await launch('Browse');
    await tester.tap(find.byTooltip('Next'));
    await tester.pump();
    await tester.timedDragFrom(
      const Offset(450, 400),
      const Offset(-190, -240),
      const Duration(milliseconds: 400),
    );
    await tester.pump(const Duration(seconds: 1));
    final position = jsonDecode(library!)['items'][0]['position'];
    expect(position['sheet'], 1);
    expect(position['y'], greaterThan(100));
    await tester.pumpWidget(const SizedBox());
    await launch(name);
    expect(calls, ['pick', 'reopen']);
    final c =
        tester.widget<DocumentReader>(find.byType(DocumentReader)).controller
            as SheetEditorController;
    expect(c.activeSheetIndex, 1);
    expect(c.viewport.origin.dy, position['y']);
    await tester.pumpWidget(const SizedBox());
  });
}
