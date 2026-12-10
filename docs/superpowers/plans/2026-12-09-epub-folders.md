# Fixed-layout EPUB and watched folder — implementation plan

**Date:** 2026-12-09
**Base:** `origin/main` at `08b4cf1`. Every line number was read there.
**Design:** [local formats: CBR/RAR, EPUB and folders](../specs/2026-11-09-local-formats-cbr-epub-folders-design.md),
owner-accepted 2026-11-10. Its CBR part shipped in #477 (`ed78050`). This plan covers the other two
parts. The design owns the behaviour; this plan says how to build it and where the design no longer
fits.
**Status:** plan only. No Swift was changed, built or run for it.

**Goal.** The reader can import a comic EPUB like any CBZ. The reader can also pick one folder in
Files, and MangaCarta copies in the comics it finds there, now and each time the app is opened.

**How.** An EPUB becomes another `LocalArchiveReading` over the existing ZIP reader, so it goes through
the same staging, identity and commit as today. The folder is only a place to import *from*: pages are
always copied, so nothing the reader is reading depends on it.

**Slices.** Five pull requests, each mergeable alone. No new dependency and no paid Apple membership.

| # | Slice | Reader sees |
|---|---|---|
| 1 | EPUB parser and safe XML | Nothing yet |
| 2 | EPUB import | EPUB files import and open |
| 3 | Import groundwork: shared registration, responsive store, single-file delete, banner accessibility | VoiceOver reads import progress |
| 4 | Folder model: bookmark, scan, reconcile | Nothing yet |
| 5 | Folder in Settings, launch and foreground scans | The watched folder |

Slices 1→2 and 3→4→5 are separate chains. Slice 5 scans EPUB files only if slice 2 has merged.

## 1. Questions for the owner

1. **Should an EPUB set the title's reading direction?** Most manga EPUBs say which way their pages
   turn. Today only ComicInfo and Sources can set a title's mode, so an EPUB would open in the default.
   - Yes: "right to left" and "left to right" in the file set the mode, once, if the title has none.
   - No: the reader sets it by hand.
   - **Recommended: yes.** Needs ADR-0026 Amendment 2 (section 9). Needed before slice 2.
2. **What if a fixed-layout EPUB also has a few pages with no picture, such as a contents or copyright
   page?** The app shows pictures only, so it cannot show those pages.
   - Skip them, import the rest, and say how many were left out.
   - Refuse the whole book.
   - **Recommended: skip and say so**, and only for books that declare fixed layout. Needed before
     slice 1.
3. **Before the first copy from a chosen folder, ask with the number and size?** For example, "Copy 214
   files (18.2 GB) into MangaCarta?" Copies take space beside the originals, and each becomes a Library
   title.
   - Ask once per folder. Files added later copy without asking.
   - Copy at once.
   - **Recommended: ask once.** Needed before slice 4.
4. **Should an automatic scan download files that are still in iCloud?** Opening the app could
   otherwise start a large download, possibly over mobile data.
   - Automatic scans skip them and show how many are waiting. **Scan now** downloads them.
   - Every scan downloads them.
   - **Recommended: skip until Scan now.** Other providers do not always tell the app whether a file is
     on the device, so this can be promised for iCloud only. Needed before slice 4.
5. **Should files in a subfolder be grouped as one series when they carry no series name?** The accepted
   design says no: each file without a `Series` is its own title. With folders that matters more. A
   "One Piece" folder of 100 untagged CBZ files becomes 100 Library titles.
   - Keep the rule.
   - Use the subfolder's name as the series. Folders such as "Downloads" would then group unrelated
     books.
   - **Recommended: keep the rule.** A title's identity comes from its series name, so grouping later
     would need a migration like `LocalSeriesMigration`. Say now if you want it. Needed before slice 4.

**Already settled, so not asked.** Copies, not references. One folder. Scans only at launch, on return
to the app, and on **Scan now**. A file that disappears from the folder keeps its copy until the reader
deletes it. An undeclared EPUB is accepted only when every spine item is exactly one picture. Two
consequences to know:

- The design's folder list is CBZ, ZIP, CBR, RAR and EPUB. **PDF is not in it**, though PDF imports by
  hand.
- A changed file, even one with only edited tags, has a new identity. Both copies stay, and within a
  series the older one shows as a second entry until the reader deletes it.

## 2. Where the design is stale or wrong

Paths are relative to `MangaCarta/` unless they say otherwise.

| Design says | Found | Plan |
|---|---|---|
| The project has no package manager; CBR adds the first package | Shipped. `CLAUDE.md` and `README.md:3` still say "no third-party dependencies". | Slice 2 fixes both, and adds CBR to them |
| `LocalArchiveEntry` has four fields, the protocol two methods | Entries also have `index`, and readers have `chapters()` (`Services/LocalArchiveReading.swift:5-23`) | EPUB conforms to the shipped shape |
| `LocalItemFormat` includes `epub` | Cases are `zip, rar, pdf` (`Models/LocalItemRecord.swift:76`) | Slice 2 adds `epub` |
| ZIP limits cover an EPUB | **Not enough.** The total counts each archive entry once (`Services/ZipArchiveReader.swift:229`), but one large picture can be used by thousands of EPUB pages. | Budget by *page*, not entry (section 4) |
| ZIP entries respect their size limits | A **stored** entry is returned at its compressed size without comparing the declared one (`:95-96`), so it can exceed the 128 MiB entry limit | Slice 1 refuses a mismatch as corrupt |
| Free space is checked before each extraction | For RAR only (`Services/LocalLibraryStore.swift:234`, `:252`) | EPUB checks too. ZIP is unchanged. |
| Corrupt archives get stable error text | A ZIP that fails *while reading a page* throws a raw `ZipArchiveError`, which `message(for:)` does not handle (`Models/LocalImportViewModel.swift:181-192`), so the reader sees system text | Slice 2 maps it to the existing "Not a supported archive" |
| XHTML pages are `body → img[src]` with no other text | **Refuses common real files.** See the next section. | Corrected rule in section 5.2 |
| XHTML has "exactly one raster image reference" | KCC's Panel View repeats the same picture on the page | Count *distinct* pictures |
| Title and cover from the OPF; ComicInfo wins | Reading direction and protected EPUBs are not mentioned | Question 1; section 4 |
| OPF "series/number/volume" | A series position stored as `number` would count as a **chapter** for read state and MyAnimeList (`Services/LocalLibraryStore.swift:509-512`, `Services/HistoryStore.swift:198-204`). Finishing volume 3 would report chapter 3. | Store it as **volume** only |
| Declare `com.mangacarta.epub` | iOS already has `UTType.epub`, `org.idpf.epub-container`. It conforms to `public.data` and `public.composite-content`, not ZIP. | Use the system type. Declare nothing. |
| `bookmarkData(options: .withSecurityScope)` | **Not available on iOS** (`NSURL.h:758`) | Plain bookmark options |
| Picker is `UIDocumentPickerViewController` | Every picker is SwiftUI `.fileImporter` | `.fileImporter` with `.folder` |
| "Delete imported copy" goes through `LocalLibraryDeletion` | **Not safe for one file of a series.** `delete(itemId:)` with a member's id removes its files, finds no Library item by that id, and leaves the series with stale chapters, or an empty title if it was the last (`Services/LocalLibraryDeletion.swift:15-28`) | Slice 3 adds a single-file delete |
| Scans do not run beside an import | Nothing enforces it. The store is an actor and ZIP and RAR imports never suspend inside their page loop, so **opening a local chapter waits for the whole file** (`Services/LocalLibraryStore.swift:243-271`, `:521`). Tolerable for one tap, not for a scan at launch. | Slice 3: one import at a time, pausing between pages |
| Banner exposes progress as a value; errors are announced and dismissible | Its label is fixed as "Importing files", which replaces the file name and progress. Errors cannot be dismissed and are not announced (`Views/Components/LocalImportBanner.swift:31-39`). | Slice 3 |
| Ignore hidden files in the folder | Files waiting in iCloud can appear as hidden `.name.cbz.icloud` | Recognise that one pattern |
| `DocumentTypeTests.infoPlistDeclaresFormats`, `LocalImportViewModelTests.routesOpenedFormats` | Both are in `MangaCartaTests/LocalItemFormatTests.swift:108-147` | Extend them there |

**Still correct:** identity from SHA-256, staging and atomic move, ComicInfo at the root only, series
grouping, cover fallback, history kept on delete, and importing without any per-file Xcode entry for
`Models/`, `Services/` and `Views/Components/`.

### Real files the original page rule would refuse

Checked on 2026-12-09 against each tool's source:

| Tool | Writes | Original rule |
|---|---|---|
| [calibre](https://github.com/kovidgoyal/calibre/blob/5b86d30b7d42ea254163d5675833e1921784e083/src/calibre/ebooks/oeb/transforms/cover.py) default cover page | XHTML body containing `<svg><title>…</title><image xlink:href>` | Refused: no `img`, and the `title` counts as text |
| [Kindle Comic Converter](https://github.com/ciromattia/kcc/blob/25413b69143655c41784682909fc85163f6a54e5/kindlecomicconverter/comic2ebook.py), Kindle profiles | `<div style="display:none;">.</div>` before each picture | Refused: the hidden "." is text |
| Same, with Panel View | The page's picture repeated for each panel | Refused: several references |

A trial of the corrected rule on these shapes gave one picture and no text for each. KCC also writes
`page-progression-direction`, and, outside Kindle profiles, a `series` collection whose position may be
a volume, a chapter, or "volume.chapter".

## 3. What does not change

- **Existing files.** `item.json` gains no required field. Old records decode as today and are never
  rewritten. CBZ, ZIP, RAR and PDF keep their reading paths and titles.
- **Identity.** Still the first 32 hex characters of the file's SHA-256. An EPUB already imported as a
  renamed `.zip` is a duplicate, not a second title.
- **Progress.** Read marks and positions stay keyed by the same Listing and chapter ids. No code here
  writes to `HistoryStore`.
- **Position-based chapter labels can shift** when a new file joins a series, as today. Those labels
  never count as chapter numbers, so read state does not move.
- **Older builds.** One without `epub` cannot decode an EPUB record, so the title is missing until the
  newer build returns. Nothing is deleted. #477 has the same property for RAR.

## 4. Untrusted input

Everything inside an EPUB or a chosen folder is untrusted.

| Attack or fault | Handling | Proved by |
|---|---|---|
| Too many entries, huge output, high ratio, ZIP64, encrypted ZIP | Existing ZIP limits: 10,000 entries, 512 MiB archive and output, 128 MiB per entry, ratio 10,000 | `ZipArchiveReaderTests`, unchanged |
| Stored entry larger than it declares | Refused as corrupt, for every ZIP-based format | `testStoredEntryWithMismatchedSizeIsCorrupt` |
| **One picture reused by thousands of pages** | At most 10,000 pages. The sum of page sizes, counted per page, must fit 512 MiB, checked before anything is written. | `repeatedImageCountsTowardTheBudgetPerPage` |
| Spine listing one item twice | Refused; [EPUB 3.3](https://www.w3.org/TR/epub-33/) forbids it | `duplicateSpineReferenceIsRefused` |
| Fallback loop | Visited set; refused | `fallbackCycleIsRefused` |
| Large XML | Size checked from the entry before decoding: `container.xml` 64 KiB, OPF 8 MiB, `encryption.xml` 4 MiB, page document 1 MiB, 64 MiB of page documents in total. Depth 128; 200,000 elements per document. | `xmlLimitsAreEnforcedBeforeDecoding` |
| Entity expansion ("billion laughs") | Parsing stops at the **first** internal entity declaration. Foundation alone is not enough: in a macOS trial it refused nested expansion, but accepted 20,000 uses of one 100 KB entity after 1.8 s. | `entityDeclarationStopsParsing` |
| External entity, external DTD | External loading stays off. In the trial the file was not read and the reference vanished. An ordinary XHTML 1.1 `DOCTYPE` still parses. | `externalEntityIsNeverLoaded`, `xhtmlDoctypeWithNamedEntitiesParses` |
| `../` in an EPUB link | Resolved inside the archive. A link that climbs above the root is refused, including when percent-encoded. | `linksCannotLeaveTheArchive` |
| ZIP path traversal | Already refused. EPUB entry names are also never used as file names: pages are `0001.<type>`, the type taken from the bytes. | Existing tests, `pageFilesUseGeneratedNames` |
| Symlink in a ZIP | Its content is only its target's text, so it fails the picture check. Nothing is created under its name. | `symlinkEntryIsNotAPage` |
| Pictures on the network, `file:` or `data:` | Refused before any lookup. No WebKit, no request. | `remoteAndFileImagesAreRefused` |
| Copy-protected EPUB | Refused when `META-INF/encryption.xml` lists anything but the two font-obfuscation methods, cannot be parsed, or when `sinf.xml` or `license.lcpl` is present. `rights.xml` alone is not proof. No decryption, ever. | `protectedBooksAreRefused`, `obfuscatedFontsAreAllowed` |
| Enormous picture dimensions | `ImageCache.withinPixelLimit` (100 megapixels) before any decode, for pages and cover. The reader would refuse it later anyway. | `oversizedPictureRefusesTheBook` |
| Full disk | 32 MiB reserve beyond the remaining output, before every page | `spaceIsCheckedBeforeEveryPage` |
| EPUB that is really a directory | Refused before copying | `directoryEPUBIsRefused` |
| **Folder:** symlink to elsewhere, or a loop | Links are never followed. The path is checked against the root again just before opening. | `symlinksAreNeverFollowed`, `fileSwappedForALinkIsRefused` |
| **Folder:** huge or deep tree | 10,000 archives, 100,000 items visited, 16 levels. Past a limit the scan is *incomplete*: it imports what it found, says so, and marks nothing missing. | `limitsMakeTheScanIncomplete` |

The XML trial ran on macOS. Slice 1's tests repeat it on the simulator, and those are the proof.

## 5. Shared design

### 5.1 Safe XML (slice 1)

New file `Services/UntrustedXML.swift`:

```swift
enum UntrustedXMLError: Error, Equatable { case tooLarge, tooDeep, forbiddenEntity, malformed }

struct XMLElementStart { let name: String; let namespace: String?; let attributes: [String: String] }

enum UntrustedXML {
    struct Limits { var maxBytes: Int; var maxDepth = 128; var maxElements = 200_000 }
    static func parse(_ data: Data, limits: Limits, namespaces: Bool,
                      start: @escaping (XMLElementStart) throws -> Void,
                      text: @escaping (String) -> Void,
                      end: @escaping (String) -> Void) throws
}
```

`ComicInfo.parse` moves onto it with a 4 MiB limit and namespaces off. A ComicInfo that breaks a limit
is ignored, as a malformed one is today. Its existing tests must pass unedited.

### 5.2 EPUB package (slice 1)

New files `Models/EPUBPackage.swift` and `Services/EPUBArchiveReader.swift`:

```swift
enum EPUBError: Error, Equatable, Sendable {
    case malformed(String)        // for tests and logs; never shown
    case protected
    case notFixedLayout
    case externalPages
    case tooLarge
}

struct EPUBMetadata: Equatable, Sendable {
    var title: String?
    var creators: [String]
    var summary: String?
    var series: String?
    var seriesPosition: String?
    var readingMode: ReadingMode?        // question 1
}

struct EPUBPackage: Equatable, Sendable {
    let metadata: EPUBMetadata
    let pages: [LocalArchiveEntry]       // spine order; an entry may repeat
    let cover: LocalArchiveEntry?
    let skippedPageCount: Int            // question 2
}

struct EPUBArchiveReader: LocalArchiveReading {
    let package: EPUBPackage
    init(zip: ZipArchiveReader) throws
    static func recognizes(_ zip: ZipArchiveReader, source: URL) -> Bool
    // chapters() returns one chapter named "Root" holding package.pages
}
```

**Recognising.** The bytes must be a ZIP. It is an EPUB when its `mimetype` entry (at most 64 bytes,
trimmed) is `application/epub+zip`, or the file name ends in `.epub`. A CBZ that merely contains a
`META-INF` folder stays a CBZ. PDF and RAR are still detected first, from their bytes.

**Reading order.**

1. Refuse entry names that are equal after Unicode normalisation; links would be ambiguous.
2. Check protection.
3. Parse `container.xml` and take the first `application/oebps-package+xml` root file.
4. Parse the OPF: metadata, manifest, spine.
5. Resolve each spine item to a picture.

**Links.** Drop the fragment and query. Refuse a scheme, a leading `/` or `//`, a NUL, a backslash and an
encoded slash. Percent-decode once. Resolve `.` and `..`. Match the entry exactly, then by normalised
Unicode, never by letter case.

**One page.** Follow the spine item to a picture, an XHTML document or an SVG document, using the
manifest `fallback` chain when the item is neither. In a document, look only inside `body` or the root
`svg`:

- Pictures are XHTML `img[src]` and SVG `image` with `href` or `xlink:href`, including an SVG *inside*
  XHTML. The link must name a manifest item.
- Text inside `title`, `desc`, `metadata`, `style` or `script`, or under `hidden` or an inline
  `display:none`, is ignored.
- `object`, `iframe`, `video`, `audio`, `canvas`, `foreignObject` and drawn SVG shapes make the page
  unsupported. Dropping them would show a wrong picture.

| The page has | Declared fixed layout | Not declared |
|---|---|---|
| One distinct picture, no visible text | Page | Page |
| One picture **and** visible text | Refuse the book | Refuse |
| Two or more distinct pictures | Refuse | Refuse |
| No picture, nothing unsupported | Skip and count (question 2) | Refuse |
| Anything unsupported | Refuse | Refuse |

- "Refuse" is `notFixedLayout`. A declared book is also refused when no page remains or more pages are
  skipped than kept.
- Text with a picture is refused, not skipped: a picture book with live captions would lose its story.
- Spine items marked `linear="no"` are not pages and are not checked. The spec lets a reading app skip
  them, and covers and contents pages are often marked so.
- Declared means `rendition:layout` is `pre-paginated`. Explicit `reflowable` is treated as undeclared,
  as the spec does.

**Metadata.** `dc:title`, `dc:creator`, `dc:description`. Series comes from an EPUB 3
`belongs-to-collection` whose type is `series`, or which has a position and no type; then from
calibre's `calibre:series` and `calibre:series_index`. `page-progression-direction` gives the mode:
`rtl`, `ltr`, and nothing for `default` or absent. Cover: the manifest item with `cover-image`, else the
EPUB 2 `<meta name="cover">`.

### 5.3 Import (slice 2)

`importArchive` (`Services/LocalLibraryStore.swift:171-225`) gains one branch after RAR. `importImages`
replaces its `isRAR` checks with two values:

```swift
struct LocalImportRules {
    let isStrict: Bool                   // check space, decode every page, propagate metadata errors
    static func rules(for format: LocalItemFormat) -> LocalImportRules   // zip: false; rar, epub: true
}
struct LocalEmbeddedMetadata {           // nil except for EPUB
    let comicInfo: ComicInfo
    let cover: LocalArchiveEntry?
}
```

- `mapRAR` becomes `mapReader` and also maps `EPUBError` and `ZipArchiveError`.
- **Merging.** Each root ComicInfo value wins when present; OPF values fill the gaps; then the file
  name. The result is stored in the existing `comicInfo` field, so grouping, search and details work
  unchanged. `seriesPosition` fills **volume**, never `number`. Direction is stored as the matching
  `manga` value, which only `ComicInfo.readingMode` reads.
- **Cover.** ComicInfo `FrontCover`, then the OPF cover, then the first page that decodes. A bad cover
  falls through to the next; it never fails the import.
- **Strict decode** means `withinPixelLimit` and then `UIImage(data:)`.
- `LocalImportResult.imported` also carries `skippedPageCount`. It is shown once and not stored.

| Error | Text |
|---|---|
| `protectedEPUB` | "This EPUB is copy-protected, so MangaCarta can’t import it." |
| `reflowableEPUB` | "This EPUB is a reflowable text book; MangaCarta supports image-based comic EPUBs." (the design's text) |
| `externalEPUBPages` | "This EPUB’s pages aren’t inside the file." |
| `oversizedEPUB` | "This EPUB is too large to import." |
| `unreadableEPUB` | "Could not read this EPUB." |
| Notice, not an error | "*name*: imported without 2 pages that have no picture." |

### 5.4 One import at a time, without blocking the reader (slice 3)

- The store serialises `importArchive` through a first-in, first-out gate, the same shape as
  `RARDecodeGate`. A manual import therefore waits for at most the file a scan is on.
- `importImages` becomes `async` and calls `Task.yield()` after each page, so a page request from the
  reader runs in between.
- Yielding means something else can happen mid-import. Just before the final move, check for an
  existing record again and return `.duplicate`, as the PDF path does (`:386-389`).
- The work in `LocalImportViewModel.importOne` that updates the Library and seeds the mode (`:99-126`)
  moves to `Services/LocalImportRegistrar.swift`, unchanged. Manual imports and scans both call it.

```swift
@MainActor struct LocalImportRegistrar {
    func register(_ record: LocalItemRecord, in store: LocalLibraryStore) async
}

// LocalLibraryDeletion gains:
func deleteImportedFile(itemId: String) async throws
```

`deleteImportedFile` removes one record. If other files of its series remain, it refreshes the Library
item's title, cover and chapters. If it was the last, it takes the existing whole-title path. History is
kept either way.

### 5.5 Folder model (slice 4)

New `Models/LocalFolderRecord.swift`:

```swift
struct LocalFolderRecord: Codable, Equatable, Sendable {
    let id: UUID
    var bookmark: Data
    var displayName: String
    var importsConfirmed: Bool           // question 3
    var lastScanAt: Date?
    var entries: [LocalFolderEntry]
}

struct LocalFolderEntry: Codable, Equatable, Sendable {
    var path: String                     // relative to the folder, never absolute
    var size: Int64
    var modifiedAt: Int64                // whole seconds
    var itemId: String?
    var olderItemIds: [String]           // copies from earlier versions of this file
    var failure: String?
    var isMissing: Bool
}
```

- `Services/LocalFolderBookmarkStore.swift` keeps `local-folder.json` in Application Support:
  `{ "version": 1, "folders": [...] }`, written atomically. It is an array because the design asked for
  room to grow; the app uses the first. An unreadable or newer file is moved aside as `RepositoryStore`
  does, and the reader chooses the folder again. Nothing imported is touched.
- `Services/LocalFolderAccess.swift` is the only code that touches bookmarks:

```swift
enum LocalFolderAccessError: Error, Equatable { case permissionLost, unavailable }

protocol LocalFolderAccessing: Sendable {
    func makeBookmark(for url: URL) throws -> Data
    func open(_ bookmark: Data) throws -> LocalFolderLease   // URL, refreshed bookmark if stale
}
```

  A `LocalFolderLease` calls `stopAccessingSecurityScopedResource()` exactly once, on `close()` or
  `deinit`. A bookmark is made only while access is open. A stale one that still resolves is renewed
  silently.
- `Services/LocalFolderScanner.swift` lists the tree and returns files plus `isComplete`. Any listing
  error makes it incomplete. Relative paths come from path components, not from cutting a string: in a
  trial the folder was `/var/…` while its files came back as `/private/var/…`.
- `Models/LocalFolderReconciler.swift` is a pure function from the old entries, the listing and the ids
  still in the store to a plan:

| Found in the folder | Action |
|---|---|
| Path, size and time unchanged; copy present | Nothing |
| Unchanged; **the reader deleted the copy** | Nothing. The row offers **Import again**. |
| Unchanged; failed last time | Nothing until **Scan now** |
| New | Import |
| Changed size or time | Import. A new id moves the old one to `olderItemIds`; the same id only updates the entry. |
| In iCloud, not downloaded | Automatic scan: count it. **Scan now**: import (question 4). |
| Recorded, not listed, scan **complete** | Mark missing. Delete nothing. |
| Recorded, not listed, scan **incomplete** | Leave as it was |
| New path whose import is a duplicate of a *missing* entry's copy | The file was moved. Drop the missing entry. |
| The same copy at two paths, one gone | Not missing |

**Folder rules**

- Every archive is one item, at any depth up to 16. Subfolders do not name or group anything (question
  5). Hidden files, `__MACOSX` and package contents are ignored.
- Files are imported in natural path order, so "Vol 2" comes before "Vol 10". Chapter order *inside* a
  series is unchanged: volume, number, then file name (`Services/LocalLibraryStore.swift:490-498`).
- Files are read through the existing coordinated copy (`:157-165`), which is also what downloads them.

**Cancellation and partial failure**

- The record is saved after **every** file. Finished files stay; the one in progress rolls back through
  staging.
- One bad file records its error and the scan goes on. Running out of space stops the scan, keeps the
  rest for next time, and is not recorded against a file.
- Leaving the app cancels the scan, so no file is held open while suspended. The next visit continues.
- **Cancel** tapped by the reader also clears `importsConfirmed`, so the app does not start again on its
  own. The row then says how many files are waiting and offers **Import**.
- If the app is killed between the commit and the save, the next scan finds the file is a duplicate and
  links it.

### 5.6 Coordinator (slice 5)

```swift
enum LocalFolderScanTrigger { case launch, foreground, reader }

enum LocalFolderStatus: Equatable {
    case none
    case idle
    case scanning(completed: Int, total: Int, fileName: String?)
    case needsConfirmation(files: Int, bytes: Int64)
    case needsFolder(LocalFolderAccessError)
}

@MainActor final class LocalFolderCoordinator: ObservableObject {
    func choose(_ url: URL) async
    func confirmImports() async
    func scan(_ trigger: LocalFolderScanTrigger)   // does nothing while one is running
    func cancelByReader()
    func suspendForBackground()
    func importAgain(path: String) async
    func deleteImportedCopy(itemId: String) async throws
    func stopWatching()                            // forgets the folder, keeps every copy
}
```

- **Launch:** after `LocalSeriesMigration.run` in `MangaCartaApp.swift:372`, so identities are settled.
- **Return:** on `.active`, only if the app was in the background since the last scan. A notification
  banner or the app switcher also ends in `.active` and must not start one (ADR-0010).
- **Leave:** on `.background`, beside the other stops (`:451-458`).
- Before each file, wait until `LocalImportViewModel` is idle, so the reader's own import goes first.
- **Choose folder again** keeps the entries when any recorded path exists in the chosen folder;
  otherwise it starts fresh.
- Scans do **not** record `local_import_finished`. The analytics design defines it as a finished import
  batch, and an automatic scan is not something the reader did.

## 6. The slices

Shared rules:

- Write each test first and see it fail.
- New files in `Models/`, `Services/` and `Views/Components/` need no project edit. New files in
  `MangaCartaTests/` and `MangaCartaUITests/` need `xcp add-file` with the matching target. Check
  `git diff --stat` right before `git add`.
- Run on the iPhone 17 Pro simulator, iOS 26.5.
- Every test is hermetic. Build EPUB files in the test with a small stored-ZIP writer, and pictures with
  `UIGraphicsImageRenderer`, as `LocalRARImportTests` does. No real book goes in the repository.
- Mutation manifests go in `docs/superpowers/specs/epub-folders-slice-N-mutations.json`. Paste the table
  into the PR.
- CI builds with Xcode 16.4 and Swift 6.0: no isolated conformances, `nonisolated(nonsending)`,
  `@concurrent` or `Task.immediate`; and no `Mutex`, which needs iOS 18. `XMLParser` and its delegate
  stay inside one synchronous call.

### Slice 1 — EPUB parser and safe XML

Nothing calls the EPUB reader yet. Two existing behaviours change, and the PR must say so: a stored ZIP
entry with a false size is refused, and ComicInfo is parsed with limits.

**Files**
- Create `Services/UntrustedXML.swift`, `Models/EPUBPackage.swift` and
  `Services/EPUBArchiveReader.swift`.
- Modify `Services/ZipArchiveReader.swift` (stored size) and `Models/ComicInfo.swift`.
- Create `MangaCartaTests/UntrustedXMLTests.swift`, `MangaCartaTests/EPUBPackageTests.swift` and
  `MangaCartaTests/EPUBFixture.swift` (the in-memory builder). Extend `ZipArchiveReaderTests` and
  `ComicInfoTests`.

**Tasks**
- [ ] Safe XML, then ComicInfo on top of it.
- [ ] Stored-entry size check.
- [ ] Fixture builder: entries in any order, any OPF, optional `encryption.xml`.
- [ ] Links, container, OPF, protection, spine, page documents, budget, metadata.
- [ ] A fixture for each shape in section 2: calibre's cover, KCC Kindle, KCC Panel View, a plain
  `<img>` page, a standalone SVG page.

| Test | Proves |
|---|---|
| `UntrustedXMLTests/entityDeclarationStopsParsing` (nested and repeated) | Entity expansion |
| `…/externalEntityIsNeverLoaded` (points at a real temporary file) | External entities |
| `…/xhtmlDoctypeWithNamedEntitiesParses` | Ordinary EPUB 2 pages work |
| `…/depthAndElementLimits` | Limits |
| `ComicInfoTests` existing cases unedited, plus `entityDeclarationIsIgnoredLikeMalformed` | No regression |
| `ZipArchiveReaderTests/testStoredEntryWithMismatchedSizeIsCorrupt` | Entry size |
| `EPUBPackageTests/spineOrderWinsOverZIPOrder` | Design test 6 |
| `…/acceptsRealToolPageShapes` (one case per shape) | Section 2 |
| `…/resolvesFallbackToPicture`, `fallbackCycleIsRefused` | Design test 8 |
| `…/pageRuleTable` (every row, declared and undeclared) | Section 5.2 |
| `…/declaredBookSkipsAndCountsTextPages`, `mostlySkippedBookIsRefused` | Question 2 |
| `…/nonLinearItemsAreNotPages` | Section 5.2 |
| `…/linksCannotLeaveTheArchive` (`../`, `%2e%2e`, `%2F`, `/x`, `\`, NUL) | Traversal |
| `…/percentEncodedAndUnicodeNamesResolve`, `duplicateNormalizedNamesAreRefused` | Links |
| `…/remoteAndFileImagesAreRefused` (`https:`, `//host`, `file:`, `data:`) | Remote resources |
| `…/protectedBooksAreRefused` (AES entry, unreadable `encryption.xml`, `sinf.xml`, `license.lcpl`) | DRM |
| `…/obfuscatedFontsAreAllowed`, `rightsFileAloneIsAllowed` | DRM false positives |
| `…/duplicateSpineReferenceIsRefused` | Spine |
| `…/repeatedImageCountsTowardTheBudgetPerPage`, `pageCountLimit` | Page budget |
| `…/xmlLimitsAreEnforcedBeforeDecoding` | XML size |
| `…/seriesPositionAndDirection` (EPUB 3, untyped, `set`, calibre, `default`) | Metadata |
| `…/recognizesByMimetypeThenExtension`, `cbzWithMetaInfIsNotAnEPUB` | Existing CBZ unaffected |

**Mutations:** keep parsing after an entity declaration; turn external loading on; drop the depth limit;
drop the stored-size check; sort pages by ZIP order; count references instead of distinct pictures;
count hidden text; count SVG `title` text; ignore an SVG inside XHTML; skip a page that has both picture
and text; apply the skip rule to undeclared books; treat `linear="no"` as a page; clamp `..` at the root
instead of refusing; decode percent-encoding after the `..` check; allow `data:`; treat any
`encryption.xml` as protected; treat none as protected; budget by entry instead of by page; remove the
visited set; accept a repeated spine item.

### Slice 2 — EPUB import

**Files**
- Modify `Services/LocalLibraryStore.swift`, `Models/LocalItemRecord.swift`,
  `Models/LocalImportViewModel.swift`, `Views/Components/LocalImportBanner.swift`,
  `Views/HomeView.swift:276`, `Views/BookmarksView.swift:62` and `Info.plist`.
- Create `MangaCartaTests/EPUBImportTests.swift`. Extend `LocalItemFormatTests`, `ReadingModeTests` and
  `MangaCartaUITests/LocalImportUITests.swift`.
- Docs: ADR-0026 Amendment 2 and ADR-0025 Amendment 1 (section 9); `CLAUDE.md` (overview and current
  state); `README.md`; `docs/app-store/privacy-policy.md:25` and `docs/app-store/submission-copy.md`,
  whose format lists also miss RAR. The owner reviews the App Store text.

**Tasks**
- [ ] Commit the ADR amendments first, if the owner accepts them.
- [ ] `LocalItemFormat.epub`, import rules, metadata merge, cover order, error mapping.
- [ ] Refuse a directory before copying.
- [ ] `allowedContentTypes` adds `.epub`. `Info.plist` adds `org.idpf.epub-container` as `Alternate`, so
  Books stays the default. No new type declaration.
- [ ] `notices` beside `errors` in the view model, shown in the banner in the ordinary text colour.
- [ ] The banner names the format, as it does for RAR: "*name* · EPUB".
- [ ] Copy on Home and Library: "Import CBZ, ZIP, CBR, RAR, EPUB or PDF files from Files."

| Test | Proves |
|---|---|
| `EPUBImportTests/importsXHTMLWrappedPagesInOPFSpineOrder` | Design test 6, through the real store |
| `…/metadataAndCoverPrecedence` (ComicInfo, OPF, file name; `FrontCover`, OPF, first page) | Design test 7 |
| `…/badCoverFallsBack` | A cover never fails the import |
| `…/seriesPositionIsAVolumeNeverAChapter` (finishing the book reports no chapter) | Section 2 |
| `…/groupsWithAnExistingCBZSeriesAndKeepsItsReadState` | Existing progress |
| `…/epubAlreadyImportedAsZipIsADuplicate` | Identity |
| `…/deleteAndReimportRestoresHistory` | Identity |
| `…/pageFilesUseGeneratedNames`, `symlinkEntryIsNotAPage` | Untrusted names |
| `…/undecodablePageRejectsWholeImport`, `oversizedPictureRefusesTheBook` | Strict decode |
| `…/spaceIsCheckedBeforeEveryPage` | Staging reserve |
| `…/cancelOrFailureLeavesNoItemAndNoStaging` | Rollback |
| `…/directoryEPUBIsRefused` | Packages |
| `…/skippedPagesAreReportedOnce` | Question 2 |
| `ReadingModeTests/epubDirectionSeedsOnlyAnUnsetMode`, `comicInfoDirectionWins` | Question 1 |
| `LocalItemFormatTests/epubMessages`, `zipReadFailureHasStableText` | Error text |
| `DocumentTypeTests/infoPlistDeclaresFormats`, `pickerTypesCoverEveryFormat` (extended) | Types |
| Every existing `LocalRARImportTests`, `LocalImportSlice2Tests` and `LocalLibraryStoreTests` case, unedited | No regression |
| UI `LocalImportUITests/testEPUBImportsAndOpens` | Import, card, "Page 1 of 3" |
| UI `LocalImportUITests/testProtectedEPUBIsRefusedInPlainWords` (accessibility text size) | Error surface |

**Mutations:** put the OPF above ComicInfo; store the position as `number`; let a bad cover throw; make
EPUB rules non-strict; make ZIP rules strict; skip the pixel limit; skip the space check inside the
loop; name a page file after its entry; seed the mode over an existing one; drop the skipped-page
notice; check the extension before the bytes; rank EPUB as `Owner`.

### Slice 3 — Import groundwork

No new feature. It fixes what a scan would otherwise make worse, and each fix helps manual import too.

**Files**
- Create `Services/LocalImportRegistrar.swift`.
- Modify `Services/LocalLibraryStore.swift`, `Services/LocalLibraryDeletion.swift`,
  `Models/LocalImportViewModel.swift` and `Views/Components/LocalImportBanner.swift`.
- Create `MangaCartaTests/LocalImportConcurrencyTests.swift` and
  `MangaCartaTests/LocalImportBannerTests.swift`. Extend `LocalLibraryDeletionTests` and
  `LocalImportUITests`.

**Tasks**
- [ ] Move registration out of the view model. Existing import tests must pass unedited.
- [ ] Import gate, per-page yield, second duplicate check before the move.
- [ ] `deleteImportedFile`.
- [ ] Banner. The text and progress become one element: label "Importing *name*, EPUB", value "File 3 of
  8, page 12 of 180". **Cancel** is its own button, at least 44 points high.
- [ ] Errors and notices get a **Dismiss** button and are announced once when the batch ends, not once
  per file. Lists use stable ids, because two files can produce the same text.

| Test | Proves |
|---|---|
| `LocalImportConcurrencyTests/readerGetsPagesWhileAnImportRuns` | The reader is not blocked |
| `…/twoImportsNeverOverlap`, `waitingImportCanBeCancelled` | The gate |
| `…/sameFileTwiceYieldsOneItem` | The second duplicate check |
| `…/failedImportReleasesTheGate` | No deadlock |
| `LocalLibraryDeletionTests/deletingOneFileKeepsTheRestOfTheSeries` (title, cover, chapters refreshed) | Section 2 |
| `…/deletingTheLastFileRemovesTheTitle`, `deletingOneFileKeepsHistory` | Design test 12 |
| UI `LocalImportUITests/testImportErrorCanBeDismissed` | Banner |
| `LocalImportBannerTests/accessibilityTextNamesFileFormatAndProgress` (pure text helper) | VoiceOver text |

**Mutations:** remove the yield; remove the second duplicate check; release the gate only on success;
leave the series item stale; delete the whole series for one member; delete history with the file;
restore the fixed banner label; announce per file.

### Slice 4 — Folder model

Nothing in the app creates a folder record yet.

**Files**
- Create `Models/LocalFolderRecord.swift`, `Models/LocalFolderReconciler.swift`,
  `Services/LocalFolderBookmarkStore.swift`, `Services/LocalFolderAccess.swift` and
  `Services/LocalFolderScanner.swift`.
- Create `MangaCartaTests/LocalFolderScanTests.swift` and
  `MangaCartaTests/LocalFolderBookmarkStoreTests.swift`.

**Tasks**
- [ ] Record and store, with quarantine.
- [ ] Access and lease. Test doubles count starts and stops.
- [ ] Scanner over real temporary folders.
- [ ] Reconciler as a table test first, then the function.

| Test | Proves |
|---|---|
| `LocalFolderBookmarkStoreTests/roundTripsBookmark` | Design test 9 |
| `…/unreadableOrNewerFileIsMovedAside`, `noAbsolutePathIsStored` | Persistence |
| `LocalFolderScanTests/leaseStopsAccessExactlyOnce` (success, error, cancel) | Balanced access |
| `…/staleBookmarkIsRenewed`, `revokedBookmarkIsRecoverable` | Design test 9 |
| `…/findsNestedComicsInNaturalOrder` | Nested folders |
| `…/ignoresHiddenPackagesAndOtherTypes` (PDF included) | Scope |
| `…/symlinksAreNeverFollowed` (file, folder, loop) | Links |
| `…/relativePathsSurviveAResolvedRoot` | `/var` and `/private/var` |
| `…/iCloudPlaceholderIsReportedAsWaiting` | Question 4 |
| `…/limitsMakeTheScanIncomplete` | Limits |
| `…/reconcileTable` (every row of section 5.5) | Design test 10 |
| `…/missingIsNonDestructive`, `incompleteScanMarksNothingMissing` | Design test 12 |
| `…/deletedCopyIsNotImportedAgain`, `movedFileIsNotMissing` | Section 5.5 |

**Mutations:** follow links; skip the stop on error; stop twice; mark missing after an incomplete scan;
import unchanged files whose copy was deleted; retry failures on an automatic scan; drop the older id;
treat a moved file as missing; overwrite an unreadable store; store an absolute path; sort paths as
plain text.

### Slice 5 — The watched folder

**Files**
- Create `Services/LocalFolderCoordinator.swift`, `Views/Components/LocalFolderSection.swift` and
  `Views/Components/LocalFolderFilesView.swift`.
- Modify `Services/LocalLibraryStore.swift` (a `hasRoom(for:)` check), `Services/AppComposition.swift`,
  `MangaCartaApp.swift` and `Views/SettingsView.swift`.
- Create `MangaCartaTests/LocalFolderCoordinatorTests.swift` and
  `MangaCartaUITests/LocalFolderUITests.swift`.
- **Add the UI suite to the hermetic list in `.github/workflows/ci.yml:372-384`.** Otherwise CI never
  runs it.
- Docs: `CLAUDE.md` current state; glossary terms *watched folder* and *imported copy*; the privacy
  policy (a folder's name and file list are stored on the device and never sent).

**Tasks**
- [ ] Coordinator with injected access, scanner, clock and importer.
- [ ] Before each copy, require twice the file's size plus the reserve: staging holds the copied file
  and its pages together.
- [ ] Re-check the resolved path against the root right before opening each file.
- [ ] Launch, return and leave hooks (section 5.6).
- [ ] Settings section, under **Local library**. The folder picker is attached to this section, not to
  `SettingsView`, which already has a `.fileImporter`; two on one view can replace each other.
- [ ] A debug-only `-uitest-local-folder` fixture: a temporary folder with real files and an access
  object that needs no Files permission. Scanning, importing and registering are the production code.

**Settings text**

| State | Row | Buttons |
|---|---|---|
| None | "Watched folder. MangaCarta copies in comics from one folder in Files when you open the app." | Choose folder |
| Asking | "Copy 214 files (18.2 GB) into MangaCarta? The originals stay where they are." | Copy, Not now |
| Idle | "*Comics* · Checked 5 minutes ago · 3 new, 1 missing, 2 couldn’t be read" | Scan now, View files, Stop watching |
| Waiting | adds "12 files are still in iCloud" | Scan now |
| Scanning | "Copying 3 of 8, *Berserk 2*" | Cancel |
| Lost | "MangaCarta can’t open *Comics* any more. Your imported comics are still here." | Choose folder again |

- **View files** lists missing, failed, changed and removed files. Each row has the name, the format as
  text, what happened in words, and the action that fits: **Import again** or **Delete imported copy**.
- **Delete imported copy** asks first, names the title, and says history is kept.
- **Stop watching** asks first and says the imported comics stay.
- A scan shows the import banner only while it is copying. A scan that finds nothing shows nothing.
  Failed files appear here, not as a banner on every launch.

**Accessibility**

- Every button names its subject for VoiceOver: "Delete imported copy of Berserk volume 2".
- Status is one element with the full sentence. Progress is its value and is not announced per file;
  the end of a scan the reader started is announced once.
- No state uses colour alone. Targets are at least 44 points. Long folder names wrap at the largest text
  size. Nothing needs a swipe or long press.
- After a deletion, focus moves to the next row or the list title.

| Test | Proves |
|---|---|
| `LocalFolderCoordinatorTests/firstScanCopiesNothingUntilConfirmed`, `laterFilesCopyWithoutAsking` | Question 3 |
| `…/automaticScanSkipsICloudAndScanNowDoesNot` | Question 4 |
| `…/reconcilesNewChangedAndFailedEntries` (real store, one corrupt file) | Design test 10 |
| `…/launchAndReturnScanButABannerDoesNot` | Design test 11 |
| `…/leavingTheAppRollsBackOneFileAndResumes` | Partial failure |
| `…/readerCancelStopsAutomaticCopies` | Section 5.5 |
| `…/relaunchAfterEachFileLosesNothing` | Saving per file |
| `…/fullDiskStopsWithoutBlamingAFile` | Storage |
| `…/manualImportGoesFirst`, `onlyOneScanRuns` | Order |
| `…/fileSwappedForALinkIsRefused` | Section 4 |
| `…/alreadyImportedFileIsLinkedNotDuplicated` | Existing imports |
| `…/scanLeavesHistoryReadMarksAndPositionsUntouched` | Existing progress |
| `…/stopWatchingKeepsEveryCopy`, `lostFolderKeepsEveryCopy` | Copies are independent |
| `…/scansRecordNoAnalytics` | Section 5.6 |
| UI `LocalFolderUITests/testConfirmScanAndRead` | The main path |
| UI `LocalFolderUITests/testMissingFileKeepsCopyUntilDeleted` | Design test 12 |
| UI `LocalFolderUITests/testLostFolderOffersChooseAgainAtLargestText` | Recovery, text size |
| UI `LocalFolderUITests/testFolderScreensPassAccessibilityAudit` | Design test 14 |

Four UI tests is deliberate: CI's UI job already takes 37 to 58 of its 90 minutes.

**Mutations:** start copying before confirmation; ask again for later files; download from iCloud on
launch; scan on every `.active`; keep scanning in the background; save only at the end; stop at the
first bad file; record a full disk as a file failure; clear the entries when access to the folder is
lost; delete copies on **Stop watching**; skip the path re-check; send the analytics event; let a scan
run beside a manual import.

## 7. Checks only a device can do

The simulator cannot prove these. They wait for the owner's testing round and do not block a merge.

1. Choose a folder in **On My iPhone**. Force-quit, reopen, then restart the phone. It still scans.
2. Choose an iCloud Drive folder with files that are not downloaded. Opening the app downloads nothing,
   and the row counts them. **Scan now** downloads and imports them. Try iOS 17 if a device is
   available: how waiting files appear may differ between iOS versions.
3. Choose a folder from another provider, turn on Airplane Mode, and reopen. Imported comics still open
   and nothing is marked missing.
4. Delete or rename the chosen folder. Settings offers **Choose folder again**.
5. Tap an `.epub` in Files. Books still opens it, and MangaCarta is in the share sheet.
6. Import one EPUB made by calibre, one by Kindle Comic Converter, and one bought without DRM.
7. With VoiceOver on, import a file and read a scan's progress.

## 8. Risks

- **Publisher EPUBs vary.** The page rule was checked against two tools' source code, not against bought
  books. If a common shape is refused, the fix is one row in section 5.2 and a fixture.
- **CSS backgrounds.** A page drawn only with a CSS background looks like a page with no picture. In a
  declared book it is skipped and counted; a book made mostly of them is refused.
- **Two copies on disk.** A watched folder of 18 GB costs about another 18 GB. Question 3 is the guard.
- **A scan runs only while the app is open.** A first copy of many files may take several visits. The
  row says how many are left.

## 9. ADR text — proposed

These are drafts. They become decisions only when the owner accepts them.

### ADR-0026 Amendment 2 (question 1; slice 2)

> ## Amendment 2 — an EPUB's page direction seeds the Work, like ComicInfo (proposed)
>
> **Status: proposed.**
>
> A fixed-layout EPUB states which way its pages turn in `page-progression-direction`. `rtl` seeds right
> to left and `ltr` seeds left to right. `default`, or no value, seeds nothing.
>
> It follows ComicInfo's rule exactly: at import, only if the Work has no mode of its own, and
> indistinguishable afterwards from one the reader chose. When the EPUB also contains a ComicInfo with a
> usable `Manga` value, ComicInfo wins.
>
> An EPUB never seeds webtoon mode. The format has no settled way to say it.

### ADR-0025 Amendment 1 (slice 2 for the first point, slice 5 for the rest)

> ## Amendment 1 — EPUB, and a folder to import from (proposed)
>
> **Status: proposed. It records decisions the owner accepted with the design on 2026-11-10.**
>
> 1. **Fixed-layout EPUB is a local format.** Its pictures are copied out as pages. MangaCarta does not
>    lay out text, and it refuses copy-protected books rather than trying to open them.
> 2. **A watched folder is a place to import from, never a Source and never a live dependency.** Pages
>    are copied. A folder that is offline, revoked or deleted affects no imported title.
> 3. **The folder never deletes.** A file that disappears is reported; only the reader deletes a copy. A
>    copy the reader deleted is not imported again unless they ask.
> 4. **Scans run in the foreground only:** at launch, on return to the app, and on request. This does
>    not change "local Listings never take part in update polling": a scan imports files and creates no
>    update events or notifications.

## 10. Out of scope

- Text EPUBs, CSS layout, media overlays, two-page spread hints, and several renditions in one file.
- PDF in the watched folder, loose pictures in folders, more than one folder, and background scans.
- Grouping by folder name, unless the owner chooses it in question 5.
- Cleaning up older copies of changed files automatically.
- Matching imported EPUB titles by ISBN. The design leaves local matching to its own work.
