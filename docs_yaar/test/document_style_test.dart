import 'dart:ui' as ui;

import 'package:docs_yaar/design.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quds_office_editor/quds_office_editor.dart';

void main() {
  test('paper and slide colors stay neutral across app brightness', () {
    for (final b in Brightness.values) {
      final theme = documentTheme(b);
      expect(theme.pageBackground, Colors.white);
      expect(theme.slideBackground, Colors.white);
      expect(theme.fontFamily, isNull);
      expect(
        (theme.headerFill.computeLuminance() + .05) /
            (theme.headerText.computeLuminance() + .05),
        greaterThan(4.5),
      );
    }
  });
  testWidgets('bundled substitute faces paint bold, italic and Urdu in color', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await OfficeHostFonts.ensureRegistered();
      await registerDocumentFonts();
    });
    const key = Key('swatch');
    Future<List<int>> paint(
      String name,
      String text, {
      bool bold = false,
      bool italic = false,
    }) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 320,
                height: 110,
                child: Text(
                  text,
                  style: TextStyle(
                    fontFamily: name,
                    fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                    fontStyle: italic ? FontStyle.italic : FontStyle.normal,
                    fontSize: 26,
                    color: const Color(0xff186ba2),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(key),
      );
      return (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(
          format: ui.ImageByteFormat.rawRgba,
        );
        image.dispose();
        return bytes!.buffer.asUint8List();
      }))!;
    }

    const text = 'Style 123';
    for (final pair in {
      'Aptos': 'Liberation Sans',
      'Cambria': 'Liberation Serif',
      'Consolas': 'Liberation Mono',
    }.entries) {
      final normal = await paint(pair.key, text);
      final styled = await paint(pair.key, text, bold: true, italic: true);
      expect(styled, isNot(equals(normal)));
      expect(
        styled,
        equals(await paint(pair.value, text, bold: true, italic: true)),
      );
      expect(styled.contains(0xa2), isTrue);
    }
    final urdu = await paint('Noto Nastaliq Urdu', 'پاکستان');
    expect(urdu.contains(0xa2), isTrue);
    expect(urdu, equals(await paint('Jameel Noori Nastaleeq', 'پاکستان')));
  });
}
