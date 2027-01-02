import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'package:docs_yaar/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  test('Indirect content arrays use inherited resources unless the page overrides them', () async {
    const commands = 'q 50 0 0 50 12 12 cm /Sample Do Q';
    final objects = [
      '<< /Type /Catalog /Pages 2 0 R >>',
      '<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 /Resources 8 0 R >>',
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Contents 5 0 R >>',
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 100 100] /Resources << >> /Contents 5 0 R >>',
      '[6 0 R]',
      '<< /Length ${commands.length} >>\nstream\n$commands\nendstream',
      '<< /Type /XObject /Subtype /Image /Width 1 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Length 3 >>\nstream\nABC\nendstream',
      '<< /XObject << /Sample 7 0 R >> >>',
    ];
    final pdf = StringBuffer('%PDF-1.4\n');
    final offsets = <int>[];
    for (final (i, object) in objects.indexed) {
      offsets.add(pdf.length);
      pdf.write('${i + 1} 0 obj\n$object\nendobj\n');
    }
    final start = pdf.length;
    pdf.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
    for (final offset in offsets) {
      pdf.write('${offset.toString().padLeft(10, "0")} 00000 n \n');
    }
    pdf.write(
      'trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\nstartxref\n$start\n%%EOF\n',
    );
    final bytes = utf8.encode(pdf.toString());
    final reader = await openReaderPdf(bytes);
    addTearDown(reader.dispose);
    expect(
      reader.lists.first.ops.whereType<PdfDrawImage>().single.placeholder,
      isFalse,
    );
    expect(reader.lists.last.ops.whereType<PdfDrawImage>(), isEmpty);
    expect(reader.file!.pageDict(0)['Contents'], isA<PdfCosRef>());
    expect(reader.file!.pageDict(0)['Resources'], isNull);
    expect(reader.file!.pageDict(1)['Resources'], isA<PdfCosDict>());
    expect(bytes, orderedEquals(utf8.encode(pdf.toString())));
  });

  testWidgets(
    'Incoming PDF opens read-only, searches, zooms and navigates thumbnails',
    (tester) async {
      const channel = MethodChannel('docsyaar/storage');
      const uri = 'content://test/field-notes';
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      var pending = true;
      var next = uri;
      String? library;
      final bytes = File('test/fixtures/DocsYaar-A1.pdf').readAsBytesSync();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'takeIncoming' && pending) {
          pending = false;
          return next;
        }
        if (call.method == 'reopen') {
          if (call.arguments == 'content://test/second') {
            return {
              'name': 'Second.csv',
              'source': call.arguments,
              'type': 'csv',
              'bytes': utf8.encode('Name,Marks\nAli,77'),
            };
          }
          expect(call.arguments, uri);
          return {
            'name': 'DocsYaar-A1.pdf',
            'source': uri,
            'type': 'pdf',
            'bytes': bytes,
          };
        }
        if (call.method == 'updateLibrary') library = call.arguments as String;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 740);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const render = bool.fromEnvironment('PREVIEW');
      if (render) {
        await tester.runAsync(() async {
          final nastaliq = FontLoader('Nastaliq')
            ..addFont(
              Future.value(
                ByteData.sublistView(
                  File('fonts/NotoNastaliqUrdu.ttf').readAsBytesSync(),
                ),
              ),
            );
          await nastaliq.load();
          final pdfFont = FontLoader('Liberation Sans')
            ..addFont(
              rootBundle.load(
                'packages/quds_office_editor/fonts/LiberationSans-Regular.ttf',
              ),
            );
          await pdfFont.load();
          const dir = 'D:/Flutter/bin/cache/artifacts/material_fonts';
          for (final family in ['Roboto', 'MaterialIcons']) {
            final loader = FontLoader(family);
            for (final name
                in family == 'Roboto'
                    ? [
                        'roboto-regular.ttf',
                        'roboto-medium.ttf',
                        'roboto-bold.ttf',
                      ]
                    : ['materialicons-regular.otf']) {
              loader.addFont(
                Future.value(
                  ByteData.sublistView(File('$dir/$name').readAsBytesSync()),
                ),
              );
            }
            await loader.load();
          }
        });
      }
      Future<void> capture(String mode) async {
        if (!render) return;
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const Key('preview')),
        );
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          Directory('../results').createSync(recursive: true);
          File('../results/docsyaar-$mode.png')
              .writeAsBytesSync(data!.buffer.asUint8List());
          image.dispose();
        });
      }

      await tester.pumpWidget(
        const RepaintBoundary(key: Key('preview'), child: DocsYaarApp()),
      );
      Future<void> waitForViewer() async {
        for (
          int i = 0;
          i < 60 && find.byType(QudsPdfViewer).evaluate().isEmpty;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
        }
        await tester.pumpAndSettle();
      }

      await waitForViewer();
      final c = tester
          .widget<QudsPdfViewer>(find.byType(QudsPdfViewer))
          .controller;
      expect(c.pageCount, 3);
      expect(find.text('Edit'), findsNothing);
      await capture('pdf');
      final scale = c.viewport.scale;
      await tester.tap(find.byTooltip('Zoom in'));
      await tester.pumpAndSettle();
      expect(c.viewport.scale, greaterThan(scale));
      await tester.tap(find.byTooltip('Search PDF'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'Karachi');
      await tester.pump();
      expect(c.findMarks.length, 3);
      await tester.tap(find.byTooltip('Next'));
      await tester.pump();
      expect(c.findIndex, 1);
      await tester.tap(find.byTooltip('Search PDF'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Pages'));
      await tester.pumpAndSettle();
      expect(find.byType(ReaderThumbnail), findsNWidgets(3));
      await capture('pdf-pages');
      await tester.ensureVisible(find.text('3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3'));
      await tester.pumpAndSettle();
      expect(c.pageIndex, 2);
      expect(jsonDecode(library!)['items'][0]['position']['page'], 2);
      await tester.tap(find.byTooltip('Go to page'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '4');
      await tester.tap(find.text('Go'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a page from 1–3'), findsOneWidget);
      expect(c.pageIndex, 2);
      await tester.enterText(find.byType(TextFormField), '۲');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(c.pageIndex, 1);
      expect(jsonDecode(library!)['items'][0]['position']['page'], 1);
      for (final back in [false, true]) {
        await tester.tap(find.byTooltip('Reading mode'));
        await tester.pumpAndSettle();
        expect(find.byTooltip('Pages'), findsNothing);
        expect(find.byType(AppBar), findsNothing);
        if (back) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tapAt(const Offset(180, 350));
        }
        await tester.pumpAndSettle();
        expect(find.byTooltip('Pages'), findsOneWidget);
        expect(c.pageIndex, 1);
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('DocsYaar-A1.pdf'));
      await waitForViewer();
      expect(
        tester
            .widget<QudsPdfViewer>(find.byType(QudsPdfViewer))
            .controller
            .pageIndex,
        1,
      );
      next = 'content://test/second';
      pending = true;
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(const MethodCall('incoming')),
        null,
      );
      for (var i = 0; i < 60 && find.text('77').evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
      }
      await tester.pumpAndSettle();
      expect(pending, isFalse);
      expect(find.text('77'), findsOneWidget);
      expect(find.byType(QudsPdfViewer), findsNothing);
      expect(jsonDecode(library!)['items'][1]['position']['page'], 1);
    },
  );
}
