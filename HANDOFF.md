# Project handoff

- format: cross-agent-handoff/1
- task_status: partial
- handoff: working
- writer: Codex
- updated_at: 2027-01-02T02:15:03+05:00

## Project
Identity: DocsYaar — personal, offline, free Android office suite (`.docx`, `.xlsx`, `.pptx` edit; PDF view; CSV exchange) built in Flutter/Dart with `quds_office_engine: 1.5.1` and `quds_office_editor: 1.6.1`.
Map:
- Workspace rules: `AGENTS.md` (root), `office-suite-setup/AGENTS.md` (read-only setup pack; keep generated files outside `office-suite-setup/`).
- Plan & acceptance criteria: `03-PROJECT-PLAN.md`.
- Overview: `README.md`, `04-MILESTONE-0.md`, `06-DOCSYAAR-ANALYSIS-AND-CHANGES.md`, `07-A2-REPORT.md`.
- App: `docs_yaar/` (`pubspec.yaml` version `0.2.5+7`, Dart SDK `^3.14.3`, `crypto: 3.0.7`, `material_ui: 1.1.0`).
- Verification scripts: `checks/`.
- D-drive Flutter wrapper (Windows, 8 GB RAM): `.\flutter-d.ps1` run from workspace root.

## Task
Owner confirmed the roll slip PDF and requested work on DocsYaar viewer. End messages with next and remaining items.

## State
Verified:
- main pushed c30e265. Check Git for current revision. Legacy preview requires bundled viewer.

- 0.2.5 ARM64 (2007), 317549089 bytes SHA256 F12C6AE5E911DB9F2D86029FEC7255D74BACAEF536E888A799F40C211AA0F352. Debug key, V2/CRC/267 fonts and viewer match verified.
- Offline viewer rebuilt via node checks/prepare-office.cjs with actual filename and compact header.
- Verified `results/integration/` screenshots visually for `input-1.pptx`, `input-2.docx`, `input-3.docx`, `input-4.xlsx`, `rich.docx`, plus updated `sample.docx`, `marks.xlsx`, `sample.pptx`.
- Samsung SM-A065F Android 16 updated via adb install -r 0.2.2 -> 0.2.5 (2007), verified launch.

Unfinished / unknown:
- Classic Excel View supports common numeric, text and single-range A1 numeric comparison rules, plus standard bars and three-arrow/traffic-light previews. No arbitrary formulas or x14 extensions. Chart panel supports values and simplified single-series column, line, pie and doughnut views. Up to 64 series/1000 points each. Only verified single-series numeric cache edits supported. Conditional preview limited to 256 rules/sheet and 4 MiB XML parts.
- Classic display copy resolves common Word themes, fonts, backgrounds, page breaks and Excel tints (4 MiB XML cap). Picture offsets corrected for margin/page and paragraph anchors. Square/tight text reflow unverified. Headers and complex PDFs need comparison.
- TXT/CSV/TSV UTF-8 and BOM UTF-16/32. 100k rows, 256 columns, 250k fields, 65536 units/field. CSV to XLSX text; XLSX to CSV cached values, formula guard. Legacy preview templates only. ODF text only, 4 MiB XML cap. Protected files unsupported.
- `missing vendor/sdkjs/slide/themes//themes.js` (404 × 3 per PPTX open) confirmed absent in `.tools/zen/public/vendor/sdkjs/slide/themes/`; slides still render embedded `ppt/theme/theme1.xml`.
- In View mode screenshots, `toolbarHideFileName: true` removed the duplicate `Copy.*` title, but the `New Interface theme` tooltip popup and `ONLYOFFICE` logo are still rendered by this web-apps build.
- DOCX Pages canvas still splits emoji. Optional Text view uses native shaping, simple inline styling and tables, skipping images and page geometry. Windows displays region names for flag sequences.
- APK 302.8 MiB, above ~237 MB goal.
- Physical Android verification for Step 2A (all routes, scroll/zoom restore, hashes/draft timestamps) and Step 2B remains open (phone available at install).
- Phone smoke only. No destructive tests.
- No `CLAUDE.md` was created because `office-suite-setup/AGENTS.md` exists and generated files must stay outside `office-suite-setup/`.

Decisions:
- Asked where to deploy 0.2.3. Owner answered 'jo kaam kr rhy ho isko finish kr ky next agent ky lia files update kr do bss baqi kaam abhe nhi'. Later instruction "push kr do bss" authorizes only publication of this batch.
- Prior 0.2.2 only: owner authorized push and Samsung update with the existing AGPL viewer.
- Asked whether to commit and push this verified batch to origin/main. Owner replied 'Haan, commit aur push karo' on 2026-12-31.
- Stack, offline/privacy constraints, D-drive toolchain, and `org.gradle.jvmargs=-Xmx2G` are owned by `office-suite-setup/AGENTS.md`. Do not modify `office-suite-setup/`.
- Do not initialize a parallel task board or journal; use `03-PROJECT-PLAN.md` for requirements/milestones and `HANDOFF.md` for current state.

Writers / operations:
- Codex: resumed PDF roll-slip fix. The pre-fix diagnostic failed with empty ops; the indirect `/Contents` array fix passed `slip-fixed.log` with 1410 text draws and 63 runs.
- Build attempt: `.\flutter-d.ps1 build apk --release --target-platform android-arm64 --split-per-abi` stayed silent and produced no new APK; stopped 2027-01-02T02:12:00+05:00. Faster targeted test was also stopped after 120 seconds with no output. Existing desktop evidence remains `results/slip-fixed.log`.

## Evidence
- 2026-12-31: results/format-preview.log first 8 Word/Excel tests passed including unchanged saves. PDF late repaint failed there, fixed in ReaderThumbnail. results/pdf-lifetime.log 3/3 passed including all 61 thumbnails (step2/in.pdf and DocsYaar-Reading/Word-reference.pdf), not visual parity.
- results/odf-rtl-final.log 12/12 text/table tests after correcting EditableText finder. results/odf-final-analyze.log clean after brace fixes. JVM checks used D:/Android Studio/jbr/bin with OfficeImport, OpenDocumentPreview, SafeSave and checks/CheckImport.java.
- `flutter analyze --no-pub` (2026-12-31, outside sandbox): **No issues found** (9.2s).
- 2026-12-31 Flutter regression 53/53, 30-page report.
- Inspected `.tools/office-assets/office/vendor/fonts/` (267 numbered files, 326 MB, no `AllFonts.js` in that dir) and `vendor/sdkjs/slide/themes/src/` (15 MB, `themes.js` absent upstream).
- `results/sheet-suite.log` / `sheet-final*.log` (Codex): **16 passed** (`sheet_preview_test.dart` 2/2, analyze clean; only B3, B6 and linked chart point changed). Input: `PYTHONPATH=.tools/fixtures python -B checks/create_sheet_preview.py`.
- `results/display-final.log` / `display-analyze.log` (Codex): **5/5 passed** (`office_colors_test.dart`, `reading_test.dart`, 30-page edits/reopen). Prior `color-before.log` failure (`FFFF00` vs `95B3D7`) and phantom cell strict-save refusal fixed (`color-save.log`, `pages-breaks.log`).
- `results/core-import.log`, `core-text-test.log`, `pdf-nav-test.log` (Codex): JVM `CheckImport` passed; 12/12 text/home/picker tests passed; `pdf_test.dart` passed (3-page, Urdu digit jump, reading mode).
- `node checks/office-smoke.cjs` (2026-12-31, twice): **passed** before/after `entry.js` edit (`sample.docx` 4.7s, `marks.xlsx` 6.7s, `sample.pptx` 6.7s). Known warning: `themes.js` 404 × 3 per PPTX. `prepare-office.cjs` passed.
- Prior step2-test.log 35/35, step2-repeat.log 5 hashes verified.

## Next
Next: Android sharing via WhatsApp/Gmail, legacy, recovery and save/backup tests. Compare rich Word on device, Classic wrapping, Excel export to CSV, large files. Local since c30e265. No new push requested.

## Recent outcomes
- Phone 0.2.5 ACTION_VIEW: CSV scores, PDF 1/3, XLSX headers (Total partly offscreen), Word Pages/Text/Edit/Done/View, PPTX 1/2. Downloads/DocsYaar-QA-025 hashes matched after SAF export (results/phone-025). Downloads/DocsYaar-copy.xlsx openpyxl verified 3x2 including Urdu. checks/check_word_roundtrip.py passed.
- Desktop Word read-only original and edited report both 16 pages, 14 inline objects, 1 floating, wrap geometry and text match. Analyzer clean.
- Edited-picture test exposed missing spaces and changed description newlines externally. Fixed; python-docx compared 197 original paragraphs, 10 drawings/media and new bold text. results/mobile-word-fixed.log 13/13.
- Word PreviewWord/office_colors.dart: report 10 pictures and unchanged save, wrap offset tests. results/word-final.log 11/11, word-picture-final.log 6/6, word-analyze.log clean after brace fix. Viewer rebuilt, word-modern.log all three formats passed. Java fallback limited to standard theme1 Aptos, <=8 MiB without embedded fonts. Edit uses original theme. Phone pending.
- Chrome picture.docx: break/alias changes stayed 17 pages. View-only Aptos -> Carlito theme now 16 pages, cover ends correctly. results/word-fixed.log, CheckWordPreview non-theme parts identical.
- Classic Excel View indicators added in sheet_indicators.dart and indicator_painter.dart. results/indicators-test.log 15/15 (both themes, zoom, scroll, edit, unchanged save), indicators-analyze.log clean after brace fixes. Phone pending.
- Raw PDF/text/legacy bounded reads to 24 MiB (large-import.log). Viewer fallback excludes edits/drafts (fallback-home.log 7/7).
- Simulated initial viewer fetch failures requested Classic once per DOCX/XLSX/PPTX without writes (results/fallback-smoke.log).
- Android signature detection and UTF-32 passed results/phase1-import.log, phase1-text.log 17/17 and phase1-unicode.log 11/11 after lint fix.
- Saved and verified DocsYaar-Analysis-and-Roadmap-2027-01-02.md as requested.
- Classic Excel 2/3-color scales, contrast, ranks, averages (500k scan budget), chart percentages and drag. Fixed default black text and test scope/duplication. results/scales-final.log 10/10 and scales-analyze.log clean.
- Fixed lost B1:D1 via viewer_workbook.dart. All 84 cells preserved (results/024-*.log).
- Word Text search, size, RTL, styles and tables passed --reading and office-024.log. themes.js warning remains.
- 0.2.4 superseded.
- 2026-12-31: Word automation stalled, stopped test process. Used ignored results/legacy/probe.doc,xls,ppt from Office PROTTPLN templates. JVM CheckImport passed. Browser --legacy passed. Flutter 15/15 after correcting async wait, analyzer clean.
