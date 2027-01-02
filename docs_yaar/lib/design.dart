import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:quds_office_editor/quds_office_editor.dart' show OfficeTheme;

// Keep document paper and automatic text colors independent of the app chrome.
// Leave fontFamily unset so Quds can choose its script-specific fallback.
OfficeTheme documentTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  return OfficeTheme.light.copyWith(
    canvasBackground: dark ? const Color(0xff15221f) : const Color(0xffe3ebe8),
    pageBorder: dark ? const Color(0xff758580) : const Color(0xffacbbb6),
    headerFill: const Color(0xffe7f2ed),
    headerText: const Color(0xff153d32),
    gridLine: const Color(0xffc6d3ce),
    selectionFill: const Color(0x29126855),
    selectionStroke: evergreen,
    focusRing: evergreen,
  );
}

// Reuse the bundled faces for common missing families. Do not rewrite font
// names in the file or replace fonts embedded under PDF-specific names.
Future<void> registerDocumentFonts() async {
  const families = {
    'LiberationSans': ['Aptos', 'Aptos Display', 'Verdana', 'Tahoma'],
    'LiberationSerif': ['Cambria', 'Garamond'],
    'LiberationMono': ['Consolas'],
  };
  for (final group in families.entries) {
    final faces = [
      for (final variant in ['Regular', 'Bold', 'Italic', 'BoldItalic'])
        rootBundle.load(
          'packages/quds_office_editor/fonts/${group.key}-$variant.ttf',
        ),
    ];
    for (final name in group.value) {
      final loader = FontLoader(name);
      faces.forEach(loader.addFont);
      await loader.load();
    }
  }
  final nastaliq = rootBundle.load('fonts/NotoNastaliqUrdu.ttf');
  for (final name in ['Noto Nastaliq Urdu', 'Jameel Noori Nastaleeq']) {
    await (FontLoader(name)..addFont(nastaliq)).load();
  }
}

const evergreen = Color(0xff104e44);
const amber = Color(0xffffb450);

ThemeData officeTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final colors =
      ColorScheme.fromSeed(
        seedColor: evergreen,
        brightness: brightness,
      ).copyWith(
        surface: dark ? const Color(0xff192623) : Colors.white,
        primary: dark ? const Color(0xff95e0c4) : evergreen,
      );
  return ThemeData(
    useMaterial3: true,
    fontFamilyFallback: const ['Nastaliq'],
    colorScheme: colors,
    scaffoldBackgroundColor: dark
        ? const Color(0xff101a18)
        : const Color(0xfff6f7f4),
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      scrolledUnderElevation: 0,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

class PaperIcon extends StatelessWidget {
  const PaperIcon(this.type, {super.key});
  final String type;
  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (type) {
      'pdf' => (const Color(0xffc53a37), Icons.picture_as_pdf_outlined),
      'docx' || 'doc' || 'odt' => (const Color(0xff306cda), Icons.subject_rounded),
      'xlsx' ||
      'xls' ||
      'ods' ||
      'csv' ||
      'tsv' => (const Color(0xff17805d), Icons.grid_on_rounded),
      'txt' || 'rtf' => (const Color(0xff506480), Icons.notes_rounded),
      'jpg' || 'png' || 'webp' => (const Color(0xff7944ab), Icons.photo_outlined),
      _ => (const Color(0xffd45a34), Icons.pie_chart_rounded),
    };
    return Container(
      width: 48,
      height: 52,
      decoration: BoxDecoration(
        color: color.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(14),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 28,
        height: 34,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Icon(icon, size: 20, color: Colors.white),
      ),
    );
  }
}

// Draw the folder at any density without bundling illustration assets.
class FolderArt extends CustomPainter {
  const FolderArt();
  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 160, size.height / 160);
    void block(double x, double y, double w, double h, double r, Color color) {
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        Paint()..color = color,
      );
    }

    void star(double x, double y, double r, Color color) {
      final p = Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x, y, x + r, y)
        ..quadraticBezierTo(x, y, x, y + r)
        ..quadraticBezierTo(x, y, x - r, y)
        ..quadraticBezierTo(x, y, x, y - r);
      c.drawPath(p, Paint()..color = color);
    }

    const mint = Color(0xffa8efd0);
    c.drawCircle(
      const Offset(96, 88),
      68,
      Paint()..color = const Color(0xff226456),
    );
    for (final r in [78.0, 89.0]) {
      c.drawCircle(
        const Offset(96, 88),
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = const Color(0x3345bb98),
      );
    }
    c.save();
    c.translate(18, 49);
    c.rotate(-.14);
    block(1, 12, 114, 91, 10, const Color(0xff093c35));
    block(0, 0, 52, 37, 9, const Color(0xffe1833f));
    block(0, 10, 111, 87, 9, const Color(0xffe1833f));
    c.save();
    c.translate(39, -20);
    c.rotate(.31);
    block(0, 0, 67, 86, 7, mint);
    for (int i = 0; i < 3; i++) {
      block(10, 11 + i * 10, 44, 4, 2, evergreen);
    }
    c.restore();
    c.save();
    c.translate(12, -13);
    c.rotate(-.055);
    block(0, 0, 65, 87, 6, const Color(0xfffff9e9));
    block(9, 10, 23, 5, 2, evergreen);
    for (int i = 0; i < 3; i++) {
      block(9, 22 + i * 8, i == 2 ? 29 : 46, 3, 2, const Color(0xff96baad));
    }
    c.restore();
    c.drawPath(
      Path()
        ..moveTo(0, 38)
        ..quadraticBezierTo(0, 30, 8, 30)
        ..lineTo(46, 30)
        ..lineTo(57, 23)
        ..lineTo(117, 23)
        ..quadraticBezierTo(125, 23, 123, 33)
        ..lineTo(113, 89)
        ..quadraticBezierTo(112, 97, 103, 97)
        ..lineTo(10, 97)
        ..quadraticBezierTo(0, 97, 0, 87)
        ..close(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xffffd77d), amber],
        ).createShader(const Rect.fromLTWH(0, 23, 123, 74)),
    );
    block(13, 46, 33, 6, 3, const Color(0xffed9440));
    c.restore();
    star(16, 29, 10, mint);
    star(127, 13, 7, amber);
    star(139, 123, 13, Colors.white);
  }

  @override
  bool shouldRepaint(FolderArt oldDelegate) => false;
}
