part of 'main.dart';

const templates = {
  'Blank document': 'blank.docx',
  'Blank workbook': 'blank.xlsx',
  'New presentation': 'blank.pptx',
  'Assignment': 'assignment.docx',
  'CV': 'cv.docx',
  'Marks sheet': 'marks.xlsx',
};

Future<Uint8List> officePdf(String type, Uint8List bytes) => Isolate.run(() {
  if (type == 'docx') {
    final doc = WordDeserializer().read(OfficeRepair.open(bytes));
    return _boundedPdf(OfficePrint.word(doc));
  }
  final OfficeController editor = switch (type) {
    'xlsx' => SheetEditorController.fromBytes(bytes),
    'pptx' => SlideEditorController.fromBytes(bytes),
    _ => throw const FormatException('Unsupported type'),
  };
  try {
    return _boundedPdf(editor.exportPdf());
  } finally {
    editor.dispose();
  }
});

Uint8List _boundedPdf(Uint8List pdf) {
  if (pdf.length > 24 * 1024 * 1024) {
    throw const FormatException('PDF exceeds 24 MiB.');
  }
  return pdf;
}

Future<void> sendFile(String action, String type, Uint8List bytes) async {
  await _storage.invokeMethod<bool>(action, {'type': type, 'bytes': bytes});
}

extension _Creation on _HomeState {
  Future<void> createNew() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final item in templates.entries)
              ListTile(
                leading: PaperIcon(item.value.split('.').last),
                title: Text(sheet.tr(item.key)),
                onTap: () => Navigator.pop(sheet, item.value),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    await open(null, null, selected);
  }
}

extension _FileActions on _SampleEditorState {
  Future<void> action(String action) async {
    if (action == 'copy') return exportCopy();
    if (action == 'reload') return reload();
    final c = controller;
    if (c == null || busy) return;
    final doc = widget.document;
    if(action=='csv' && c is SheetEditorController){
      final accepted=await confirm('Export active sheet as CSV',
        'Save values only. Formulas and styles stay in the workbook. Text starting like a formula gets a protective apostrophe.',
        'Export CSV','Cancel');
      if(!mounted||accepted!=true)return;
      finishInput(c);
      setBusy(true);
      try{
        final bytes=await csvCopy(c.sheet);
        if(mounted&&await saveCopy('csv',doc?.source,bytes))noticeFile('Copy saved. Original unchanged.');
      } on FormatException{
        noticeFile('Check sheet size and formula results before exporting.');
      } on PlatformException catch(e){
        noticeFile(e.message??'Copy failed');
      } finally{
        if(mounted)setBusy(false);
      }
      return;
    }
    if (action == 'original') {
      if (doc?.revision == null || rebuilt || restored) {
        noticeFile('Use Save a copy for rebuilt or recovered drafts.');
        return;
      }
      final accepted = await confirm(
        'Save and close?',
        'Replace the original after saving a private first backup. The backup is removed if you uninstall DocsYaar.',
        'Save original',
        'Cancel',
      );
      if (!mounted || accepted != true) return;
    }
    finishInput(c);
    setBusy(true);
    try {
      if (action == 'backup') {
        final bytes = await _storage.invokeMethod<Uint8List>('backup', {
          'type': widget.type,
          'source': doc!.source,
        });
        if (bytes != null && mounted) {
          await saveCopy(widget.type, doc.source, bytes);
        }
        return;
      }
      // Never use the optional rebuilt draft fallback for in-place saves.
      if (action == 'original') {
        await writer!.flush();
        final bytes = await saveSample(c);
        if (listEquals(bytes, doc!.bytes)) {
          noticeFile('No changes to save.');
          return;
        }
        if (!mounted) return;
        final saved = await _storage.invokeMethod<bool>('saveOriginal', {
          'source': doc.source,
          'type': doc.type,
          'revision': doc.revision,
          'bytes': bytes,
        });
        if (saved != true || !mounted) return;
        await store!.discard();
        if (!mounted) return;
        noticeFile('Saved. First backup kept on this device.');
        closeSaved();
        return;
      }
      await writer!.flush();
      final bytes = await snapshot(c);
      if (!mounted) return;
      if (action == 'share') {
        await sendFile('share', widget.type, bytes);
      } else {
        final pdf = await officePdf(widget.type, bytes);
        if (!mounted) return;
        if (action == 'print') {
          await sendFile('print', 'pdf', pdf);
        } else if (await saveCopy('pdf', doc?.source, pdf)) {
          noticeFile('PDF saved');
        }
      }
    } catch (e) {
      if (mounted) {
        noticeFile(
          e is PlatformException
              ? e.message ?? 'File action failed'
              : e.toString(),
        );
      }
    } finally {
      if (mounted && !leaving) setBusy(false);
    }
  }

  void noticeFile(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(context.tr(text))));
    }
  }
}
