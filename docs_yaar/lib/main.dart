import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:async';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart'
    show LicenseRegistry, LicenseEntryWithLineBreaks, listEquals;
import 'package:quds_office_editor/quds_office_editor.dart';

import 'design.dart';
import 'document_picker.dart';
import 'drafts.dart';
import 'sample_preservation.dart';
import 'text_import.dart';
import 'table_exchange.dart';

part 'home.dart';
part 'file_actions.dart';
part 'reader.dart';
part 'toolbar.dart';
part 'sheet_tools.dart';
part 'series_graph.dart';
part 'indicator_painter.dart';
part 'pdf_reader.dart';
part 'text_reader.dart';
part 'language.dart';

const appName = 'DocsYaar';
// Check bundled samples separately from SAF imports.
const fixtures = {
  'docx': 'f252a15b8a4b7a893891dd6c7d832ed6904d790321c1d21113ea4614bb57860e',
  'xlsx': '1b1f15866b3843adc2b31b8ab9c226ee0398f6fdf3157798086d7574c24e6626',
  'pptx': '6476baf1b1e3521ddc615492fc599d038437e8db6415faa36407af1931af87b1',
};

Future<OfficeController> openSample(String type, [Uint8List? saved]) async {
  final bytes =
      saved ??
      (await rootBundle.load('assets/sample.$type')).buffer.asUint8List();
  if (saved == null && sha256.convert(bytes).toString() != fixtures[type]) {
    throw StateError('Unexpected sample file');
  }
  final OfficeController c = switch (type) {
    'docx' => WordEditorController(),
    'xlsx' => PreviewBook(),
    'pptx' => SlideEditorController(),
    _ => throw ArgumentError(type),
  };
  try {
    switch (c) {
      case WordEditorController():
        final (working, paper) = await displayCopy(type, bytes);
        await c.loadBytesAsync(working);
        if (paper != null) {
          c.config = c.config.copyWith(
            theme: c.config.theme.copyWith(
              pageBackground: Color(0xff000000 | paper),
            ),
          );
        }
      case PreviewBook():
        await c.loadBytesAsync((await displayCopy(type, bytes)).$1);
        await c.preparePreview(bytes);
      case SlideEditorController():
        await c.loadBytesAsync(bytes);
    }
    await rememberSample(c, bytes);
    return c;
  } catch (_) {
    c.dispose();
    rethrow;
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await OfficeHostFonts.ensureRegistered();
  await registerDocumentFonts();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Noto Nastaliq Urdu',
    ], await rootBundle.loadString('fonts/OFL.txt'));
  });
  runApp(const DocsYaarApp());
}

class SampleEditor extends StatefulWidget {
  const SampleEditor(
    this.type, {
    super.key,
    this.document,
    this.initialPosition,
    this.onPosition,
  });
  final Map<String, dynamic>? initialPosition;
  final Future<void> Function(Map<String, dynamic>)? onPosition;
  final PickedDocument? document;
  final String type;
  @override
  State<SampleEditor> createState() => _SampleEditorState();
}

class _SampleEditorState extends State<SampleEditor>
    with WidgetsBindingObserver {
  OfficeController? controller;
  DraftStore? store;
  DraftWriter? writer;
  Timer? timer;
  Timer? positionTimer;
  Future<void> savePosition() async {
    positionTimer?.cancel();
    final c = controller;
    if (c != null && mounted) await widget.onPosition?.call(_position(c));
  }

  void moved() {
    positionTimer?.cancel();
    positionTimer = Timer(const Duration(milliseconds: 450), savePosition);
  }

  bool editing = false;
  bool allowRebuild = false;
  bool rebuilt = false;
  bool restored = false;

  Future<Uint8List> snapshot(OfficeController c) async {
    try {
      return await saveSample(c);
    } on UnsupportedError {
      if (!allowRebuild) rethrow;
      final data = await rebuiltCopy(c);
      rebuilt = true;
      return data;
    }
  }

  Future<void> toggleEdit() async {
    FocusScope.of(context).unfocus();
    if (!editing && !allowRebuild) {
      final choice = await confirm(
        'Advanced editing',
        'Some changes require a rebuilt draft. Formatting or unsupported objects may be lost. Your original stays untouched.',
        'Allow rebuilt drafts',
        'Keep strict saving',
      );
      if (!mounted || choice == null) return;
      allowRebuild = choice;
    }
    finishInput(controller!);
    setState(() => editing = !editing);
    controller!.setMode(
      editing ? OfficeInteractionMode.editing : OfficeInteractionMode.viewing,
    );
  }

  bool busy = true;
  bool leaving = false;
  String? error;
  String status = 'Opening...';
  String get filename => widget.document?.name ?? 'sample.${widget.type}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(seconds: 4), (_) => autosave());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) reload();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      unawaited(savePosition());
      autosave();
    }
  }

  void changed() {
    writer!.changed();
    if (status != 'Unsaved edits') setState(() => status = 'Unsaved edits');
  }

  Future<void> autosave() async {
    final active = writer;
    if (busy || leaving || active == null || !active.dirty) return;
    try {
      await active.flush();
      if (mounted && active == writer && !active.dirty) {
        setState(() {
          status = rebuilt ? 'Rebuilt draft' : 'Draft saved';
          error = null;
        });
      }
    } catch (e) {
      if (mounted && active == writer) {
        setState(() => error = 'Draft not saved. $e');
      }
    }
  }

  Future<bool?> confirm(
    String title,
    String message,
    String accept,
    String reject,
  ) => showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(context.tr(title)),
      content: Text(context.tr(message)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(context.tr(reject)),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialog, true),
          child: Text(context.tr(accept)),
        ),
      ],
    ),
  );

  Future<Uint8List?> recover(DraftStore drafts) async {
    if (!await drafts.exists() || !mounted) return null;
    final restore = await confirm(
      context.isUrdu ? '$filename کا مسودہ بحال کریں؟' : 'Recover $filename?',
      'A private draft is available. The original is unchanged.',
      'Restore draft',
      'Discard...',
    );
    if (!mounted) return null;
    if (restore == true) return drafts.read();
    if (restore == false &&
        await confirm(
              'Discard this draft?',
              'This removes the saved edits from this device.',
              'Discard draft',
              'Cancel',
            ) ==
            true) {
      await drafts.discard();
      return null;
    }
    throw StateError('Draft kept. Tap Retry to reopen.');
  }

  Future<void> reload() async {
    final old = controller;
    if (old != null) finishInput(old);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final drafts = store ??= await DraftStore.forDocument(
        widget.type,
        widget.document?.identity,
      );
      if (!mounted) return;
      Uint8List? data;
      if (old == null) {
        data = await recover(drafts);
      } else {
        writer!.changed();
        await writer!.flush();
        data = await drafts.read();
      }
      if (!mounted) return;
      final next = await openSample(
        widget.type,
        data ?? widget.document?.bytes,
      );
      if (!mounted) {
        next.dispose();
        return;
      }
      old?.commands.removeListener(changed);
      next.config = next.config.copyWith(
        showFormulaBar: false,
        theme: documentTheme(Theme.of(context).brightness)
            .copyWith(pageBackground: next.config.theme.pageBackground),
      );
      next.setMode(
        editing ? OfficeInteractionMode.editing : OfficeInteractionMode.viewing,
      );
      final position = old == null ? widget.initialPosition : _position(old);
      if (position != null) _restorePosition(next, position);
      restored = data != null;
      controller = next;
      writer = DraftWriter(drafts, () => snapshot(next));
      next.commands.addListener(changed);
      status = data == null
          ? 'Original unchanged'
          : old == null
          ? 'Draft restored'
          : 'Draft reopened';
      if (old != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
      }
    } catch (e) {
      error = e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void setBusy(bool value) => setState(() => busy = value);
  void closeSaved() {
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> exportCopy() async {
    if (busy || controller == null) return;
    finishInput(controller!);
    setState(() {
      busy = true;
      error = null;
    });
    try {
      writer!.changed();
      await writer!.flush();
      final bytes = await store!.read();
      if (!mounted) return;
      setState(() => status = rebuilt ? 'Rebuilt draft' : 'Draft saved');
      if ((rebuilt || restored) &&
          await confirm(
                'Check the exported copy',
                'This draft may have different formatting or missing objects. Compare the copy with the original.',
                'Save a copy',
                'Cancel',
              ) !=
              true) {
        return;
      }
      if (!mounted) return;
      final saved = await saveCopy(widget.type, widget.document?.source, bytes);
      if (mounted && saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(context.tr('Copy saved. Original unchanged.')),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      error = e is PlatformException
          ? e.message ?? context.tr('Copy failed')
          : e.toString();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> leave() async {
    if (busy || leaving) return;
    final editor = controller;
    if (editor is SlideEditorController && editor.isPresenting) {
      editor.endShow();
      return;
    }
    if (editing) {
      await toggleEdit();
      return;
    }
    if (controller != null) finishInput(controller!);
    setState(() => busy = true);
    try {
      await savePosition();
      await writer?.flush();
    } catch (e) {
      if (!mounted) return;
      final exit = await confirm(
        'Latest edits not saved',
        '$e\nLeave without these edits? Any previous draft stays available.',
        'Leave anyway',
        'Keep editing',
      );
      if (exit != true) {
        if (mounted) setState(() => busy = false);
        return;
      }
    }
    if (!mounted) return;
    setState(() => leaving = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  void dispose() {
    positionTimer?.cancel();
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    controller?.commands.removeListener(changed);
    controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: leaving,
    onPopInvokedWithResult: (popped, result) {
      if (!popped) leave();
    },
    child: Scaffold(
      appBar: AppBar(
        toolbarHeight: context.isUrdu ? 84 : 62,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              filename,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            Text(
              context.tr(status),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          if (controller != null)
            FilledButton.tonal(
              onPressed: busy ? null : toggleEdit,
              child: Text(editing ? context.tr('Done') : context.tr('Edit')),
            ),
          if (controller == null && !busy)
            TextButton(onPressed: reload, child: Text(context.tr('Retry'))),
          PopupMenuButton<String>(
            enabled: controller != null && !busy,
            tooltip: context.tr('File actions'),
            onSelected: action,
            itemBuilder: (_) => [
              if (editing && widget.document?.revision != null)
                PopupMenuItem(
                  value: 'original',
                  child: Text(context.tr('Save original')),
                ),
              if (editing)
                PopupMenuItem(
                  value: 'copy',
                  child: Text(context.tr('Save a copy')),
                ),
              if (editing)
                PopupMenuItem(
                  value: 'reload',
                  child: Text(context.tr('Save draft & reopen')),
                ),
              PopupMenuItem(value: 'share', child: Text(context.tr('Share'))),
              if(controller is SheetEditorController)
                PopupMenuItem(value:'csv',child:Text(context.tr('Export active sheet as CSV'))),
              PopupMenuItem(
                value: 'pdf',
                child: Text(context.tr('Export PDF')),
              ),
              PopupMenuItem(value: 'print', child: Text(context.tr('Print'))),
              if (widget.document?.revision != null)
                PopupMenuItem(
                  value: 'backup',
                  child: Text(context.tr('Export first backup')),
                ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Container(
                color: Theme.of(context).colorScheme.errorContainer,
                padding: const EdgeInsets.all(12),
                width: double.infinity,
                child: Text(
                  error!,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onErrorContainer,
                  ),
                ),
              ),
            Expanded(
              child: AbsorbPointer(
                absorbing: busy,
                child: KeyedSubtree(
                  key: ObjectKey(controller),
                  child: controller != null && !editing
                      ? DocumentReader(controller!, onMoved: moved)
                      : switch (controller) {
                          WordEditorController c => QudsWordEditor(
                            controller: c,
                          ),
                          SheetEditorController c => QudsSheetEditor(
                            controller: c,
                          ),
                          SlideEditorController c => QudsSlideEditor(
                            controller: c,
                          ),
                          _ => const SizedBox.shrink(),
                        },
                ),
              ),
            ),
            if (editing && !busy && controller != null)
              EditorToolbar(
                controller!,
                changed: changed,
                onMoved: moved,
                export: exportCopy,
              ),
          ],
        ),
      ),
    ),
  );
}
