part of 'main.dart';

Future<TextTable> _loadText(PickedDocument file, String format) => Isolate.run(
  () => parseText(
    file.bytes,
    format == 'txt' ? 'txt' : file.type,
    delimiter: format.length == 1 ? format : null,
  ),
);

// Use the first letter rather than the app language for mixed-script tables.
final _firstLetter = RegExp(r'\p{L}', unicode: true);
final _rtlLetter = RegExp(
  r'[\p{Script=Arabic}\p{Script=Hebrew}\p{Script=Syriac}\p{Script=Thaana}]',
  unicode: true,
);

TextDirection? _previewDirection(String value) {
  final first = _firstLetter.firstMatch(value)?.group(0);
  if (first == null) return null;
  return _rtlLetter.hasMatch(first) ? TextDirection.rtl : TextDirection.ltr;
}

class _TextReader extends StatefulWidget {
  const _TextReader(this.file);
  final PickedDocument file;
  @override
  State<_TextReader> createState() => _TextReaderState();
}

class _TextReaderState extends State<_TextReader> {
  String format = 'auto';
  late Future<TextTable> data = _loadText(widget.file, format);
  double size = 16;
  bool exporting = false;
  Future<void> convert(TextTable table) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.tr('Save as Excel')),
        content: Text(
          '${table.rows.length} × ${table.columns}\n${context.tr("Create a new XLSX using these columns. All values are kept as text.")}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: Text(context.tr('Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.tr('Save a copy')),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    setState(() => exporting = true);
    String? message;
    try {
      final bytes = await workbookCopy(table);
      if (mounted && await saveCopy('xlsx', widget.file.source, bytes)) {
        message = 'Copy saved. Original unchanged.';
      }
    } on FormatException {
      message = 'Check the table size and cell lengths.';
    } on Exception {
      message = 'Copy failed';
    } finally {
      if (mounted) {
        setState(() => exporting = false);
        if (message != null) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(context.tr(message))));
        }
      }
    }
  }

  Widget section(String label, TextStyle style) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      header: true,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
        decoration: BoxDecoration(
          color: colors.secondaryContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: SelectableText(
          label,
          textDirection: _previewDirection(label),
          style: style.copyWith(
            fontSize: size * 1.15,
            fontWeight: FontWeight.bold,
            color: colors.onSecondaryContainer,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final preview = openDocumentFormats.contains(widget.file.type);
    final plain = isPlainPreview(widget.file.type) || format == 'txt';
    final style = TextStyle(
      fontSize: size,
      height: 1.65,
      color: colors.onSurface,
      fontFamilyFallback: const [
        'Noto Naskh Arabic',
        'Nastaliq',
        'Noto Color Emoji',
      ],
    );
    return Scaffold(
      backgroundColor: colors.surface,
      bottomNavigationBar: plain || preview
          ? null
          : FutureBuilder<TextTable>(
              key: ValueKey(format),
              future: data,
              builder: (context, state) {
                if (!state.hasData ||
                    state.connectionState != ConnectionState.done) {
                  return const SizedBox.shrink();
                }
                return SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: FilledButton.tonalIcon(
                      onPressed: exporting
                          ? null
                          : () => convert(state.requireData),
                      icon: const Icon(Icons.table_chart_outlined),
                      label: Text(context.tr('Save as Excel')),
                    ),
                  ),
                );
              },
            ),
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.file.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16),
            ),
            Text(
              context.tr(preview ? 'Read only · Text preview' : 'Read only'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          if (!preview && widget.file.type != 'txt')
            PopupMenuButton<String>(
              tooltip: context.tr('View as'),
              icon: const Icon(Icons.table_view_outlined),
              initialValue: format,
              onSelected: (value) {
                if (value == format) return;
                setState(() {
                  format = value;
                  data = _loadText(widget.file, value);
                });
              },
              itemBuilder: (_) => [
                for (final option in const {
                  'auto': 'Automatic',
                  ',': 'Comma',
                  ';': 'Semicolon',
                  '\t': 'Tab',
                  '|': 'Vertical bar',
                  'txt': 'Plain text',
                }.entries)
                  PopupMenuItem(
                    value: option.key,
                    child: Text(context.tr(option.value)),
                  ),
              ],
            ),
          PopupMenuButton<double>(
            tooltip: context.tr('Text size'),
            icon: const Icon(Icons.text_fields),
            initialValue: size,
            onSelected: (value) => setState(() => size = value),
            itemBuilder: (_) => [
              for (final value in [14, 16, 20, 24])
                PopupMenuItem(
                  value: value.toDouble(),
                  child: Text(
                    '$value',
                    style: TextStyle(fontSize: value.toDouble()),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<TextTable>(
          key: ValueKey(format),
          future: data,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              final error = snapshot.error;
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    context.tr(
                      error is FormatException &&
                              error.message == 'Preview limit'
                          ? 'Preview limit reached. Try a smaller file.'
                          : 'Check the separators and quotes, or save as UTF-8.',
                    ),
                  ),
                ),
              );
            }
            final table = snapshot.data;
            if (table == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (plain) {
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: table.rows.length,
                itemBuilder: (_, i) => widget.file.headings.contains(i)
                    ? section(table.rows[i].first, style)
                    : SelectableText(
                        table.rows[i].first,
                        style: style,
                        textDirection: _previewDirection(table.rows[i].first),
                      ),
              );
            }
            return LayoutBuilder(
              builder: (context, bounds) {
                final width = ((bounds.maxWidth - 60) / table.columns).clamp(
                  size * 9,
                  double.infinity,
                );
                return Scrollbar(
                  notificationPredicate: (n) =>
                      n.metrics.axis == Axis.horizontal,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SizedBox(
                      width: 60 + width * table.columns,
                      child: ListView.builder(
                        itemCount: table.rows.length,
                        itemBuilder: (_, i) {
                          final row = table.rows[i];
                          if (widget.file.headings.contains(i)) {
                            return section(row.first, style);
                          }
                          return DecoratedBox(
                            decoration: BoxDecoration(
                              color: i.isEven
                                  ? colors.surface
                                  : colors.surfaceContainerLow,
                              border: Border(
                                bottom: BorderSide(
                                  color: colors.outlineVariant,
                                ),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 60,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    child: Text(
                                      (widget.file.rowNumbers.elementAtOrNull(
                                                i,
                                              ) ??
                                              i + 1)
                                          .toString(),
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: colors.primary,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                                for (final value in row)
                                  SizedBox(
                                    width: width,
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        border: BorderDirectional(
                                          start: BorderSide(
                                            color: colors.outlineVariant,
                                          ),
                                        ),
                                      ),
                                      child: SelectableText(
                                        value,
                                        textDirection: _previewDirection(value),
                                        style: style,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
