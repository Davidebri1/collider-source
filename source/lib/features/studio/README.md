# Studio — Writer, PDF, Sheets

Three document workspaces housed in one container, wired into Collider as a
work surface. Open it from the **Apps** launcher (the Studio disc) or via the
side rail while Studio is active.

```
lib/features/studio/
├── studio_module.dart          the module contract + selector metadata
├── studio_screen.dart          the container: selector + module switcher
├── shared/                     intake, session lifecycle, save/share
├── docs/                       Writer   (Quill + Office engine)
├── pdf/                        PDF      (pdfrx / PDFium + Office engine)
└── sheets/                     Sheets   (PlutoGrid + Office engine)
```

Each module owns its own toolbar, its own file intake (filtered to its own
formats) and its own menus. The container owns only the window chrome and the
selector. Switching modules keeps each one alive, so an unsaved document
survives a trip to Sheets and back.

## Baselines

The rule here is **as-built over from-scratch**: every capability that exists
already, somewhere, is taken rather than re-derived. What is left in this
repository is the app: the model, the chrome, the gestures, the session
lifecycle.

| Concern | Package | Version |
|---|---|---|
| Office engine (DOCX/XLSX/PPTX read+write, formulas, PDF read/write) | `quds_office_engine` | 1.4.0 |
| Rich text engine | `flutter_quill` | 11.6.0 |
| HTML / Markdown / Delta interop | `flutter_quill_delta_from_html`, `vsc_quill_delta_to_html`, `markdown_quill`, `markdown` | — |
| PDF rendering + page manipulation | `pdfrx` (PDFium) | 2.4.5 |
| PDF rasterisation fallback | `pdf` | 3.12.0 |
| On-device OCR | `google_mlkit_text_recognition` | 0.17.1 |
| Grid | `pluto_grid` | 8.1.0 |
| Spell check | Flutter's own `DefaultSpellCheckService` | SDK |

`quds_office_engine` is a complete Office and PDF engine written in pure Dart
(MIT). It reads and writes DOCX, XLSX and PPTX, evaluates Excel formulas
against a dependency graph, reads and writes PDFs including annotations and
incremental save, and carries a lossless PDF page toolbox. It depends on
exactly one package (`crypto`) and keeps `dart:io` out of its public path, so
it adds nothing that can collide with the rest of the tree and still runs on
web.

`intl` was raised from `^0.19.0` to `^0.20.2` — `flutter_localizations` requires
it, and both `flutter_quill` and `pdfrx` need that SDK package. The app only
uses stable `intl` APIs, which are unchanged in 0.20.

### What it replaced

Three things in this repository used to be written by hand and are not any
more:

| Was | Is now |
|---|---|
| A formula engine: tokenizer, parser, AST evaluator, dependency graph, cycle detection, ~45 functions | The engine's formula engine, reached through a thin bridge over this app's own cell model (`sheets/formula/engine.dart`) |
| A hand-written DOCX importer over `archive` + `xml` | The engine's Word reader (`docs/docs_docx_import.dart`) |
| An XLSX codec built on the `excel` package | The engine's sheet serializer (`sheets/io/xlsx_codec.dart`) |

Roughly 110 KB of hand-written code went out, and the capabilities went up:
the formula engine now has Excel's real semantics and a far larger function
library, the Word reader resolves numbering and styles properly, and the XLSX
writer keeps formulas as formulas instead of values.

### Two packages deliberately rejected

- **`sheetifye`** — hard-pins `intl ^0.19.0` and cannot resolve beside
  `flutter_localizations`. It is also four months old.
- **`docs_gee`** — the only other real pure-Dart `.docx` reader, but every
  version needs `archive ^4` + `xml ^7`. It was rejected before the Office
  engine turned up; the engine now does the job with no conflict at all.

## Writer

Quill is the editing engine; everything around it is in `docs/`.

**Editing** — bold, italic, underline, strikethrough, text and highlight
colour, font size and family, H1–H3, bullet/numbered/check lists, blockquote,
code block, indent/outdent, align (incl. justify), clear formatting, undo/redo.
Editable tables via a `x-collider-table` block embed. Images from gallery and
camera. Live word and character count. Find and replace.

**Import** — `.docx`, `.html`, `.md`/`.markdown`, `.txt`, `.json` (stored Delta).

**Export** — **`.docx`**, HTML, Markdown, and Delta JSON via save / share /
open-in.

### Spell check

Flutter's own `DefaultSpellCheckService` is driven directly over the document
text. It is the real OS dictionary (Android `AndroidSpellChecker`, iOS
`UITextChecker`) — offline, free, no package, no API key.

Quill does not expose `SpellCheckConfiguration`, so this cannot be the inline
squiggle-on-the-cursor path; it is a document-wide pass instead:

- documents are chunked (~1200 chars) because the platform channel is slow
  and size-limited;
- chunk-relative offsets are translated to document-relative ones so fixes
  land in the right place;
- `null` from the platform means *unsupported* (web/desktop), and the UI says
  so rather than falsely reporting "no misspellings";
- results are cached and invalidated when the text changes.

No word list is hardcoded and presented as the OS checker.

### `.docx`

**Import** goes through the engine's Word reader, which parses the OOXML
package properly: relationships, numbering definitions, the style cascade,
tracked changes, comments, footnotes, tables and pictures. What survives is
what the file states — headings, lists and list level, alignment,
bold/italic/underline/strike, colour, size, hyperlinks, tables (mapped onto
the same table embed the editor uses) and pictures (written to app storage and
inserted as images).

**Export** writes a real OOXML package through the engine's Word writer, so the
file opens in Word, Pages, LibreOffice and Google Docs, and it carries the
formatting Writer holds: headings, formatted runs, colour, size, alignment,
both kinds of list, quotes and tables.

One wrinkle worth naming: the engine's writer places a few sibling elements
in the wrong order and leaves one required attribute off, which Word usually
repairs silently and a strict consumer rejects. `docs/docs_docx_tidy.dart`
reorders the affected elements against the ECMA-376 sequences before the file
leaves, so what the app writes passes the office skill's OOXML schema
validator with no errors. See "Verification" below.

## PDF

pdfrx is PDFium-backed, so this is real PDF rendering with a real text layer.

- Viewing: continuous scroll, pinch zoom, page counter, jump-to-page,
  fit width/page, rotate, page tint.
- Annotations: per-page text boxes and images placed by drag, per-page notes,
  highlights, ink.
- OCR: per page or whole document, via ML Kit on device. Recognised text is
  placed back as a selectable layer.
- Pages: merge (multi-select intake), split, reorder via a thumbnail strip,
  rotate, delete, duplicate.
- Search, save, share, open-in.

### How a save works now

The Office engine can write into an existing PDF, so the old compromise is
mostly gone:

- **Highlights, ink and notes** are written as **real PDF annotations**,
  appended to the original file. The original bytes are still there character
  for character with the annotations after them, so the document stays
  selectable, searchable and vector, and the file grows by a few kilobytes
  rather than by megabytes. The annotations are also real annotations to any
  other reader, which is what "commenting" means in a PDF.
- **Text boxes, placed images and replaced text** cannot be carried by an
  annotation — an annotation's appearance is a filled box, and replacing text
  inside the page changes the page content itself. A document holding any of
  those falls back to the old route: pages are rasterised at a chosen DPI, the
  overlay is composited on top, and the result is written as an image-based
  PDF.

The fallback is honest about what it costs: **saving a document that contains
a placed image, a text box or a text replacement is lossy**, because those
pages have to be flattened. Everything else is not. Page order, merge/split
and rotate are handled natively by PDFium and stay lossless either way.

## Sheets

The grid is PlutoGrid; the model, the formula engine and the XLSX codec are
the Office engine's, reached through this app's own cell model.

- Virtualised grid with resizable, frozen, auto-fitting rows and columns;
  range selection, shift-extend, fill-down/right.
- Cell types: number, text, boolean, date, formula, with inline editing and
  keyboard commit (Enter/Tab/Escape).
- **Formula engine** — the engine's, with a dependency graph, topological
  recalculation and cycle detection (`#CIRC!`). Verified working: SUM,
  AVERAGE, COUNT, COUNTA, MIN, MAX, COUNTIF, SUMIF, IF, IFERROR, AND, OR,
  ABS, ROUND, LEN, UPPER, TRIM, TEXT, CONCATENATE, VLOOKUP, INDEX, MATCH,
  INDEX+MATCH, and cross-sheet references. Errors surface as `#DIV/0!`,
  `#VALUE!`, `#REF!`, `#NAME?`, `#N/A`.
- Formatting: bold, italic, underline, colour, fill, alignment, number
  formats (general / number / currency / percent / date).
- Undo/redo, clipboard within the app.
- Multiple worksheets per workbook: add, rename, switch, delete.
- I/O: `.xlsx` and `.csv` open, `.xlsx` and `.csv` save/share.

XLSX **style** export covers bold, colour, fill, alignment and number format.
Italic and underline are not carried by the engine's sheet model, so they are
lost on `.xlsx` — they survive in the app and in `.docx`.

## Verification

```
dart analyze lib test       # No issues found
flutter test                # 49 passing
flutter build web --debug   # builds
flutter build apk --debug   # builds
```

Three kinds of check, because "the tests pass" is not the same as "the file
is right":

- **Unit and widget tests** — `test/studio_formula_test.dart`,
  `test/studio_docx_import_test.dart`, `test/studio_export_roundtrip_test.dart`
  (a document exported to `.docx` and `.xlsx` and read back), 
  `test/studio_pdf_annot_test.dart` (a saved PDF keeps its original bytes
  byte for byte and gains real annotations), `test/studio_fixtures_test.dart`,
  `test/studio_grid_render_test.dart`, `test/studio_surface_test.dart`,
  `test/collider_root_test.dart`.
- **A probe of the engine itself** — `tool/probe_quds.dart` drives the
  engine's real classes and checks known answers: 53 assertions over XLSX
  round trips, 25 Excel functions, DOCX build-and-read, and PDF
  annotate/incremental-save/merge/rotate. Run it with
  `C:\Users\D\flutter\bin\cache\dart-sdk\bin\dart.exe run tool/probe_quds.dart`.
- **An outside validator** — the office skill's OOXML schema checker is run
  against the `.docx` the app actually produced
  (`build/sample_export/writer_sample.docx`): *All validations PASSED!*.

### Bugs found by running things

Both of these were invisible to `dart analyze` and to reading the code:

1. **Stale formula ASTs.** The engine cached parsed formulas by cell key
   alone. Editing a formula therefore re-evaluated the *previous* formula
   forever, and never registered its new precedents. The cache is now keyed by
   cell *and* validated against the current formula text, and `_unregisterPrecedents`
   withdraws the edges of a formula that no longer reads those cells.
2. **`INDEX(range, n)` on a one-column range** returned `#REF!` because only
   the one-row case was handled. It now indexes down the column, as Excel does.

And two found in the Office engine's own output, by checking files rather
than trusting claims:

3. **Numeric lookups missed.** The engine's `VLOOKUP`/`MATCH` match a key
   against the cell's own numeric type, so an integer cell never matched a
   numeric key. The bridge normalises numbers to double at its boundary,
   which is what a spreadsheet does anyway — Excel has one numeric type.
4. **The Word writer emitted schema-invalid OOXML** (element order in
   `pPr`, `sectPr`, `lvl` and `numbering`; a missing `w:gutter`). The tidy
   pass in `docs/docs_docx_tidy.dart` fixes it, and the external validator
   confirms it.

## Platform setup

- **iOS** — deployment target raised to **15.5** (ML Kit's floor). Camera,
  photo-library and speech-recognition usage strings added to `Info.plist`.
  An `ios/Podfile` was written with `platform :ios, '15.5'` and
  `EXCLUDED_ARCHS = armv7 i386`, which ML Kit requires.
- **Android** — `minSdk` is Flutter's default; ML Kit needs 21+.

## Known limits

- Spell check and OCR are **mobile-only** (Android/iOS). Both say so plainly
  on other platforms instead of failing silently.
- A PDF that holds a placed image, a text box or a replaced run of text is
  flattened on save, as described above. Highlights, ink and notes are not.
- Italic and underline are lost on `.xlsx` export (the engine's sheet model
  has no field for them). They survive in the app and in `.docx`.
- Multi-user/live collaboration, revision history and cloud sync are out of
  scope, as are the compatibility-mode and archival features of Acrobat.

## A note on `third_party/pdfrx_engine`

`pdfrx_engine` 0.4.4 does not compile on Dart 3.13 — it dereferences a nullable
`PdfFileCache?` inside closures and a `catch`, where Dart cannot promote. A
newer engine would do, but it pulls `archive ^4`, and the fixture generator
still pins `archive ^3` for the whole resolution. A patched copy is vendored
with a three-line fix. See `third_party/pdfrx_engine/PATCH.md` for the full
reasoning and the upgrade path out of it.
