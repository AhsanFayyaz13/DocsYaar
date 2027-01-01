part of 'sample_preservation.dart';

// Quds consumes literal Word run colors and tints spreadsheet channels
// independently. Resolve only the working copy. Keep the source for strict save.
Future<(Uint8List, int?)> displayCopy(String type, Uint8List input) async {
  final result = await _displayData(type, input);
  return (result.$1, result.$2);
}

Future<(Uint8List, int?, List<_AnchorHint?>)> _displayData(
  String type,
  Uint8List input,
) {
  return Isolate.run(() {
    final unchanged = (input, null, <_AnchorHint?>[]);
    try {
      final package = _Package(input);
      final word = type == 'docx';
      final path = word ? 'word/document.xml' : 'xl/styles.xml';
      if (!package.zip.fileNames.contains(path)) return unchanged;
      final raw = package.zip.read(path);
      // Avoid constructing a second large XML tree on memory-constrained phones.
      if (raw.length > 4 * 1024 * 1024) return unchanged;
      final source = utf8.decode(raw);
      if (!word && !source.contains('tint=')) {
        return unchanged;
      }
      final doc = word ? _wordXml(source) : XmlDocument.parse(source);
      final hints = word && source.contains('positionV')
          ? _pictureHints(doc.root?.firstChild('body'))
          : <_AnchorHint?>[];
      int? background;
      if (word) {
        final (scheme, mapping, fontScheme) = _loadWordTheme(package);
        final bg = doc.root?.firstChild('background');
        final paper = bg == null
            ? null
            : (_resolveWordThemeColor(bg, scheme, mapping) ??
                  bg.getAttribute('color'));
        background = paper != null && _rgb.hasMatch(paper)
            ? int.parse(paper, radix: 16)
            : null;
        for (final part
            in package.zip.fileNames
                .where(
                  (p) => RegExp(r'^word/(header|footer)\d+\.xml$').hasMatch(p),
                )
                .take(12)) {
          final rawBand = package.zip.read(part);
          if (rawBand.length > 512 * 1024) continue;
          final band = _wordXml(utf8.decode(rawBand));
          if (_wordDisplay(package, band.root!, scheme, mapping, fontScheme)) {
            package.write(part, band);
          }
        }
        if (_wordDisplay(package, doc.root!, scheme, mapping, fontScheme)) {
          package.write(path, doc);
        }
      } else if (_sheetColors(package, doc.root!)) {
        package.write(path, doc);
      }
      if (package.changes.isEmpty) return (input, background, hints);
      if ((package.changes[path]?.length ?? 0) > raw.length + 2 * 1024 * 1024) {
        return unchanged;
      }
      return (package.finish(), background, hints);
    } on Exception {
      // Optional styles should never prevent the normal importer from opening a file.
      return unchanged;
    }
  });
}

String _tint(String rgb, double amount) {
  final hsl = HSLColor.fromColor(Color(0xff000000 | int.parse(rgb, radix: 16)));
  final light = hsl.lightness;
  final adjusted = amount < 0
      ? light * (1 + amount)
      : light + (1 - light) * amount;
  return hsl
      .withLightness(adjusted.clamp(0, 1))
      .toColor()
      .toARGB32()
      .toRadixString(16)
      .substring(2)
      .toUpperCase();
}

bool _sheetColors(_Package package, XmlElement root) {
  const path = 'xl/theme/theme1.xml';
  final scheme = package.zip.fileNames.contains(path)
      ? SmlStyleSheet.parseTheme(utf8.decode(package.zip.read(path)))
      : <String>[];
  var changed = false;
  for (final color in [
    for (final font
        in root.firstChild('fonts')?.childrenNamed('font') ?? <XmlElement>[])
      font.firstChild('color'),
    for (final fill
        in root.firstChild('fills')?.childrenNamed('fill') ?? <XmlElement>[])
      fill.firstChild('patternFill')?.firstChild('fgColor'),
  ].whereType<XmlElement>()) {
    final tint = double.tryParse(color.getAttribute('tint') ?? '');
    if (tint == null || !tint.isFinite || tint.abs() > 1 || tint == 0) continue;
    final rgb = SmlStyleSheet.resolveColor(
      rgb: color.getAttribute('rgb'),
      theme: color.getAttribute('theme'),
      indexed: color.getAttribute('indexed'),
      themeColors: scheme,
    );
    if (!_rgb.hasMatch(rgb)) continue;
    color
      ..setAttribute('rgb', 'FF${_tint(rgb, tint)}')
      ..removeAttribute('theme')
      ..removeAttribute('indexed')
      ..removeAttribute('tint');
    changed = true;
  }
  return changed;
}

final _rgb = RegExp(r'^[a-fA-F0-9]{6}$');
const _wordNs = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';

// Quds misses page breaks nested inside a run. Map a leading break onto
// the existing paragraph without splitting it or changing paragraph indexes.
bool _leadingPageBreak(XmlElement paragraph) {
  for (final node in paragraph.childElements) {
    if (node.localName == 'pPr' || node.localName == 'bookmarkStart') continue;
    if (node.localName != 'r' || node.namespaceUri != _wordNs) return false;
    for (final inline in node.childElements) {
      if (inline.localName == 'rPr') continue;
      return inline.localName == 'br' &&
          inline.namespaceUri == _wordNs &&
          inline.getAttribute('type') == 'page';
    }
  }
  return false;
}

// Return a trailing page-break element if it is the last non-rPr content in
// the paragraph's final run (e.g. cover-page date followed by a page break).
XmlElement? _trailingPageBreak(XmlElement paragraph) {
  for (final node in paragraph.childElements.toList().reversed) {
    if (node.localName == 'bookmarkEnd') continue;
    if (node.localName != 'r' || node.namespaceUri != _wordNs) return null;
    for (final inline in node.childElements.toList().reversed) {
      if (inline.localName == 'rPr') continue;
      if (inline.localName == 'br' &&
          inline.namespaceUri == _wordNs &&
          inline.getAttribute('type') == 'page') {
        return inline;
      }
      return null;
    }
  }
  return null;
}

bool _ensurePageBreakBefore(XmlElement p) {
  final props =
      p.firstChild('pPr') ??
      XmlElement(localName: 'pPr', prefix: p.prefix, namespaceUri: _wordNs);
  if (props.firstChild('pageBreakBefore') != null) return false;
  if (props.parent == null) p.children.insert(0, props..parent = p);
  props.addChild(
    XmlElement(
      localName: 'pageBreakBefore',
      prefix: p.prefix,
      namespaceUri: _wordNs,
    ),
  );
  return true;
}

// A section ends at its sectPr. Work backwards so a picture uses the margins
// of its own section. Word page dimensions are twips, drawing offsets are EMUs.
bool _alignPictures(XmlElement body) {
  var section = body.firstChild('sectPr');
  var changed = false;
  for (final p in body.childrenNamed('p').reversed) {
    section = p.firstChild('pPr')?.firstChild('sectPr') ?? section;
    final width = int.tryParse(
      section?.firstChild('pgSz')?.getAttribute('w') ?? '',
    );
    if (width == null || width <= 0 || width > 31680) continue;
    final margins = section?.firstChild('pgMar');
    for (final run in p.childrenNamed('r')) {
      for (final drawing in run.childrenNamed('drawing')) {
        final anchor = drawing.firstChild('anchor');
        if (anchor == null ||
            anchor
                    .firstChild('graphic')
                    ?.firstChild('graphicData')
                    ?.firstChild('pic') ==
                null) {
          continue;
        }
        final absolute = anchor.firstChild('wrapNone') != null;
        if (absolute) {
          final v = anchor.firstChild('positionV');
          final origin = v?.getAttribute('relativeFrom');
          final align = v?.firstChild('align');
          final offset = v?.firstChild('posOffset');
          final height = int.tryParse(
            section?.firstChild('pgSz')?.getAttribute('h') ?? '',
          );
          final cy = int.tryParse(
            anchor.firstChild('extent')?.getAttribute('cy') ?? '',
          );
          if (v != null &&
              height != null &&
              height > 0 &&
              height <= 31680 &&
              cy != null &&
              cy > 0 &&
              (origin == 'margin' || origin == 'page')) {
            final top = origin == 'margin'
                ? int.tryParse(margins?.getAttribute('top') ?? '')
                : 0;
            final bottom = origin == 'margin'
                ? int.tryParse(margins?.getAttribute('bottom') ?? '')
                : 0;
            final node = align ?? offset;
            if (top != null && bottom != null && node != null) {
              final start = top * 635;
              final end = (height - bottom) * 635 - cy;
              final delta = int.tryParse(offset?.text ?? '');
              final y = switch (align?.text.trim()) {
                'top' => start,
                'center' => (start + end) ~/ 2,
                'bottom' => end,
                null when origin == 'margin' && delta != null => start + delta,
                _ => null,
              };
              if (y != null && end >= start) {
                node
                  ..localName = 'posOffset'
                  ..text = '$y';
                v.setAttribute('relativeFrom', 'page');
                changed = true;
              }
            }
          }
        }
        final h = anchor.firstChild('positionH');
        final align = h?.firstChild('align');
        final origin = h?.getAttribute('relativeFrom');
        final size = int.tryParse(
          anchor.firstChild('extent')?.getAttribute('cx') ?? '',
        );
        final existing = h?.firstChild('posOffset');
        final dx = int.tryParse(existing?.text ?? '');
        final margin = int.tryParse(margins?.getAttribute('left') ?? '');
        if (h != null &&
            existing != null &&
            dx != null &&
            margin != null &&
            ((absolute && origin == 'margin') ||
                (!absolute && origin == 'page'))) {
          existing.text = '${dx + (absolute ? margin : -margin) * 635}';
          h.setAttribute('relativeFrom', absolute ? 'page' : 'margin');
          changed = true;
        }
        if (h == null ||
            align == null ||
            size == null ||
            size <= 0 ||
            !const {'margin', 'page'}.contains(origin)) {
          continue;
        }
        final left = int.tryParse(margins?.getAttribute('left') ?? '0') ?? 0;
        final right = int.tryParse(margins?.getAttribute('right') ?? '0') ?? 0;
        final start = origin == 'margin' ? left * 635 : 0;
        final end = (width - (origin == 'margin' ? right : 0)) * 635 - size;
        if (end < start) continue;
        final x = switch (align.text.trim()) {
          'left' => start,
          'center' => (start + end) ~/ 2,
          'right' => end,
          _ => null,
        };
        if (x == null) continue;
        align
          ..localName = 'posOffset'
          ..text = '${absolute ? x : x - left * 635}';
        h.setAttribute('relativeFrom', absolute ? 'page' : 'margin');
        changed = true;
      }
    }
  }
  return changed;
}

(XmlElement?, XmlElement?, XmlElement?) _loadWordTheme(_Package package) {
  final files = package.zip.fileNames.toSet();
  final elements = files.contains('word/theme/theme1.xml')
      ? package.read('word/theme/theme1.xml').root?.firstChild('themeElements')
      : null;
  final mapping = files.contains('word/settings.xml')
      ? package.read('word/settings.xml').root?.firstChild('clrSchemeMapping')
      : null;
  return (
    elements?.firstChild('clrScheme'),
    mapping,
    elements?.firstChild('fontScheme'),
  );
}

String? _resolveWordThemeColor(
  XmlElement element,
  XmlElement? scheme,
  XmlElement? mapping,
) {
  final theme = element.getAttribute('themeColor');
  if (theme == null || scheme == null) return null;
  const names = {
    'dark1': 'dk1',
    'dark2': 'dk2',
    'light1': 'lt1',
    'light2': 'lt2',
    'hyperlink': 'hlink',
    'followedHyperlink': 'folHlink',
  };
  const aliases = {
    'text1': 't1',
    'text2': 't2',
    'background1': 'bg1',
    'background2': 'bg2',
  };
  final mapped = mapping?.getAttribute(aliases[theme] ?? theme) ?? theme;
  final slot = scheme.firstChild(names[mapped] ?? mapped);
  final rgb =
      slot?.firstChild('srgbClr')?.getAttribute('val') ??
      slot?.firstChild('sysClr')?.getAttribute('lastClr');
  if (rgb == null || !_rgb.hasMatch(rgb)) return null;
  final tint = element.getAttribute('themeTint');
  final shade = element.getAttribute('themeShade');
  final factor = int.tryParse(tint ?? shade ?? 'FF', radix: 16);
  if (factor == null || factor < 0 || factor > 255) return null;
  return _tint(rgb, tint == null ? factor / 255 - 1 : 1 - factor / 255);
}

bool _wordDisplay(
  _Package package,
  XmlElement root,
  XmlElement? scheme,
  XmlElement? mapping,
  XmlElement? fontScheme,
) {
  var changed = false;
  final body = root.firstChild('body');
  if (body != null) {
    changed = _alignPictures(body);
    final children = body.childElements.toList();
    for (var i = 0; i < children.length; i++) {
      final p = children[i];
      if (p.localName != 'p' || p.namespaceUri != _wordNs) continue;
      if (_leadingPageBreak(p)) {
        if (_ensurePageBreakBefore(p)) changed = true;
      } else {
        final trailing = _trailingPageBreak(p);
        if (trailing != null && i + 1 < children.length) {
          final next = children[i + 1];
          if (next.localName == 'p' && next.namespaceUri == _wordNs) {
            if (_ensurePageBreakBefore(next)) changed = true;
            trailing.parent?.children.remove(trailing);
            changed = true;
          }
        }
      }
    }
  }
  final files = package.zip.fileNames.toSet();
  final styles = files.contains('word/styles.xml')
      ? package.read('word/styles.xml').root?.childrenNamed('style')
      : null;
  final byId = {
    for (final style in styles ?? <XmlElement>[])
      if (style.getAttribute('type') == 'character' &&
          style.getAttribute('styleId') != null)
        style.getAttribute('styleId')!: style,
  };
  final pending = [root];
  var additions = 0;
  while (pending.isNotEmpty) {
    final element = pending.removeLast();
    pending.addAll(element.childElements);
    if (element.localName != 'rPr' || element.namespaceUri != _wordNs) continue;
    var id = element.firstChild('rStyle')?.getAttribute('val');
    final seen = <String>{};
    while (id != null && seen.length < 24 && seen.add(id)) {
      final style = byId[id];
      if (style == null) break;
      final inherited = style.firstChild('rPr');
      if (inherited != null) {
        for (final property in inherited.childElements) {
          if (!const {
                'b',
                'i',
                'u',
                'color',
                'highlight',
                'rFonts',
                'sz',
              }.contains(property.localName) ||
              element.firstChild(property.localName) != null ||
              property.childElements.isNotEmpty) {
            continue;
          }
          if (++additions > 20000) return false;
          element.addChild(property.copy());
          changed = true;
        }
      }
      id = style.firstChild('basedOn')?.getAttribute('val');
    }
    final fonts = element.firstChild('rFonts');
    if (fonts != null && fontScheme != null) {
      // Quds reads literal ascii/cs values. Resolve theme references only
      // in the display package, keeping unknown script choices intact.
      for (final slot in ['ascii', 'cs']) {
        final key = slot == 'ascii'
            ? fonts.getAttribute('asciiTheme') ??
                  fonts.getAttribute('hAnsiTheme')
            : fonts.getAttribute('cstheme') ?? fonts.getAttribute('csTheme');
        final group = switch (key) {
          'majorAscii' || 'majorHAnsi' || 'majorBidi' => 'majorFont',
          'minorAscii' || 'minorHAnsi' || 'minorBidi' => 'minorFont',
          _ => null,
        };
        if (group == null) continue;
        final family = fontScheme
            .firstChild(group)
            ?.firstChild(slot == 'ascii' ? 'latin' : 'cs')
            ?.getAttribute('typeface')
            ?.trim();
        if (family == null ||
            family.isEmpty ||
            family.length > 128 ||
            family == fonts.getAttribute(slot)) {
          continue;
        }
        fonts.setAttribute(
          slot,
          family,
          prefix: fonts.prefix,
          namespaceUri: _wordNs,
        );
        changed = true;
      }
    }
    final color = element.firstChild('color');
    if (color == null) continue;
    final resolved = _resolveWordThemeColor(color, scheme, mapping);
    if (resolved != null && color.getAttribute('val') != resolved) {
      color.setAttribute(
        'val',
        resolved,
        prefix: color.prefix,
        namespaceUri: _wordNs,
      );
      changed = true;
    }
  }
  return changed;
}
