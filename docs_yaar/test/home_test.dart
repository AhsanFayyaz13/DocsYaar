import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:docs_yaar/main.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('docsyaar/storage');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  String? library;
  setUp(() {
    library = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'updateLibrary') library = call.arguments as String;
      if (call.method == 'library') return library;
      return null;
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));
  Future<void> home(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 820);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      const RepaintBoundary(key: Key('preview'), child: DocsYaarApp()),
    );
    await tester.pumpAndSettle();
  }

  // 24 x 32 white page with a black bar across rows 3 to 6.
  const scans = {
    'png': 'iVBORw0KGgoAAAANSUhEUgAAABgAAAAgCAAAAAAtNefkAAAAJ0lEQVR42mP8z4AdMDGQKsHCwMCIRfg/GUbhlGCknnNHJUYlCEsAALJWAz/LHeWUAAAAAElFTkSuQmCC',
    'jpg': '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAAgABgBAREA/8QAFwABAQEBAAAAAAAAAAAAAAAAAAYFB//EACcQAAECBAQGAwAAAAAAAAAAAAIAAQMEBQYHERITFBUXISJRVqXS/9oACAEBAAA/AN+9r/xHol3z1OoFpcfTIO3szPLZiLrzhiReQEwvkTk3b0p/qni/8C+nm/2qCyb/AMR63d8jTq/aXAUyNub0zy2YhaMoZEPkZOLZkwt39rsCIiIiIv/Z',
    'webp': 'UklGRjAAAABXRUJQVlA4TCQAAAAvF8AHAA8w//M///MfeFATAAnD6N+JZlx4GSCi/xPQbeTQTwE=',
  };
  for (final format in scans.keys) {
    testWidgets(
      '$format opens read-only from share and Recents with zoom reset',
      (tester) async {
        final bytes = base64Decode(scans[format]!);
        final name = 'scan.${format.toUpperCase()}';
        var incoming = true;
        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'takeIncoming' && incoming) {
            incoming = false;
            return 'content://scan';
          }
          if (call.method == 'reopen') {
            return {
              'source': 'content://scan',
              'name': name,
              'type': format,
              'bytes': bytes,
            };
          }
          if (call.method == 'updateLibrary') {
            library = call.arguments as String;
          }
          return null;
        });
        await tester.pumpWidget(const DocsYaarApp());
        for (final recent in [false, true]) {
          if (recent) await tester.tap(find.text(name));
          final viewer = find.byType(InteractiveViewer);
          for (var i = 0; i < 60; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            final image = find.descendant(
              of: viewer,
              matching: find.byType(RawImage),
            );
            if (image.evaluate().isNotEmpty &&
                tester.widget<RawImage>(image).image != null) {
              break;
            }
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)),
            );
          }
          await tester.pumpAndSettle();
          final image = tester
              .widget<RawImage>(
                find.descendant(of: viewer, matching: find.byType(RawImage)),
              )
              .image!;
          final pixels = await tester.runAsync(
            () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
          );
          expect(pixels!.getUint8((4 * image.width + 12) * 4), lessThan(60));
          expect(
            pixels.getUint8((15 * image.width + 12) * 4),
            greaterThan(200),
          );
          expect(find.text('Edit'), findsNothing);
          final transform = tester
              .widget<InteractiveViewer>(viewer)
              .transformationController!;
          transform.value = Matrix4.diagonal3Values(2, 2, 1);
          await tester.tap(find.byTooltip('Fit image'));
          await tester.pumpAndSettle();
          expect(transform.value.isIdentity(), isTrue);
          await tester.pageBack();
          await tester.pumpAndSettle();
        }
      },
    );
  }
  testWidgets('Failed Office preview routes to Classic once', (tester) async {
    var attempts = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'officeAvailable') return true;
      if (call.method == 'openOffice') {
        attempts++;
        return false;
      }
      return null;
    });
    await home(tester, 390);
    await tester.tap(find.text('Data Structures Assignment'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 500));
    expect(attempts, 1);
    expect(tester.widget<SampleEditor>(find.byType(SampleEditor)).type, 'docx');
    await tester.pumpWidget(const SizedBox());
  });

  for (final ext in ['doc', 'xls', 'ppt']) {
    testWidgets(
      'Legacy $ext opens from share and recent files without a draft',
      (tester) async {
        var pending = true;
        var opens = 0;
        messenger.setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'officeAvailable':
              return true;
            case 'takeIncoming':
              if (!pending) return null;
              pending = false;
              return 'content://fixture';
            case 'reopen':
              return {
                'source': 'content://fixture',
                'name': 'legacy.$ext',
                'type': ext,
                'bytes': Uint8List.fromList([208, 207]),
              };
            case 'openOffice':
              final args = call.arguments as Map;
              expect(args['type'], ext);
              expect(args['source'], isNull);
              expect(args['revision'], isNull);
              opens++;
              return true;
            case 'updateLibrary':
              library = call.arguments as String;
          }
          return null;
        });
        await tester.pumpWidget(const DocsYaarApp());
        for (final target in [1, 2]) {
          if (target == 2) await tester.tap(find.text('legacy.$ext'));
          for (var i = 0; i < 50 && opens < target; i++) {
            await tester.pump(const Duration(milliseconds: 100));
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 25)),
            );
          }
          await tester.pumpAndSettle();
          expect(opens, target);
          expect(find.textContaining('Read only'), findsWidgets);
          expect(find.text('Edit'), findsNothing);
        }
      },
    );
  }

  testWidgets(
    'Office button opens the validated revision and remembers the editor preference',
    (tester) async {
      final opens = <Map>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        switch (call.method) {
          case 'library':
            return library;
          case 'updateLibrary':
            library = call.arguments as String;
            return null;
          case 'officeAvailable':
            return true;
          case 'openOffice':
            opens.add(call.arguments as Map);
            return true;
        }
        return null;
      });
      await home(tester, 390);
      await tester.tap(find.text('Data Structures Assignment'));
      await tester.pumpAndSettle();
      expect(opens.single['key'], 'sample');
      expect(opens.single['type'], 'docx');
      expect(opens.single['source'], isNull);
      expect(opens.single['bytes'], isNotEmpty);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Offline Office editor'));
      await tester.pumpAndSettle();
      expect(library, contains('"useOffice":false'));
      await tester.pumpWidget(const SizedBox());
      await home(tester, 390);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
    },
  );
  testWidgets('Star, filter, search and restore preferences', (tester) async {
    await home(tester, 360);
    await tester.ensureVisible(find.byTooltip('Star Semester Marks'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Star Semester Marks'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Starred'));
    await tester.pumpAndSettle();
    expect(find.text('Semester Marks'), findsOneWidget);
    expect(find.text('ChurnGuard AI'), findsNothing);
    await tester.tap(find.text('Drafts'));
    await tester.pumpAndSettle();
    expect(find.text('Saved drafts will appear here.'), findsOneWidget);
    await tester.tap(find.text('All files'));
    await tester.tap(find.byTooltip('Search files'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'pptx');
    await tester.pumpAndSettle();
    expect(find.text('ChurnGuard AI'), findsOneWidget);
    expect(find.text('Semester Marks'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await home(tester, 320);
    expect(find.byTooltip('Unstar Semester Marks'), findsOneWidget);
    await tester.tap(find.text('Browse'));
    await tester.pumpAndSettle();
    expect(find.text('My files'), findsOneWidget);
  });

  testWidgets('Phone layout and dark mode', (tester) async {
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
    await home(tester, 390);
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

    await capture('light');
    await tester.tap(find.byTooltip('New file'));
    await tester.pumpAndSettle();
    for (final name in templates.keys) {
      expect(find.text(name), findsOneWidget);
    }
    await capture('a3-new');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('My files'))).brightness,
      Brightness.dark,
    );
    await capture('dark');
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text('میری فائلیں'))),
      TextDirection.rtl,
    );
    await capture('urdu');
    await tester.pumpWidget(const SizedBox());
    await home(tester, 320);
    expect(find.text('میری فائلیں'), findsOneWidget);
    await tester.tap(find.byTooltip('ترتیبات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text('My files'))),
      TextDirection.ltr,
    );
  });
}
