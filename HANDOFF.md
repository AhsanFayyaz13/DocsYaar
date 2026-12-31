# Project handoff

- format: cross-agent-handoff/1
- task_status: partial
- handoff: ready
- writer: none
- updated_at: 2026-12-31T17:46:19+05:00

## Project
Identity: DocsYaar — personal, offline, free Android office suite (`.docx`, `.xlsx`, `.pptx` edit; PDF view; CSV exchange) built in Flutter/Dart with `quds_office_engine: 1.5.1` and `quds_office_editor: 1.6.1`.
Map:
- Workspace rules: `AGENTS.md` (root), `office-suite-setup/AGENTS.md` (read-only setup pack; keep generated files outside `office-suite-setup/`).
- Plan & acceptance criteria: `03-PROJECT-PLAN.md`.
- Overview: `README.md`, `04-MILESTONE-0.md`, `06-DOCSYAAR-ANALYSIS-AND-CHANGES.md`, `07-A2-REPORT.md`.
- App: `docs_yaar/` (`pubspec.yaml` version `0.2.2+4`, Dart SDK `^3.14.3`, `crypto: 3.0.7`, `material_ui: 1.1.0`).
- Verification scripts: `checks/`.
- D-drive Flutter wrapper (Windows, 8 GB RAM): `.\flutter-d.ps1` run from workspace root.

## Task
Owner cannot connect phone now. Prioritize offline file opening, colors and styled text across formats over toolbar and APK work. End every message with next and remaining work. No approval assumed for AGPL viewer packaging.

## State
Verified:
- Verified batch based on 5970357 covers 30 paths including this checkpoint. Root AGENTS.md is local.
- `docs_yaar/pubspec.yaml` is at version `0.2.2+4` (committed); `03-PROJECT-PLAN.md` still refers to local Android build `0.2.1` in its 30 Dec 2026 status note.
- Latest built APK: `docs_yaar/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (325.7 MB / 341,476,421 bytes, built 30 Dec 2026 10:49 PM — **does NOT yet include** the 31 Dec `entry.js` View-header tweak). Vendor asset breakdown in `.tools/office-assets/office/vendor/`: `fonts` 326.4 MB, `sdkjs` 258.1 MB, `web-apps` 81.5 MB.
- `docs_yaar/office/entry.js` updated to pass `Office.filename()` instead of hardcoded `'Copy.'+type` and set `customization: { compactHeader: true, toolbarHideFileName: true, help: false, feedback: false, about: false, logo: { visible: false } }` in View mode. Rebuilt `.tools/office-assets/office/app.js` with `node checks/prepare-office.cjs`.
- Verified `results/integration/` screenshots visually for `input-1.pptx`, `input-2.docx`, `input-3.docx`, `input-4.xlsx`, `rich.docx`, plus updated `sample.docx`, `marks.xlsx`, `sample.pptx`.
- No Android device attached (`adb devices` returned empty list).

Unfinished / unknown:
- Classic Excel View supports common numeric and text rules, not arbitrary formula rules, data bars or icon sets. Chart data panel uses bars, not original chart geometry. Up to 64 series/1000 points each. Only verified single-series numeric cache edits supported. Conditional preview limited to 256 rules/sheet and 4 MiB XML parts.
- Classic-only style fixes cover common body runs, leading and trailing page breaks (display copy only), `w:background` direct RGB and `themeColor`+`themeTint`/`themeShade`, header/footer theme runs, Excel font/solid fill tints. `quds_office_engine-1.5.1` reads `wrapSquare` and `wrapTight` in word_drawing_io.dart, but layout fidelity is unverified (do not silently swap engines); `office_colors.dart` handles `wrapNone` and `margin`/`page` alignment. Headers on owner files (`picture.docx` has 0 hf parts) and complex PDFs still need comparison. Normalization skips XML parts above 4 MiB.
- CSV/TSV/TXT preview (UTF-8 or BOM UTF-16, up to 100k rows, 256 columns, 250k fields, 65536 units/field). CSV/TSV → XLSX (`Save as Excel`, all values kept as text) and XLSX → CSV (`Export active sheet as CSV`, cached values + formula-injection apostrophe) are implemented and unit/widget-tested on desktop; on-device Android SAF saving still pending. Legacy DOC/XLS/PPT, OpenDocument and protected inputs unsupported. Font aliases approximate only in Flutter, no web viewer change. Mock Android shares only.
- `missing vendor/sdkjs/slide/themes//themes.js` (404 × 3 per PPTX open) confirmed absent in `.tools/zen/public/vendor/sdkjs/slide/themes/`; slides still render embedded `ppt/theme/theme1.xml`.
- In View mode screenshots, `toolbarHideFileName: true` removed the duplicate `Copy.*` title, but the `New Interface theme` tooltip popup and `ONLYOFFICE` logo are still rendered by this web-apps build.
- `rich.docx` emoji fallback issue remains (monochrome glyphs, box for skin-tone modifier, split `P K`, split technologist emoji).
- APK size is 325.7 MB compressed (over the plan's ~237 MB comparison point); font pruning has not been attempted.
- Physical Android verification for Step 2A (all routes, scroll/zoom restore, hashes/draft timestamps) and Step 2B remains open (no phone connected).
- Release APK has not been rebuilt after the `entry.js` tweak.
- No `CLAUDE.md` was created because `office-suite-setup/AGENTS.md` exists and generated files must stay outside `office-suite-setup/`.

Decisions:
- Asked whether to commit and push this verified batch to origin/main. Owner replied 'Haan, commit aur push karo' on 2026-12-31.
- Stack, offline/privacy constraints, D-drive toolchain, and `org.gradle.jvmargs=-Xmx2G` are owned by `office-suite-setup/AGENTS.md`. Do not modify `office-suite-setup/`.
- Do not initialize a parallel task board or journal; use `03-PROJECT-PLAN.md` for requirements/milestones and `HANDOFF.md` for current state.

Writers / operations:
- None running. Antigravity finished verifying and fixing lints on Codex's CSV exchange changes (`table_exchange.dart`, `office_colors.dart`, `text_import_test.dart`).

## Evidence
- `flutter analyze --no-pub` (2026-12-31, outside sandbox): **No issues found** (9.2s).
- Full Flutter regression suite `test/ tool/word_picture_test.dart tool/sheet_preview_test.dart tool/reading_test.dart --concurrency=1` (2026-12-31, outside sandbox): **53/53 passed** (2m21s; `Field-reports.docx` reports `Word pages 30`). `git diff --check` clean.
- Inspected `.tools/office-assets/office/vendor/fonts/` (267 numbered files, 326 MB, no `AllFonts.js` in that dir) and `vendor/sdkjs/slide/themes/src/` (15 MB, `themes.js` absent upstream).
- `results/sheet-suite.log` / `sheet-final*.log` (Codex): **16 passed** (`sheet_preview_test.dart` 2/2, analyze clean; only B3, B6 and linked chart point changed). Input: `PYTHONPATH=.tools/fixtures python -B checks/create_sheet_preview.py`.
- `results/display-final.log` / `display-analyze.log` (Codex): **5/5 passed** (`office_colors_test.dart`, `reading_test.dart`, 30-page edits/reopen). Prior `color-before.log` failure (`FFFF00` vs `95B3D7`) and phantom cell strict-save refusal fixed (`color-save.log`, `pages-breaks.log`).
- `results/core-import.log`, `core-text-test.log`, `pdf-nav-test.log` (Codex): JVM `CheckImport` passed; 12/12 text/home/picker tests passed; `pdf_test.dart` passed (3-page, Urdu digit jump, reading mode).
- `node checks/office-smoke.cjs` (2026-12-31, twice): **passed** before/after `entry.js` edit (`sample.docx` 4.7s, `marks.xlsx` 6.7s, `sample.pptx` 6.7s). Known warning: `themes.js` 404 × 3 per PPTX. `prepare-office.cjs` passed.
- Prior logs (not re-run): `step2-test.log` (35/35), `step2-repeat.log` (5 hashes verified), `original-build.log` (arm64-v8a release APK 325.7 MB). `adb devices`: empty.

## Next
Check git status and origin/main for the verified batch before resuming. Once published, await owner request for APK rebuild and viewer packaging approval. Verify Step 2A/2B and CSV saving when phone available.

## Recent outcomes
- 2026-12-31: Codex checked 30 paths, empty index and remote main at 5970357 before publication.
- 2026-12-31: Antigravity recorded 53/53 passing and clean analysis after CSV exchange and Word fixes.
- 2026-12-31: Word theme backgrounds and trailing page breaks corrected on display copies.
- 2026-12-31: Added worksheet rule previews, chart data panel, guarded edits and CSV exchange.
- 2026-12-31: Improved import detection, text reading, theme colors, styles, pagination and page navigation.
