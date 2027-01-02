import 'dart:typed_data' show Endian;
import 'dart:convert';

import 'package:docs_yaar/main.dart';
import 'package:docs_yaar/text_import.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('wide table fit is lower than the old 45 percent minimum', () {
    final zoom = fitTextTableZoom(
      availableWidth: 360,
      columns: 256,
      columnWidth: 128,
      gutterWidth: 44,
    );
    expect(zoom, inInclusiveRange(.01, .02));
    expect(zoom, lessThan(.45));
  });
  test('CSV preserves raw text, escaped quotes, blank fields and multiline records', () {
    final t = parseText(
      utf8.encode(
        '\ufeffa,b,c,d\r\n"نور, Ali","multi\r\n""line""",001,\r\n=1+2,🙂,,4',
      ),
      'csv',
    );
    expect(t.columns, 4);
    expect(t.rows[1], ['نور, Ali', 'multi\r\n"line"', '001', '']);
    expect(t.rows[2], ['=1+2', '🙂', '', '4']);
    expect(parseText(utf8.encode('sep=;\r\n"a,b";b'), 'csv').rows.single, [
      'a,b',
      'b',
    ]);
    expect(parseText(utf8.encode('Name;Value\nA;1,25'), 'csv').rows.last, [
      'A',
      '1,25',
    ]);
    expect(parseText(utf8.encode('A\tB\t'), 'tsv').rows.single, ['A', 'B', '']);
    expect(parseText(utf8.encode('Line 1\n\nLine 2'), 'txt').rows.length, 3);
  });
  test('UTF-32 with a BOM preserves Urdu, emoji and table separators', () {
    for (final order in [Endian.little, Endian.big]) {
      for (final type in ['txt', 'csv', 'tsv']) {
        final separator = type == 'tsv' ? '\t' : ',';
        final value = 'نام$separator🙂';
        final codes = [0xfeff, ...value.runes];
        final data = ByteData(4 * codes.length);
        for (final (i, code) in codes.indexed) {
          data.setUint32(i * 4, code, order);
        }
        expect(
          parseText(data.buffer.asUint8List(), type).rows.single,
          type == 'txt' ? [value] : ['نام', '🙂'],
        );
      }
    }
  });
  test('Reject truncated and invalid UTF-32 scalars', () {
    for (final bytes in [
      [0, 0, 254, 255, 1],
      [0, 0, 254, 255, 0, 0, 216, 0],
      [255, 254, 0, 0, 0, 0, 17, 0],
    ]) {
      expect(
        () => parseText(Uint8List.fromList(bytes), 'txt'),
        throwsFormatException,
      );
    }
  });
  test('UTF-16 LE and BE with BOM', () {
    for (final order in [Endian.little, Endian.big]) {
      final units = '\ufeffنام,🙂'.codeUnits;
      final data = ByteData(units.length * 2);
      for (var i = 0; i < units.length; i++) {
        data.setUint16(i * 2, units[i], order);
      }
      expect(parseText(data.buffer.asUint8List(), 'csv').rows.single, [
        'نام',
        '🙂',
      ]);
    }
  });
  test('bounds, binary input and unterminated quotes', () {
    for (final s in ['\u0000A', '"abc', ',' * 256, 'a' * 65537]) {
      expect(() => parseText(utf8.encode(s), 'csv'), throwsFormatException);
    }
    expect(parseText(utf8.encode('a,b\n' * 10000), 'csv').rows.length, 10000);
  });
  for (final type in textFormats) {
    testWidgets(
      '$type opens read-only via Android share even with Office enabled',
      (tester) async {
        const channel = MethodChannel('docsyaar/storage');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        var incoming = true;
        final calls = <String>[];
        Map<Object?, Object?>? exported;
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          if (call.method == 'saveCopy') {
            exported = call.arguments as Map<Object?, Object?>?;
            return true;
          }
          if (call.method == 'officeAvailable') return true;
          if (call.method == 'takeIncoming' && incoming) {
            incoming = false;
            return 'content://file';
          }
          if (call.method == 'reopen') {
            return {
              'type': type,
              'source': 'content://file',
              'name': 'sample.$type',
              if (type == 'ods') 'rowNumbers': [0, 5],
              if (openDocumentFormats.contains(type)) 'headings': [0],
              'bytes': utf8.encode(
                type == 'ods'
                    ? '"[Sheet A]"\n"نور"\t"001"\n'
                    : isPlainPreview(type)
                    ? 'نور\n001'
                    : 'نور${type == 'tsv' ? '\t' : ','}001',
              ),
            };
          }
          return null;
        });
        addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(360, 740);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(const DocsYaarApp());
        for (
          int i = 0;
          i < 60 && find.byType(SelectableText).evaluate().isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
        }
        await tester.pumpAndSettle();
        expect(
          find.text(
            textPreviewFormats.contains(type)
                ? 'Read only · Text preview'
                : 'Read only',
          ),
          findsOneWidget,
        );
        expect(find.text('001'), findsOneWidget);
        expect(find.text('نور'), findsOneWidget);
        expect(
          tester.widget<EditableText>(find.text('نور')).textDirection,
          TextDirection.rtl,
        );
        if (openDocumentFormats.contains(type)) {
          if (type == 'ods') expect(find.text('5'), findsOneWidget);
          final label = type == 'ods' ? '[Sheet A]' : 'نور';
          expect(
            tester.widget<EditableText>(find.text(label)).style.fontWeight,
            FontWeight.bold,
          );
        }
        expect(find.text('Edit'), findsNothing);
        expect(calls, isNot(contains('openOffice')));
        expect(find.text('Save as Excel'), findsNothing);
        if (type == 'csv') {
          final a = await tester.startGesture(const Offset(100, 240));
          final b = await tester.startGesture(const Offset(200, 240));
          await b.moveTo(const Offset(300, 240));
          await tester.pump();
          await a.up();
          await b.up();
          expect(find.text('200%'), findsOneWidget);
          await tester.tap(find.byTooltip('Fit width'));
          await tester.pumpAndSettle();
          expect(find.text('100%'), findsOneWidget);
          await tester.tap(find.byTooltip('View as'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Save as Excel'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Save a copy'));
          for (var i = 0; i < 40 && exported == null; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)),
            );
          }
          await tester.pumpAndSettle();
          expect(exported?['type'], 'xlsx');
          expect((exported?['bytes'] as Uint8List?)?.isNotEmpty, isTrue);
          expect(find.text('Copy saved. Original unchanged.'), findsOneWidget);
          await tester.tap(find.byTooltip('View as'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Plain text'));
          for (
            var i = 0;
            i < 40 && find.text('نور,001').evaluate().isEmpty;
            i++
          ) {
            await tester.pump(const Duration(milliseconds: 100));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)),
            );
          }
          await tester.pumpAndSettle();
          expect(find.text('نور,001'), findsOneWidget);
        }
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('sample.$type'), findsOneWidget);
      },
    );
  }
}
