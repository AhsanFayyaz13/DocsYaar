# DocsYaar Android sample build

Milestone 0 tests three bundled files with the Quds editor controllers. The test APK also supports local DOCX, XLSX, PPTX and read-only PDF through Android Files and incoming Open with or Share actions. Drafts for picked documents are keyed by location and working-copy content. It is a small test workspace using the editor components, not the full vendor example or the final office suite.

## Use on the phone

Install the debug APK. Select a sample or tap **Browse** and choose a local document. PDFs support zoom, text search, page thumbnails and last-page recovery. Office files start in reading mode. Tap **Edit** to make changes. Try appending a plain paragraph in DOCX, changing an existing numeric mark in XLSX or replacing a slide title in PPTX. Then open the three-dot menu and select **Save draft & reopen**. Check the edit before returning to the sample list. Reopen that sample and choose Restore draft. To start fresh, choose Discard and confirm. Picker, export and recovery still need physical phone verification.

## Home screen

Use the magnifier to search listed files by name or extension. Tap the star beside a file to save it to Starred. Drafts filters the list to files with a private draft. The sliders button opens appearance settings. Choose System, Light or Dark. Settings can also clear recent file links, including starred links to local files, while keeping private drafts. Android may ask you to select the source again after temporary access expires.

## Language and editing

Select the sliders icon and choose **اردو** or **English**. DocsYaar remembers the choice. Urdu uses the right-to-left layout with the bundled Noto Nastaliq Urdu font. Some engine controls and error details remain in English.

Tap Edit to access Undo, Redo and Save a copy. In DOCX, place the cursor in a paragraph and use the direction buttons to switch between right-to-left and left-to-right. Plain text changes can be saved when the original text runs can be matched unambiguously. Complex document edits can still be rejected. Language selection does not change the writing direction of existing documents.

## Reproduce on Windows

Run these commands in PowerShell from the parent folder on D. The wrapper scopes the Pub cache and temporary directory to this project. Android SDK and Gradle use existing junctions to D.

```powershell
.\flutter-d.ps1 pub get --offline
.\flutter-d.ps1 analyze --no-pub
.\flutter-d.ps1 test --no-pub --concurrency=1 -r expanded
.\flutter-d.ps1 test --no-pub --concurrency=1 -r expanded tool/large_samples_test.dart
.\flutter-d.ps1 build apk --debug --no-pub
```

For a fresh cache, omit the offline flag on the first command. The output is `docs_yaar/build/app/outputs/flutter-apk/app-debug.apk`. A debug build includes development tools and multiple architectures. Measure the release APK independently.

Tests check the three sample hashes and edited round trips, including formula values. Run the [external Office checks](../checks/) to check list markers, bold text, formulas, decimal display, slide text and bullet levels. Never bundle private documents. Keep the originals under assets unchanged.

## Recovery test on Android

1. Open sample.xlsx, change B3 to 20 and commit the cell edit. Wait for Draft saved. The four-second timer only handles committed editor commands.
2. Force stop the app after the status changes. Launch it again, select sample.xlsx and restore the draft. Verify B3 is 20 and D3 is 62.
3. Repeat with a different mark and send the app to the background before the timer fires. Reopen and check the recovered value.
4. Open another sample to check isolation. Reopen the workbook and confirm discard. Verify the original B3 is 18 again.

The draft lives in the app's no-backup directory. Uninstalling or clearing app data removes it. The latest completed write is the recovery point. A sudden kill can lose more recent edits. A failed save keeps the previous draft. Unsupported edits cannot be persisted by this build.
## Test a local document

Select **Browse** and choose a local Office file. Use a test copy. The input and working copy must each fit within 24 MiB. The importer checks up to 2,048 entries, 12 MiB per expanded part and 32 MiB total. It rejects malformed ZIP files, unexpected package paths and known VBA, ActiveX and signature entries.

Use **File actions → Save a copy** for the Android create-document dialog. Choose a new name. **Save draft & reopen** only reloads the private draft. To recover a draft later, select the same unchanged source again. A moved or modified file can produce a different draft key. Only the limited edits listed in the [verification scripts](../checks/) have been verified. Do not rely on this build for your only copy.
## New documents and file actions

Use the plus button to create a document, workbook, presentation, assignment, CV or marks sheet. Choose a filename and location in Android Files. Office files support Share, Export PDF and Print. PDFs support Share and Print. Printing uses the Android print service and sends the full PDF. Always inspect the preview.

Save original requires a writable document opened via Browse and a supported edit. The app checks for changes to the source, retains a private backup on first save and verifies the new bytes. Use Export first backup to save that backup elsewhere. Uninstalling removes private backups. Provider writes are not atomic. A power interruption or a provider failure may require recovery. Use Save a copy for recovered or rebuilt drafts and shared read-only files.

The 24 MiB cap is subject to a memory check. Office archive limits still apply. The Android share, print and write flows need device verification before use on irreplaceable files.
