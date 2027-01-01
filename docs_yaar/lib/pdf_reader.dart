part of 'main.dart';

// Image and embedded font decoding can finish after the page grid closes.
// Ignore late repaint requests once this thumbnail has been disposed.
class ReaderThumbnail extends PdfPageThumb {
  const ReaderThumbnail({super.key, required super.list, super.selected});

  @override
  RenderPdfPageThumb createRenderObject(BuildContext context) =>
      _ReaderThumbnailRender(list: list, selected: selected, annots: annots);
}

class _ReaderThumbnailRender extends RenderPdfPageThumb {
  _ReaderThumbnailRender({
    required super.list,
    required super.selected,
    required super.annots,
  });

  bool _disposed = false;

  @override
  void markNeedsPaint() {
    if (!_disposed) super.markNeedsPaint();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

// Quds handles direct /Contents arrays, but treats an indirect array as
// a single stream. Resolve only that case while constructing the display list.
Future<PdfViewerController> openReaderPdf(Uint8List bytes) async {
  final (file, lists) = await Isolate.run(() {
    final file = PdfFile.open(bytes);
    final lists = <PdfDisplayList>[];
    for (var i = 0; i < file.pageCount; i++) {
      final page = file.pageDict(i);
      final contents = page['Contents'];
      if (contents is PdfCosRef) {
        final resolved = file.store.deref(contents);
        if (resolved is PdfCosArray) {
          page['Contents'] = resolved;
          try {
            lists.add(file.displayList(i));
          } finally {
            page['Contents'] = contents;
          }
          continue;
        }
      }
      lists.add(file.displayList(i));
    }
    if (lists.isEmpty) throw const FormatException('Empty PDF');
    return (file, lists);
  });
  return PdfViewerController(file: file, lists: lists);
}

class PdfReader extends StatefulWidget {
  const PdfReader({
    super.key,
    required this.document,
    required this.initialPage,
    required this.onPage,
  });
  final PickedDocument document;
  final int initialPage;
  final ValueChanged<int> onPage;

  @override
  State<PdfReader> createState() => _PdfReaderState();
}

class _PdfReaderState extends State<PdfReader> {
  PdfViewerController? pdf;
  late final options = PdfViewerOptions(
    defaultPage: widget.initialPage,
    preventLinkNavigation: true,
  );
  bool failed = false;
  bool searching = false;
  bool reading = false;
  String query = '';
  double startScale = 1;
  int? lastPage;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final c = await openReaderPdf(widget.document.bytes);
      if (!mounted) {
        c.dispose();
        return;
      }
      c.goToPage(widget.initialPage);
      c.config = c.config.copyWith(
        theme: documentTheme(Theme.of(context).brightness),
      );
      setState(() => pdf = c);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  @override
  void dispose() {
    pdf?.dispose();
    super.dispose();
  }

  Future<void> thumbnails(PdfViewerController c) async {
    final page = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        child: GridView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 160,
            childAspectRatio: .68,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
          ),
          itemCount: c.pageCount,
          itemBuilder: (_, i) => InkWell(
            onTap: () => Navigator.pop(sheet, i),
            child: Column(
              children: [
                Expanded(
                  child: ReaderThumbnail(
                    list: c.lists[i],
                    selected: i == c.pageIndex,
                  ),
                ),
                Text('${i + 1}'),
              ],
            ),
          ),
        ),
      ),
    );
    if (mounted && page != null) c.goToPage(page);
  }

  Future<void> jumpToPage(PdfViewerController c) async {
    final page = await _pickPage(context, c.pageCount);
    if (mounted && page != null) c.goToPage(page);
  }

  Widget tools(PdfViewerController c) => ListenableBuilder(
    listenable: c,
    builder: (context, _) {
      final count = c.findMarks.length;
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (searching)
            Row(
              children: [
                Expanded(
                  child: Text(
                    query.isNotEmpty && count == 0
                        ? context.tr('No matches')
                        : '${c.findIndex + 1} / $count',
                    textAlign: TextAlign.center,
                  ),
                ),
                IconButton(
                  tooltip: context.tr('Previous'),
                  onPressed: count == 0 ? null : c.findPrevious,
                  icon: const Icon(Icons.keyboard_arrow_up),
                ),
                IconButton(
                  tooltip: context.tr('Next'),
                  onPressed: count == 0 ? null : c.findNext,
                  icon: const Icon(Icons.keyboard_arrow_down),
                ),
              ],
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              IconButton(
                tooltip: context.tr('Pages'),
                onPressed: () => thumbnails(c),
                icon: const Icon(Icons.grid_view_rounded),
              ),
              IconButton(
                tooltip: context.tr('Zoom out'),
                onPressed: () => c.zoomBy(.8),
                icon: const Icon(Icons.remove),
              ),
              Flexible(
                child: Tooltip(
                  message: context.tr('Go to page'),
                  child: TextButton(
                    onPressed: () => jumpToPage(c),
                    child: FittedBox(
                      child: Text('${c.pageIndex + 1} / ${c.pageCount}'),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: context.tr('Zoom in'),
                onPressed: () => c.zoomBy(1.25),
                icon: const Icon(Icons.add),
              ),
              IconButton(
                tooltip: context.tr('Fit width'),
                onPressed: c.fitVisibleWidth,
                icon: const Icon(Icons.fit_screen_outlined),
              ),
            ],
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final c = pdf;
    return PopScope(
      canPop: !reading && !searching,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (reading) {
          setState(() => reading = false);
        } else if (searching) {
          toggleSearch(c!);
        }
      },
      child: Scaffold(
        appBar: reading
            ? null
            : AppBar(
                titleSpacing: 0,
                title: searching && c != null
                    ? TextField(
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: context.tr('Search PDF'),
                        ),
                        onChanged: (text) {
                          query = text;
                          c.find(text);
                        },
                        onSubmitted: (_) => FocusScope.of(context).unfocus(),
                      )
                    : Text(
                        widget.document.name,
                        style: const TextStyle(fontSize: 16),
                        overflow: TextOverflow.ellipsis,
                      ),
                actions: [
                  if (c != null && !searching)
                    IconButton(
                      tooltip: context.tr('Reading mode'),
                      icon: const Icon(Icons.fullscreen),
                      onPressed: () => setState(() => reading = true),
                    ),
                  if (c != null && !searching)
                    PopupMenuButton<String>(
                      tooltip: context.tr('File actions'),
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'share',
                          child: Text(context.tr('Share')),
                        ),
                        PopupMenuItem(
                          value: 'print',
                          child: Text(context.tr('Print')),
                        ),
                      ],
                      onSelected: (action) async {
                        try {
                          await sendFile(action, 'pdf', widget.document.bytes);
                        } on PlatformException catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  e.message ?? 'File action failed',
                                ),
                              ),
                            );
                          }
                        }
                      },
                    ),
                  if (c != null)
                    IconButton(
                      tooltip: context.tr('Search PDF'),
                      onPressed: () => toggleSearch(c),
                      icon: Icon(searching ? Icons.close : Icons.search),
                    ),
                ],
              ),
        body: SafeArea(
          child: c == null
              ? Center(
                  child: failed
                      ? Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            context.tr(
                              'Cannot open this PDF. It may be damaged or password protected.',
                            ),
                          ),
                        )
                      : const CircularProgressIndicator(),
                )
              : Column(
                  children: [
                    Expanded(
                      child: ClipRect(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: reading
                              ? () => setState(() => reading = false)
                              : null,
                          onScaleStart: (_) => startScale = c.viewport.scale,
                          onScaleUpdate: (g) {
                            final v = c.viewport;
                            c.setScale(
                              startScale * g.scale,
                              focal: g.localFocalPoint,
                              animate: false,
                            );
                            v.pan(-g.focalPointDelta);
                            v.clampTo(
                              content: PdfPageLayout.contentSize(
                                c.lists,
                                v.scale,
                              ),
                              view: v.extent,
                            );
                            c.viewportChanged();
                          },
                          child: IgnorePointer(
                            child: QudsPdfViewer(
                              controller: c,
                              options: options,
                              onPageChanged: (page, total) {
                                if (lastPage != page) {
                                  lastPage = page;
                                  widget.onPage(page);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (!reading) tools(c),
                  ],
                ),
        ),
      ),
    );
  }

  void toggleSearch(PdfViewerController c) {
    setState(() => searching = !searching);
    if (!searching) {
      query = '';
      c.find('');
    }
  }
}
