part of 'main.dart';

const _storage = MethodChannel('docsyaar/storage');

class DocsYaarApp extends StatefulWidget {
  const DocsYaarApp({super.key});
  @override
  State<DocsYaarApp> createState() => _AppState();
}

class _AppState extends State<DocsYaarApp> {
  ThemeMode theme = ThemeMode.system;
  bool urdu = false;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: appName,
    locale: Locale(urdu ? 'ur' : 'en'),
    supportedLocales: const [Locale('en'), Locale('ur')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    theme: officeTheme(Brightness.light),
    darkTheme: officeTheme(Brightness.dark),
    themeMode: theme,
    home: _Home(
      onLanguage: (value) => setState(() => urdu = value),
      onTheme: (mode) => setState(() => theme = mode),
    ),
  );
}

class _Entry {
  _Entry(this.name, this.type, {this.source, this.identity, this.star = false});
  final String name, type;
  final String? source, identity;
  bool star;
  bool draft = false;
  Map<String, dynamic>? position;
  String get id => source ?? type;
  Map<String, dynamic> toJson() => {
    'name': name,
    'type': type,
    'source': source,
    'identity': identity,
    'star': star,
    'position': position,
  };
  factory _Entry.fromJson(Map<String, dynamic> item) => _Entry(
    item['name'],
    item['type'],
    source: item['source'],
    identity: item['identity'],
    star: item['star'],
  )..position = item['position'];
}

class _Home extends StatefulWidget {
  const _Home({required this.onTheme, required this.onLanguage});
  final ValueChanged<bool> onLanguage;
  final ValueChanged<ThemeMode> onTheme;
  @override
  State<_Home> createState() => _HomeState();
}

class _HomeState extends State<_Home> {
  List<_Entry> entries = [
    _Entry('Data Structures Assignment', 'docx'),
    _Entry('Semester Marks', 'xlsx'),
    _Entry('ChurnGuard AI', 'pptx'),
  ];
  final query = TextEditingController();
  int tab = 0;
  bool loading = true;
  MaterialPageRoute<void>? preview;
  bool searching = false;
  bool officeAvailable = false;
  bool useOffice = true;
  ThemeMode mode = ThemeMode.system;
  bool urdu = false;
  @override
  void initState() {
    super.initState();
    _storage.setMethodCallHandler((call) async {
      if (call.method == 'incoming') {
        final active = preview;
        if (active != null && active.isCurrent) {
          // open() drains the pending URI when the read-only route returns.
          // Never dismiss an editor, export dialog or another route above it.
          active.navigator!.pop();
        } else if (loading) {
          notice(context.tr('Return to Home to open the incoming file.'));
        } else {
          await receive();
        }
      }
    });
    load();
  }

  @override
  void dispose() {
    _storage.setMethodCallHandler(null);
    query.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      final json = await _storage.invokeMethod<String>('library');
      if (!mounted) return;
      if (json != null) {
        final saved = jsonDecode(json);
        final list = (saved['items'] as List)
            .map((row) => _Entry.fromJson(row))
            .toList();
        mode = ThemeMode.values.byName(saved['theme']);
        urdu = saved['urdu'] == true;
        useOffice = saved['useOffice'] != false;
        widget.onLanguage(urdu);
        entries = list;
        widget.onTheme(mode);
      }
      officeAvailable =
          await _storage.invokeMethod<bool>('officeAvailable') ?? false;
      if (!mounted) return;
      await refresh();
    } catch (_) {
      if (mounted) {
        notice(
          context.tr(
            'Could not load recent files. You can still open a document.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => loading = false);
        unawaited(receive());
      }
    }
  }

  Future<void> showPreview(Widget page) async {
    final route = MaterialPageRoute<void>(builder: (_) => page);
    preview = route;
    try {
      await Navigator.push(context, route);
    } finally {
      preview = null;
    }
  }

  Future<void> receive() async {
    if (!mounted || loading) return;
    final uri = await _storage.invokeMethod<String>('takeIncoming');
    if (mounted && uri != null) await open(null, uri);
  }

  Future<void> refresh() async {
    final path = await _storage.invokeMethod<String>('draftDirectory');
    if (path == null) return;
    await Future.wait(
      entries.map((entry) async {
        if (entry.type == 'pdf' ||
            imageFormats.contains(entry.type) ||
            textFormats.contains(entry.type) ||
            legacyFormats.contains(entry.type)) {
          return;
        }
        entry.draft =
            await DraftStore(
              Directory(path),
              entry.type,
              identity: entry.identity,
            ).exists() ||
            await officeDraft(path, entry).exists();
      }),
    );
    if (mounted) setState(() {});
  }

  File officeDraft(String path, _Entry entry) =>
      File('$path/${entry.identity ?? 'sample'}-${entry.type}.office.draft');

  Future<void> persist() async {
    try {
      await _storage.invokeMethod<void>(
        'updateLibrary',
        jsonEncode({
          'theme': mode.name,
          'items': entries,
          'urdu': urdu,
          'useOffice': useOffice,
        }),
      );
    } catch (_) {
      if (mounted) notice(context.tr('Could not save library preferences.'));
    }
  }

  void notice(String message, {bool retry = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: retry
              ? SnackBarAction(
                  label: context.tr('Browse'),
                  onPressed: () => open(),
                )
              : null,
        ),
      );
  }

  Future<void> open([_Entry? item, String? incoming, String? template]) async {
    if (loading) return;
    FocusScope.of(context).unfocus();
    setState(() => loading = true);
    try {
      final doc = template != null
          ? await PickedDocument.fromData(
              await _storage.invokeMapMethod<String, dynamic>('create', {
                'bytes': (await rootBundle.load('assets/$template')).buffer
                    .asUint8List(),
                'type': template.split('.').last,
              }),
            )
          : item == null || item.source != null
          ? await PickedDocument.pick(incoming ?? item?.source)
          : null;
      if (!mounted || (doc == null && (item == null || item.source != null))) {
        return;
      }
      final entry = doc == null
          ? item!
          : _Entry(
              doc.name,
              doc.type,
              source: doc.source,
              identity: doc.identity,
            );
      final old = entries.where((e) => e.id == entry.id).firstOrNull;
      entry.star = old?.star ?? false;
      if (old != null && old.identity == entry.identity) {
        entry.position = old.position;
        entry.draft = old.draft;
      }
      entries.removeWhere((e) => e.id == entry.id);
      entries.insert(0, entry);
      final recent = entries
          .where((e) => e.source != null && !e.star && !e.draft)
          .toList();
      if (recent.length > 30) entries.remove(recent.last);
      await persist();
      if (!mounted) return;
      Future<void> remember(Map<String, dynamic> position) {
        entry.position = position;
        return persist();
      }

      if (imageFormats.contains(entry.type)) {
        await showPreview(_ImageReader(doc!));
        return;
      }
      if (textFormats.contains(entry.type)) {
        await showPreview(_TextReader(doc!));
        return;
      }
      if (entry.type == 'pdf') {
        await showPreview(
          PdfReader(
            document: doc!,
            initialPage: entry.position?['page'] ?? 0,
            onPage: (page) => remember({'page': page}),
          ),
        );
        return;
      }
      final legacy = legacyFormats.contains(entry.type);
      if (legacy && (!officeAvailable || !useOffice)) {
        notice(context.tr(officeAvailable
            ? 'Enable Offline Office editor in Settings to preview this file.'
            : 'This preview needs the offline Office viewer.'));
        return;
      }
      if (officeAvailable && useOffice) {
        final path = await _storage.invokeMethod<String>('draftDirectory');
        final classicDraft = !legacy &&
            path != null &&
            await DraftStore(
              Directory(path),
              entry.type,
              identity: entry.identity,
            ).exists();
        if (!mounted) return;
        if (!classicDraft) {
          final bytes =
              doc?.bytes ??
              (await rootBundle.load('assets/sample.${entry.type}')).buffer
                  .asUint8List();
          final staged = entry.type == 'xlsx' ? await viewerWorkbook(bytes) : bytes;
          if (!mounted) return;
          final opened = staged != null && await _storage.invokeMethod<bool>('openOffice', {
            'type': entry.type,
            'name': entry.name,
            'key': entry.identity ?? 'sample',
            'source': legacy ? null : entry.source,
            'revision': legacy ? null : doc?.revision,
            'bytes': staged,
          }) == true;
          if (!mounted) return;
          if (opened) {
            await refresh();
            return;
          }
          if (legacy) {
            notice(context.tr('Could not open this document.'));
            return;
          }
          notice(context.tr('Opening classic editor'));
        }
      }
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => SampleEditor(
            entry.type,
            document: doc,
            initialPosition: entry.position,
            onPosition: remember,
          ),
        ),
      );
      if (mounted) await refresh();
    } on PlatformException catch (e) {
      if (mounted) {
        notice(
          e.message ?? context.tr('File unavailable.'),
          retry: e.code == 'unavailable',
        );
      }
    } catch (e) {
      if (mounted) notice(context.tr('Could not open this document.'));
    } finally {
      if (mounted) {
        setState(() => loading = false);
        unawaited(receive());
      }
    }
  }

  void settings() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (officeAvailable)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr('Offline Office editor')),
                  subtitle: Text(
                    context.tr(
                      'Save originals, copies and local drafts. Turn off for classic tools.',
                    ),
                  ),
                  value: useOffice,
                  onChanged: (value) {
                    setState(() => useOffice = value);
                    unawaited(persist());
                    Navigator.pop(context);
                  },
                ),
              Text(
                context.tr('Language'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 10,
                children: [
                  for (final useUrdu in [false, true])
                    ChoiceChip(
                      label: Text(
                        useUrdu ? 'اردو' : 'English',
                        style: useUrdu
                            ? const TextStyle(fontFamily: 'Nastaliq', height: 2)
                            : null,
                      ),
                      selected: urdu == useUrdu,
                      onSelected: (_) {
                        setState(() => urdu = useUrdu);
                        widget.onLanguage(urdu);
                        unawaited(persist());
                        Navigator.pop(context);
                      },
                    ),
                ],
              ),
              const Divider(height: 26),
              Text(
                context.tr('Appearance'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  for (final option in ThemeMode.values)
                    ChoiceChip(
                      label: Text(switch (option) {
                        ThemeMode.system => context.tr('System'),
                        ThemeMode.light => context.tr('Light'),
                        ThemeMode.dark => context.tr('Dark'),
                      }),
                      selected: mode == option,
                      onSelected: (_) {
                        setState(() => mode = option);
                        widget.onTheme(mode);
                        unawaited(persist());
                        Navigator.pop(context);
                      },
                    ),
                ],
              ),
              const Divider(height: 36),
              Text(
                context.tr('Working with files'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Swipe the editing toolbar for more tools. Advanced edits can change formatting in rebuilt drafts. Compare exported copies before using them.',
                ),
              ),
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'Drafts stay on this device. Use Save a copy to export a separate file. If access expires, select the original file again.',
                ),
              ),
              if (entries.any((e) => e.source != null))
                TextButton.icon(
                  onPressed: () {
                    setState(
                      () => entries.removeWhere((e) => e.source != null),
                    );
                    unawaited(persist());
                    Navigator.pop(context);
                    notice(
                      context.tr(
                        'Recent file links cleared. Drafts are still on this device.',
                      ),
                    );
                  },
                  icon: const Icon(Icons.history_rounded),
                  label: Text(context.tr('Clear recent file links')),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shown = entries.where((e) {
      final matches = '${e.name}.${e.type}'.toLowerCase().contains(
        query.text.trim().toLowerCase(),
      );
      return matches && (tab == 0 || (tab == 1 ? e.star : e.draft));
    }).toList();
    final samples = shown.where((e) => e.source == null);
    final recent = shown.where((e) => e.source != null);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: evergreen,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.auto_stories_rounded,
                        color: Color(0xffbaf5da),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        appName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('New file'),
                      onPressed: loading ? null : createNew,
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                    IconButton(
                      tooltip: context.tr('Search files'),
                      onPressed: () {
                        setState(() {
                          searching = !searching;
                          query.clear();
                        });
                      },
                      icon: Icon(
                        searching ? Icons.close : Icons.search_rounded,
                        size: 27,
                      ),
                    ),
                    IconButton(
                      tooltip: context.tr('Settings'),
                      onPressed: loading ? null : settings,
                      icon: const Icon(Icons.tune_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                if (searching)
                  TextField(
                    controller: query,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: colors.surface,
                      hintText: context.tr('Search by file name or type'),
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  )
                else
                  _OpenPanel(onOpen: loading ? null : () => open()),
                const SizedBox(height: 26),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.tr('My files'),
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: -.6,
                            ),
                      ),
                    ),
                    if (loading)
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  children: [
                    for (final (i, title) in [
                      context.tr('All files'),
                      context.tr('Starred'),
                      context.tr('Drafts'),
                    ].indexed)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          label: Text(title),
                          avatar: i == 0
                              ? null
                              : Icon(
                                  i == 1
                                      ? Icons.star_outline_rounded
                                      : Icons.edit_note_rounded,
                                  size: 19,
                                  color: tab == i
                                      ? colors.onPrimary
                                      : colors.onSurfaceVariant,
                                ),
                          selected: tab == i,
                          showCheckmark: false,
                          selectedColor: colors.primary,
                          backgroundColor: colors.surface,
                          side: BorderSide.none,
                          shape: const StadiumBorder(),
                          labelStyle: TextStyle(
                            color: tab == i
                                ? colors.onPrimary
                                : colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                          onSelected: (_) => setState(() => tab = i),
                        ),
                      ),
                  ],
                ),
                if (shown.isEmpty && !loading)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 55),
                    child: Column(
                      children: [
                        Icon(
                          searching
                              ? Icons.search_off
                              : tab == 1
                              ? Icons.star_border_rounded
                              : Icons.edit_note_rounded,
                          color: colors.primary,
                          size: 40,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          searching
                              ? context.tr('No matching files')
                              : tab == 1
                              ? context.tr('Star a file to find it here.')
                              : context.tr('Saved drafts will appear here.'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                if (recent.isNotEmpty)
                  group(context.tr('Recently opened'), recent),
                if (samples.isNotEmpty)
                  group(context.tr('Sample files'), samples),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget group(String heading, Iterable<_Entry> files) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 18, 0, 10),
          child: Text(
            heading,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
        Material(
          color: colors.surface,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final (i, e) in files.indexed) ...[
                if (i != 0)
                  Divider(
                    height: 1,
                    indent: 76,
                    color: colors.outlineVariant.withValues(alpha: .45),
                  ),
                InkWell(
                  onTap: loading ? null : () => open(e),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      14,
                      15,
                      6,
                      15,
                    ),
                    child: Row(
                      children: [
                        PaperIcon(e.type),
                        const SizedBox(width: 13),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                e.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 16,
                                  height: context.isUrdu ? 2.1 : 1.2,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: -.25,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '${e.type.toUpperCase()}   ·   ${e.draft ? context.tr("Draft saved") : switch (e.type) {
                                        "docx" => context.tr("Document"),
                                        "xlsx" => context.tr("Spreadsheet"),
                                        "pptx" => context.tr("Presentation"),
                                        _ => context.tr("Read only"),
                                      }}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: e.draft
                                      ? colors.primary
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: e.star
                              ? '${context.tr('Unstar')} ${e.name}'
                              : '${context.tr('Star')} ${e.name}',
                          onPressed: loading
                              ? null
                              : () {
                                  setState(() => e.star = !e.star);
                                  unawaited(persist());
                                },
                          icon: Icon(
                            e.star
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: e.star
                                ? const Color(0xffdf8a16)
                                : colors.outline,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _OpenPanel extends StatelessWidget {
  const _OpenPanel({required this.onOpen});
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final art =
          box.maxWidth > 300 && MediaQuery.textScalerOf(context).scale(16) < 22;
      return Material(
        color: evergreen,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(26),
        child: InkWell(
          onTap: onOpen,
          child: Stack(
            alignment: AlignmentDirectional.centerEnd,
            children: [
              if (art)
                const PositionedDirectional(
                  end: -4,
                  child: CustomPaint(
                    size: Size(148, 148),
                    painter: FolderArt(),
                  ),
                ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  22,
                  23,
                  art ? 134 : 22,
                  23,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('Open a file'),
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -.7,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        context.tr(
                          'DOCX, XLSX, PPTX, PDF, CSV, TSV, TXT, RTF, ODT, ODS, ODP, DOC, XLS, PPT, JPG, PNG, WebP\nUp to 24 MiB',
                        ),
                        style: TextStyle(
                          color: const Color(0xffc0e3d8),
                          fontSize: 13,
                          height: context.isUrdu ? 2.1 : 1.45,
                        ),
                      ),
                      const SizedBox(height: 18),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xffc5f6da),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 17,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.folder_open_rounded,
                                color: evergreen,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  context.tr('Browse'),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: evergreen,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
