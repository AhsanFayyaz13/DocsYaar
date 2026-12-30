# DocsYaar

A personal offline Android app for opening DOCX, XLSX, PPTX and PDF files in one place. Built with Flutter and Quds Office.

## Current build

Browse with Android Files, reopen recent documents, pan and zoom in reading mode, switch sheets or slides, and recover private drafts. The interface supports English and Urdu.

This is a development build. Word pagination can differ from Microsoft Word, editing is limited and the importer caps files at 8 MiB. Legacy DOC files are unsupported.

PDFs open read-only. Pinch to zoom, drag to scroll, use the magnifier for searchable text and tap the grid for page thumbnails. Recent files remember the last PDF page. Image-only scans have no OCR.

Android Open with and incoming Share support a single content URI with a matching document MIME type. If a reader is already open, return home for the incoming file. Some senders grant temporary access only. Use Browse if the link expires. Use copies for editing tests.

## Advanced editing

Swipe the bottom toolbar to see more controls. In a workbook, tap a sheet name to switch tabs, tap the range to select cells or tap the formula bar to edit. In slides, select a shape before changing its text or fill.

Choose **Keep strict saving** when working with important documents. This option can reject edits that cannot be applied to the original package safely. **Allow rebuilt drafts** enables structural edits that may change unsupported formatting. Always compare a separate exported copy in a desktop viewer. The Word pagination difference remains open.

## Build and test

Install Flutter with Dart 3.14.3 or compatible and the Android SDK. From the repository root run

~~~sh
cd docs_yaar
flutter pub get
flutter analyze
flutter test --concurrency=1
flutter build apk --debug
~~~

On the original Windows workstation, use the [D-drive wrapper](flutter-d.ps1) from the repository root. See the [app guide](docs_yaar/README.md) for recovery tests and usage.

## Repository layout

- [docs_yaar](docs_yaar) contains the Flutter app, Android integration, required sample assets, font license and tests.
- [checks](checks) contains optional import and desktop Office verification tools. Run the Office comparisons after generating edited samples with the Flutter tests.
- To exercise larger files, run checks/create_reading_files.py with python-docx, python-pptx and XlsxWriter installed. Then run flutter test --concurrency=1 tool/reading_test.dart tool/recent_test.dart from docs_yaar. Generated documents stay local.
