# Project handoff

- format: cross-agent-handoff/1
- task_status: partial
- handoff: ready
- writer: none
- updated_at: 2027-01-02T18:52:21+05:00

## Project
Identity: DocsYaar — personal, offline, free Android office suite (`.docx`, `.xlsx`, `.pptx` edit; PDF view; CSV exchange) built in Flutter/Dart with `quds_office_engine: 1.5.1` and `quds_office_editor: 1.6.1`.
Map:
- Workspace rules: `AGENTS.md` (root), `office-suite-setup/AGENTS.md` (read-only setup pack; keep generated files outside `office-suite-setup/`).
- Plan & acceptance criteria: `03-PROJECT-PLAN.md`.
- Overview: `README.md`, `04-MILESTONE-0.md`, `06-DOCSYAAR-ANALYSIS-AND-CHANGES.md`, `07-A2-REPORT.md`.
- App: `docs_yaar/` (`pubspec.yaml` version `0.2.9+11`, Dart SDK `^3.14.3`, `crypto: 3.0.7`, `material_ui: 1.1.0`).
- Verification scripts: `checks/`.
- D-drive Flutter wrapper (Windows, 8 GB RAM): `.\flutter-d.ps1` run from workspace root.

## Task
Owner prioritizes file viewing before editing. See 03-PROJECT-PLAN.md Viewer first.
Asked which file. Owner answered "Finals Roll No.slip.PDF" and requested work on DocsYaar viewer. End messages with next and remaining items.

## State
Verified:
- main pushed 4ea7f39 (`Fix PDF display and Word preview rendering`). Legacy preview requires bundled viewer.

- First 0.2.7 predates RTF font fix. Windows Urdu failed, fixed fcharset. CheckImport with RtfPreview and 13 imports passed (viewer-java.log, view-matrix.log).
- Offline viewer rebuilt via node checks/prepare-office.cjs with actual filename and compact header.
- Earlier Office screenshot checks in results/integration/.
- 0.2.9 slip vs PDFium correlation .9298 -> .9896, colored RGB delta 21.7 -> 5.4, original unchanged, left open. CSV zoom/swipe/fit verified. Office sidebar removed, Total visible, larger slides, Word Edit/Done verified unchanged. results/phone-029. Pinch widget tested. Concurrent OOM resolved serially, reader-029-retry.log 24/24, analyze-029 clean, office-029 passed.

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
- No CLAUDE.md. Keep setup pack read-only.

Decisions:
- Asked where to deploy 0.2.3. Owner answered 'jo kaam kr rhy ho isko finish kr ky next agent ky lia files update kr do bss baqi kaam abhe nhi'. Later instruction "push kr do bss" authorizes only publication of this batch.
- Prior 0.2.2 only: owner authorized push and Samsung update with the existing AGPL viewer.
- Asked whether to commit and push this verified batch to origin/main. Owner replied 'Haan, commit aur push karo' on 2026-12-31.
- Stack, offline/privacy constraints, D-drive toolchain, and `org.gradle.jvmargs=-Xmx2G` are owned by `office-suite-setup/AGENTS.md`. Do not modify `office-suite-setup/`.
- Do not initialize a parallel task board or journal; use `03-PROJECT-PLAN.md` for requirements/milestones and `HANDOFF.md` for current state.

Writers / operations:
- Copilot: verified the 65-test Flutter baseline and analyzer. Updated CSV/TSV wide-table fit so 256-column previews can scale below the previous 45% minimum; added a focused regression test. Targeted text/import suite passed 13/13 and analyzer passed. Physical device and release checks remain open.
- Owner requested commit and push of the current verified batch.
- No jobs. Local unpushed ARM64 0.2.9 (2011) installed Samsung SM-A065F. V2/CRC/assets verified. docs_yaar/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk SHA256 5DCAECA5ADFBA4E956ACB40F1AB2DE86310F26F60FCBD504B269EB3AD00F08ED.
- Previous release builds stalled and were stopped at owner request. 0.2.5 APK predates PDF fix. Targeted test previously stalled too.

## Evidence
- First 8 Word/Excel passed. Late PDF repaint fixed, 61 thumbnails passed (pdf-lifetime.log).
- results/odf-rtl-final.log 12/12 text/table tests after correcting EditableText finder. results/odf-final-analyze.log clean after brace fixes. JVM checks used D:/Android Studio/jbr/bin with OfficeImport, OpenDocumentPreview, SafeSave and checks/CheckImport.java.

- results/pdf-reader-026.log 6/6 incl. multi-page. Upgraded slip test to full viewer, visible pixels and search passed 2/2 after fixing controller teardown (slip-view-026.log). Analyzer clean after braces (pdf-026-final.log).
- Bundled fonts 326 MB, themes 15 MB.
- 16 sheet checks passed (sheet-suite.log).
- 5 display tests passed after tint and phantom blank cell fixes (display-final.log).
- Core import, 12 text/home/picker and PDF checks passed.
- Office smoke passed. PPTX themes.js warning remains.
- 0.2.8 fixed queued attachments. Samsung verified CSV, RTF Urdu, PNG, JPEG, WebP after ADB retry. Transition test fixed with pumpAndSettle.

## Next
Owner requested centered slip, true colors, CSV zoom, clean View and tools only in Edit. Continue: verify larger PDFs (native Android PNG composition limited to 1–4 pages), wide-table fit on device, richer layouts and draft timestamps.

## Recent outcomes
- Indirect Contents fix 4ea7f39 recovered text, missed all images. Added inherited PDF resources. Private slip now has text and three non-placeholder images, original references intact. results/pdf-inherit.log 2/2.
- 0.2.5 phone SAF hashes matched (results/phone-025). Excel Urdu copy and check_word_roundtrip.py passed.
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
