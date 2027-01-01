# Project handoff

- format: cross-agent-handoff/1
- task_status: partial
- handoff: ready
- writer: none
- updated_at: 2027-01-02T01:04:30+05:00

## Project
Identity: DocsYaar — personal, offline, free Android office suite (`.docx`, `.xlsx`, `.pptx` edit; PDF view; CSV exchange) built in Flutter/Dart with `quds_office_engine: 1.5.1` and `quds_office_editor: 1.6.1`.
Map:
- Workspace rules: `AGENTS.md` (root), `office-suite-setup/AGENTS.md` (read-only setup pack; keep generated files outside `office-suite-setup/`).
- Plan & acceptance criteria: `03-PROJECT-PLAN.md`.
- Overview: `README.md`, `04-MILESTONE-0.md`, `06-DOCSYAAR-ANALYSIS-AND-CHANGES.md`, `07-A2-REPORT.md`.
- App: `docs_yaar/` (`pubspec.yaml` version `0.2.4+6`, Dart SDK `^3.14.3`, `crypto: 3.0.7`, `material_ui: 1.1.0`).
- Verification scripts: `checks/`.
- D-drive Flutter wrapper (Windows, 8 GB RAM): `.\flutter-d.ps1` run from workspace root.

## Task
Owner requested push of the current batch to main. End messages with next and remaining items.

## State
Verified:
- Batch based on cb13162. Check Git for current revision. Legacy preview requires bundled viewer.

- Local ARM64 release 0.2.4 (2006), 317417949 bytes, SHA256 41E0083244A623086C83C5325ABF96779B4E151CFCA688BC080FCE3B15ADB05B. Debug signing config. V2, CRC, viewer match, 267 fonts, x2t and all 36 theme binaries verified. No theme source decks.
- Offline viewer rebuilt via node checks/prepare-office.cjs with actual filename and compact header.
- Verified `results/integration/` screenshots visually for `input-1.pptx`, `input-2.docx`, `input-3.docx`, `input-4.xlsx`, `rich.docx`, plus updated `sample.docx`, `marks.xlsx`, `sample.pptx`.
- Samsung SM-A065F updated in place via adb install -r from 0.2.0 (2002) to 0.2.2 (2004). Package verified. MainActivity launch status ok.

Unfinished / unknown:
- Classic Excel View supports common numeric, text and single-range A1 numeric comparison rules, plus standard bars and three-arrow/traffic-light previews. No arbitrary formulas or x14 extensions. Chart panel supports values and simplified single-series column, line, pie and doughnut views. Up to 64 series/1000 points each. Only verified single-series numeric cache edits supported. Conditional preview limited to 256 rules/sheet and 4 MiB XML parts.
- Classic-only style fixes cover common body runs, leading and trailing page breaks (display copy only), `w:background` direct RGB and `themeColor`+`themeTint`/`themeShade`, Latin/complex-script theme typefaces, header/footer theme runs, Excel font/solid fill tints. `quds_office_engine-1.5.1` reads `wrapSquare` and `wrapTight` in word_drawing_io.dart, but layout fidelity is unverified (do not silently swap engines); `office_colors.dart` handles `wrapNone` and `margin`/`page` alignment. Headers on owner files (`picture.docx` has 0 hf parts) and complex PDFs still need comparison. Normalization skips XML parts above 4 MiB.
- CSV/TSV/TXT preview (UTF-8 or BOM UTF-16/32, up to 100k rows, 256 columns, 250k fields, 65536 units/field). CSV/TSV → XLSX (`Save as Excel`, all values kept as text) and XLSX → CSV (`Export active sheet as CSV`, cached values + formula-injection apostrophe) are implemented and unit/widget-tested on desktop; on-device Android SAF saving still pending. Protected inputs unsupported. Legacy coverage limited to local Office notice templates. ODT/ODS/ODP text preview only, 4 MiB content.xml limit, skips empty rows and trailing blank cells. No original formatting or objects. Font aliases approximate only in Flutter, no web viewer change. Mock Android shares only.
- `missing vendor/sdkjs/slide/themes//themes.js` (404 × 3 per PPTX open) confirmed absent in `.tools/zen/public/vendor/sdkjs/slide/themes/`; slides still render embedded `ppt/theme/theme1.xml`.
- In View mode screenshots, `toolbarHideFileName: true` removed the duplicate `Copy.*` title, but the `New Interface theme` tooltip popup and `ONLYOFFICE` logo are still rendered by this web-apps build.
- DOCX Pages canvas still splits emoji. Optional Text view uses native shaping, simple inline styling and tables, skipping images and page geometry. Windows displays region names for flag sequences.
- APK 302.7 MiB, above ~237 MB goal.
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
- No jobs. APK predates Excel, importer and viewer changes.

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
Next: Word pagination and image wrapping. Larger limits need device profiling. Rebuild before installing new changes. Android Step 2A/2B, SAF, legacy shares and Excel headings pending.

## Recent outcomes
- Classic Excel View indicators added in sheet_indicators.dart and indicator_painter.dart. results/indicators-test.log 15/15 (both themes, zoom, scroll, edit, unchanged save), indicators-analyze.log clean after brace fixes. Phone pending.
- Raw PDF/text/legacy 64 KiB blocks, partial reads verified to unchanged 24 MiB cap (results/large-import.log). OfficeActivity javac passed SDK36 after adding existing FileActionsKt. Viewer rebuilt. results/fallback-modern.log view/edit/copy/view passed, fallback-home.log 7/7, fallback-analyze.log clean. Draft/edit excluded from initial JS fallback. Phone pending.
- Simulated initial viewer fetch failures requested Classic once per DOCX/XLSX/PPTX without writes (results/fallback-smoke.log).
- Android signature detection and UTF-32 passed results/phase1-import.log, phase1-text.log 17/17 and phase1-unicode.log 11/11 after lint fix.
- Saved and verified DocsYaar-Analysis-and-Roadmap-2027-01-02.md as requested.
- Classic Excel 2/3-color scales, contrast, ranks, averages (500k scan budget), chart percentages and drag. Fixed default black text and test scope/duplication. results/scales-final.log 10/10 and scales-analyze.log clean.
- Fixed lost B1:D1 via viewer_workbook.dart. All 84 cells preserved (results/024-*.log).
- Word Text search, size, RTL, styles and tables passed --reading and office-024.log. themes.js warning remains.
- 2027-01-01: Rebuilt local 0.2.4 with Excel fix after first theme-size build. No phone connected.
- 2026-12-31: Word automation stalled, stopped test process. Used ignored results/legacy/probe.doc,xls,ppt from Office PROTTPLN templates. JVM CheckImport passed. Browser --legacy passed. Flutter 15/15 after correcting async wait, analyzer clean.
