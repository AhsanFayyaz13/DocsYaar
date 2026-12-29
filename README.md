# DocsYaar

A personal offline Android app for opening DOCX, XLSX and PPTX files in one place. Built with Flutter and Quds Office.

## Current build

Browse with Android Files, reopen recent documents, pan and zoom in reading mode, switch sheets or slides, and recover private drafts. The interface supports English and Urdu.

This is a development build. Word pagination can differ from Microsoft Word, editing is limited and the importer caps files at 8 MiB. PDF and legacy DOC files are unsupported. Use copies for editing tests.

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
