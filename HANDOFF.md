# Project handoff

- format: cross-agent-handoff/1
- task_status: partial
- handoff: ready
- writer: none
- updated_at: 2026-12-31T18:50:02+05:00

## Project
Identity: DocsYaar — personal, offline, free Android office suite (`.docx`, `.xlsx`, `.pptx` edit; PDF view; CSV exchange) built in Flutter/Dart with `quds_office_engine: 1.5.1` and `quds_office_editor: 1.6.1`.
Map:
- Workspace rules: `AGENTS.md` (root), `office-suite-setup/AGENTS.md` (read-only setup pack; keep generated files outside `office-suite-setup/`).
- Plan & acceptance criteria: `03-PROJECT-PLAN.md`.
- Overview: `README.md`, `04-MILESTONE-0.md`, `06-DOCSYAAR-ANALYSIS-AND-CHANGES.md`, `07-A2-REPORT.md`.
- App: `docs_yaar/` (`pubspec.yaml` version `0.2.3+5`, Dart SDK `^3.14.3`, `crypto: 3.0.7`, `material_ui: 1.1.0`).
- Verification scripts: `checks/`.
- D-drive Flutter wrapper (Windows, 8 GB RAM): `.\flutter-d.ps1` run from workspace root.

## Task
Owner subsequently requested Git push only. APK verification and phone installation remain deferred. End messages with next and remaining items.

## State
Verified:
- Published edbb52c matches origin/main. Check Git history for the legacy changes. Offline Office viewer required for read-only DOC/XLS/PPT.
- `docs_yaar/pubspec.yaml` is at version `0.2.3+5` (committed); `03-PROJECT-PLAN.md` still refers to local Android build `0.2.1` in its 30 Dec 2026 status note.
- Previous 0.2.2 APK docs_yaar/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk, 341741693 bytes, ARM64 0.2.2 (2004), debug key, v2 signature valid. Bundled viewer JS/HTML match refreshed assets and include Text view.
- `docs_yaar/office/entry.js` updated to pass `Office.filename()` instead of hardcoded `'Copy.'+type` and set `customization: { compactHeader: true, toolbarHideFileName: true, help: false, feedback: false, about: false, logo: { visible: false } }` in View mode. Rebuilt `.tools/office-assets/office/app.js` with `node checks/prepare-office.cjs`.
- Verified `results/integration/` screenshots visually for `input-1.pptx`, `input-2.docx`, `input-3.docx`, `input-4.xlsx`, `rich.docx`, plus updated `sample.docx`, `marks.xlsx`, `sample.pptx`.
- Samsung SM-A065F updated in place via adb install -r from 0.2.0 (2002) to 0.2.2 (2004). Package verified. MainActivity launch status ok.

Unfinished / unknown:
- Classic Excel View supports common numeric, text and single-range A1 numeric comparison rules, not arbitrary formula rules, data bars or icon sets. Chart panel supports values and simplified single-series column, line, pie and doughnut views. Up to 64 series/1000 points each. Only verified single-series numeric cache edits supported. Conditional preview limited to 256 rules/sheet and 4 MiB XML parts.
- Classic-only style fixes cover common body runs, leading and trailing page breaks (display copy only), `w:background` direct RGB and `themeColor`+`themeTint`/`themeShade`, Latin/complex-script theme typefaces, header/footer theme runs, Excel font/solid fill tints. `quds_office_engine-1.5.1` reads `wrapSquare` and `wrapTight` in word_drawing_io.dart, but layout fidelity is unverified (do not silently swap engines); `office_colors.dart` handles `wrapNone` and `margin`/`page` alignment. Headers on owner files (`picture.docx` has 0 hf parts) and complex PDFs still need comparison. Normalization skips XML parts above 4 MiB.
- CSV/TSV/TXT preview (UTF-8 or BOM UTF-16, up to 100k rows, 256 columns, 250k fields, 65536 units/field). CSV/TSV → XLSX (`Save as Excel`, all values kept as text) and XLSX → CSV (`Export active sheet as CSV`, cached values + formula-injection apostrophe) are implemented and unit/widget-tested on desktop; on-device Android SAF saving still pending. Protected inputs unsupported. Legacy coverage limited to local Office notice templates. ODT/ODS/ODP text preview only, 4 MiB content.xml limit, skips empty rows and trailing blank cells. No original formatting or objects. Font aliases approximate only in Flutter, no web viewer change. Mock Android shares only.
- `missing vendor/sdkjs/slide/themes//themes.js` (404 × 3 per PPTX open) confirmed absent in `.tools/zen/public/vendor/sdkjs/slide/themes/`; slides still render embedded `ppt/theme/theme1.xml`.
- In View mode screenshots, `toolbarHideFileName: true` removed the duplicate `Copy.*` title, but the `New Interface theme` tooltip popup and `ONLYOFFICE` logo are still rendered by this web-apps build.
- DOCX Pages canvas still splits emoji. Optional Text view uses native shaping, simple inline styling and tables, skipping images and page geometry. Windows displays region names for flag sequences.
- APK size is 325.9 MiB compressed (over the plan's ~237 MB comparison point); font pruning has not been attempted.
- Physical Android verification for Step 2A (all routes, scroll/zoom restore, hashes/draft timestamps) and Step 2B remains open (phone available at install).
- Full phone file-opening and editing tests remain pending.
- No `CLAUDE.md` was created because `office-suite-setup/AGENTS.md` exists and generated files must stay outside `office-suite-setup/`.

Decisions:
- Asked where to deploy 0.2.3. Owner answered 'jo kaam kr rhy ho isko finish kr ky next agent ky lia files update kr do bss baqi kaam abhe nhi'. Later instruction "push kr do bss" authorizes only publication of this batch.
- Prior 0.2.2 only: owner authorized push and Samsung update with the existing AGPL viewer.
- Asked whether to commit and push this verified batch to origin/main. Owner replied 'Haan, commit aur push karo' on 2026-12-31.
- Stack, offline/privacy constraints, D-drive toolchain, and `org.gradle.jvmargs=-Xmx2G` are owned by `office-suite-setup/AGENTS.md`. Do not modify `office-suite-setup/`.
- Do not initialize a parallel task board or journal; use `03-PROJECT-PLAN.md` for requirements/milestones and `HANDOFF.md` for current state.

Writers / operations:
- Interrupted or unverified, check process and log first. Codex started 2026-12-31T18:44:00+05:00. node checks/prepare-office.cjs then .\flutter-d.ps1 build apk --release --no-pub --target-platform android-arm64 --split-per-abi *> results/legacy-build.log. Output docs_yaar/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk. Inspect running job and output before retry.

## Evidence
- 2026-12-31: results/format-preview.log first 8 Word/Excel tests passed including unchanged saves. PDF late repaint failed there, fixed in ReaderThumbnail. results/pdf-lifetime.log 3/3 passed including all 61 thumbnails (step2/in.pdf and DocsYaar-Reading/Word-reference.pdf), not visual parity.
- results/odf-rtl-final.log 12/12 text/table tests after correcting EditableText finder. results/odf-final-analyze.log clean after brace fixes. JVM checks used D:/Android Studio/jbr/bin with OfficeImport, OpenDocumentPreview, SafeSave and checks/CheckImport.java.
- `flutter analyze --no-pub` (2026-12-31, outside sandbox): **No issues found** (9.2s).
- Full Flutter regression suite `test/ tool/word_picture_test.dart tool/sheet_preview_test.dart tool/reading_test.dart --concurrency=1` (2026-12-31, outside sandbox): **53/53 passed** (2m21s; `Field-reports.docx` reports `Word pages 30`). `git diff --check` clean.
- Inspected `.tools/office-assets/office/vendor/fonts/` (267 numbered files, 326 MB, no `AllFonts.js` in that dir) and `vendor/sdkjs/slide/themes/src/` (15 MB, `themes.js` absent upstream).
- `results/sheet-suite.log` / `sheet-final*.log` (Codex): **16 passed** (`sheet_preview_test.dart` 2/2, analyze clean; only B3, B6 and linked chart point changed). Input: `PYTHONPATH=.tools/fixtures python -B checks/create_sheet_preview.py`.
- `results/display-final.log` / `display-analyze.log` (Codex): **5/5 passed** (`office_colors_test.dart`, `reading_test.dart`, 30-page edits/reopen). Prior `color-before.log` failure (`FFFF00` vs `95B3D7`) and phantom cell strict-save refusal fixed (`color-save.log`, `pages-breaks.log`).
- `results/core-import.log`, `core-text-test.log`, `pdf-nav-test.log` (Codex): JVM `CheckImport` passed; 12/12 text/home/picker tests passed; `pdf_test.dart` passed (3-page, Urdu digit jump, reading mode).
- `node checks/office-smoke.cjs` (2026-12-31, twice): **passed** before/after `entry.js` edit (`sample.docx` 4.7s, `marks.xlsx` 6.7s, `sample.pptx` 6.7s). Known warning: `themes.js` 404 × 3 per PPTX. `prepare-office.cjs` passed.
- Prior logs (not re-run): `step2-test.log` (35/35), `step2-repeat.log` (5 hashes verified), `original-build.log` (arm64-v8a release APK 325.7 MB). `adb devices`: empty.

## Next
Only on new request, inspect results/legacy-build.log and APK version before continuing. 0.2.3 size and signature unverified. Step 2A/2B, real phone file tests and SAF still open.

## Recent outcomes
- 2026-12-31: Word automation stalled, stopped test process. Used ignored results/legacy/probe.doc,xls,ppt from Office PROTTPLN templates. JVM CheckImport passed. Browser --legacy passed. Flutter 15/15 after correcting async wait, analyzer clean.
- 2026-12-31: Owner approved viewer packaging. APK built, verified and installed. Samsung app launched. APK and vendor assets excluded from Git.


- 2026-12-31: DOCX Text view in office/reading.js + entry.js, Android reading-part via OfficeImport. JVM checks passed. node checks/office-smoke.cjs --reading passed with in-memory bundle, 1247 paragraphs, RTL, color, no View writes. Verified results/integration/reading-rich.png.
