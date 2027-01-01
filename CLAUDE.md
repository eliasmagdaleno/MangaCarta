# CLAUDE.md

Guidance for coding agents working in this repository — Claude Code and Codex alike.

**`AGENTS.md` is a symlink to this file.** One source of truth, so the two cannot drift:
edit *this* file, never a copy. (They were separate files until 2026-08-21, and the copy
had already gone stale about what `isRead` means.) If Codex ever needs genuinely different
instructions, replace the symlink with a real file at that point — not before.

## Overview

Native SwiftUI iOS app (a MangaDex reader client). SwiftUI + Foundation. RAR decoding uses `Packages/Unrar`, our own
copy of Unrar.swift built **without its encryption code** (ADR-0025 Amendment 4). Change it only as its `ETOKI-CHANGES.md` says:
`ITSAppUsesNonExemptEncryption` = `NO` depends on it, and `scripts/check-unrar-copy.sh` checks it.
Xcode project: `Etoki.xcodeproj`.

- Scheme / target: `Etoki`
- Deployment target: iOS 17.5 (some UI branches on `#available(iOS 18.0, *)`)
- Test targets: `EtokiTests` (unit), `EtokiUITests` (UI)

## Commands

**Run builds and tests through `scripts/xcb.sh`**, which adds the scheme and the simulator:

```sh
scripts/xcb.sh build
scripts/xcb.sh test -only-testing:EtokiTests/<Suite>
```

- **Two runs may go at once.** Builds and unit tests use whichever of two simulators is free; unit tests need no
  saved library. UI tests always wait for the main one, the seeded iPhone 17 Pro on iOS 26.5, and `--main` asks for it.
  The script's header has the rules. For a run it does not cover (an iPad, a device, `scripts/mutate.py`), hold the main
  slot yourself: `lockf -k /tmp/etoki-xcodebuild.lock <command>`.
- In a plain `xcodebuild`, keep the `OS=26.5` after `name=iPhone 17 Pro`: `name=` alone means `OS:latest`, which this
  machine's newer runtimes do not have for that phone. Another device has an empty library, so checks that look at
  saved titles differ quietly.
- **Use parallel testing.** Leave it enabled (the default) on this M5 MacBook.
- **CI's toolchain is well behind this machine's.** The workflow pins `macos-15`,
  which builds with Xcode 16.4 / Swift 6.0; local development is on Xcode 27.3 / Swift 6.4. So a
  green local build proves nothing about CI when the change uses newer language syntax. This has
  already cost one red run: `extension BGTask: @MainActor BGTaskLike {}` — an SE-0470 *isolated
  conformance*, Swift 6.2 only — compiled locally and failed on CI with `error: unknown attribute
  'MainActor'` (fixed in #101 by boxing `BGTask` in a `@MainActor` wrapper instead). Treat
  isolated conformances, `nonisolated(nonsending)`, `@concurrent`, and `Task.immediate` as
  unavailable, and expect the failure to appear only after pushing.

For interactive work, opening `Etoki.xcodeproj` in Xcode and using ⌘B / ⌘U is
usually faster than the CLI.

### Testing pace until launch

Owner decision, 2026-12-22. Each change needs the build, SwiftLint and unit tests. CI runs the UI
suites once per batch of features and before a release (`gh workflow run CI --ref <branch>`), and
on a PR that edits `EtokiUITests/` or `ci.yml`. A green **Hermetic UI tests** check on any other PR
means they were skipped, not that they passed. Mutation tests are for risky code only: anything that
could lose a reader's library or progress, show adult titles that should be hidden, or expose credentials.

### Mutation testing

Prove a test by breaking the code it guards. Use `scripts/mutate.py`; don't write a one-off
script for each feature. Write a JSON list of exact `old` → `new` edits, each with the tests
that should catch it, then run:

```sh
python3 -I scripts/mutate.py my-mutations.json --report mutations.md
```

```json
{ "runner": "swift",
  "mutations": [
    { "id": "S1", "description": "ordinals listed oldest first",
      "file": "Etoki/Models/UpdatesTimeline.swift",
      "old": "ordinals.sorted(by: >)", "new": "ordinals.sorted(by: <)",
      "tests": ["EtokiTests/UpdatesPresentationTests"] } ] }
```

The script runs a green baseline first. It refuses to start if a target file is dirty, and
it always restores the file. Each mutation is reported as KILLED, SURVIVED or ERROR; a build
failure is ERROR, never KILLED. Paste the table it prints into the PR. `"runner": "worker"`
runs node:test in `server/analytics-worker` instead, with test files or name patterns as
`tests`. Mark a mutation no test can detect with `"equivalent": "<why>"`. Use `--check` to
validate a file without running anything. For the full format, run
`python3 -I scripts/mutate.py --help`. Worked examples are in `scripts/mutate-examples/`; each is built to produce one of each
outcome, so they exit 1.
The self-test is `python3 -I -m unittest discover -s scripts -p 'test_mutate.py'`.

## Architecture

MVVM over a source-abstraction layer. Data flows: `MangaSource` (protocol, network) →
`@MainActor` `ObservableObject` view models → SwiftUI views. Nothing outside a Source's
adapter talks to a content site directly.

- **`Models/MangaSource.swift`** — deliberately **bridge-friendly** (only `Int`/`String`
  params, value/Codable returns) so a future dynamic-extension runtime can conform via a
  bridge. `newTitles`/`latestUpdates` are optional capabilities whose default impls throw
  `SourceError.unsupported`.
- **`Services/SourceRegistry.swift`** — owns the registered sources and the active browse
  source. ViewModels/Services fetch through this, **never** a site directly. The registry is
  **injected, not reached for**: `AppComposition.registry` is the graph's one, it is in the
  environment, and views take it from there. `SourceRegistry.shared` survives only as that
  composition's production default and in `#Preview` blocks — a view or view model reading
  it directly is the bug fixed on 2026-09-02, where an injected registry and the singleton
  were different objects and every source lookup on the detail page missed.
- **`Services/WebViewService.swift`** + **`Services/SourceContext.swift`** — the host
  capability layer for HTML-scraping sources. The shared off-screen `WKWebView` uses a
  **persistent** data store so Cloudflare's `cf_clearance` survives, plus a **pinned UA**;
  an injected JS script's final expression must be a `JSON.stringify(...)` string.
  Interactive Cloudflare challenges surface the WebView in a sheet; declines are sticky for
  30s and task cancellation is honored. Sources receive it via `SourceContext` — mock the
  `WebViewExtracting` protocol in tests.
- **`Models/*ViewModel.swift`** — errors surface as `errorMessage` strings, never thrown
  past the view model.

## Adding files to the project

`Models/`, `Services/`, `Components/`, `EtokiShared/`, `EtokiWidgets/`, `EtokiTests/`, and `EtokiUITests/` are Xcode 16 **synchronized groups**
(`PBXFileSystemSynchronizedRootGroup`) — new files dropped in them are compiled
automatically. `EtokiShared/` belongs to both the app and widget targets;
`EtokiWidgets/` belongs only to the extension. Note `Components/` is synchronized but lives **nested under `Views/`** on
disk (`Etoki/Views/Components/`), so a shared UI component goes there and needs no
`project.pbxproj` edit.

In `EtokiTests/`, `__Fixtures__` and `__Goldens__` stay out of the test bundle: tests read them from disk by `#filePath`,
and their repeated file names would clash in a bundle. A file in `Fixtures/` is bundled. A new UI suite still has to be
named in `ci.yml`.

**`Views/` is NOT synchronized** — it is a plain `PBXGroup`, so a new file directly in it needs four `project.pbxproj`
entries: a `PBXFileReference`, a `PBXBuildFile`, a child entry in the group, and an entry in the target's `Sources`
build phase.

Use **`xcp`** (`brew install xcp` — XcodeProjectCLI) rather than editing by hand; it writes
all four:

```sh
xcp add-file "$PWD/Etoki.xcodeproj" \
  --file "$PWD/Etoki/Views/NewView.swift" --targets Etoki
```

`xcp delete-file` reverses it, and **also deletes the file from disk** unless you pass
`--project-only`. `xcp list-targets Etoki.xcodeproj` is a safe read-only check.
Verified 2026-07-26 with xcp 1.2.1.

**Caveat:** any `xcp` write reformats the `PBXFileSystemSynchronizedRootGroup` entries
from one line each to multi-line — semantically identical and Xcode accepts it, but it turns a
4-line change into ~31 insertions / 3 deletions. Either keep the reformat or `git checkout`
those hunks before committing.

**The reformat can vanish on its own, which makes `git diff` right after `xcp` untrustworthy.**
If Xcode has the project open it rewrites `project.pbxproj` back to one-line form on its own
schedule — so the same `xcp add-file` shows 31 insertions immediately and 4 insertions some
minutes later, with nothing in between having touched the file. **Check `git diff --stat`
immediately before `git add`, not right after `xcp`** — and don't conclude from one clean diff
that the caveat above no longer applies.

**The rewrite is not tied to `xcp` at all.** Corrected 2026-08-08: this section used to say
"neither `xcodebuild build` nor `xcodebuild test` does this; only Xcode itself." A session that
never ran `xcp` saw `project.pbxproj` churn twice anyway — the three synchronized-group entries
collapsing from multi-line to one-line, plus a `name =` key dropped from a file reference —
during plain `xcodebuild build` / `test` runs, with Xcode open the whole time. Whether
`xcodebuild` provokes it or Xcode simply rewrote on its own schedule was **not** isolated (Xcode
was running in both cases), so the only claim worth carrying is the practical one: **if Xcode has
the project open, treat `project.pbxproj` as able to change under you at any moment, `xcp` or
not.** Check it before every `git add`, and `git checkout` the file when the churn is unrelated
to your change.

Adding the file in Xcode also does all four correctly. Hand-editing `pbxproj` is the last
resort; if you must, mirror an existing entry across all four sections.

## Current state

- `LocalSource` and `LocalLibraryStore` provide the on-device CBZ/ZIP, CBR/RAR, image-based EPUB and PDF library; Local is always
  registered but excluded from browse and update surfaces.

- **Details for imported titles** (ADR-0025 Amendment 3): `LocalDetailsCoordinator` looks titles up on MyAnimeList once
  the reader agrees, and keeps the result in `LocalDetailsStore`. It is a guess: never write its MAL id to the Work.
  Screens show it through `CoverChoiceStore` and `MangaDetailView`; `LocalMatchingCoordinator` owns confirming it.

- **Watched folder:** `LocalFolderCoordinator` imports from one Files folder at launch, on a true
  foreground return, and on request; Settings manages consent, scans, and individual copies.
  See [ADR-0025 Amendment 1](docs/adr/0025-local-files-as-a-source.md) and the
  [EPUB/folders plan](docs/superpowers/plans/2026-12-09-epub-folders.md).

The app builds and the core reading loop is implemented.

- **Reader:** R→L is implemented as **reversed page order — NOT a mirror transform.** A
  previous mirror-based approach inverted zoomed panning. Paged zoom is `UIScrollView`-backed
  (`Components/ZoomableContainer.swift`) for native pinch/pan physics.
  Reading mode is **per Work** (ADR-0026): `ReadingModeStore` holds each Work's own mode over a
  default set in Settings; the reader's mode menu sets or clears the Work's own, and a local
  import's ComicInfo `Manga` seeds it, as does a Source's `detail.readingMode` (Host API 1.5),
  once per Work (ADR-0026 Amendment 1).
- **App icon:** Settings › App icon switches between Paper and Seal (`AppIconChoice`); iOS keeps the choice, so nothing stores it.
  A new icon needs its icon set, a preview image set, and its name in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`.
- **Reader comfort:** side taps, page background, dimming and keep-awake are app-wide settings (`ReaderSettingsKey`); the rules
  are pure in `ReaderControls`. Dimming, background, two pages, side taps and cropping can also be changed in the reader's menu (`ReaderComfortPanel`);
  Settings and the panel share the rows in `ReaderComfortSettings.swift`. `ReaderRotationLock` (the app delegate) holds the rotation on iPhone while the reader is open. Opening a chapter from the controls uses `ReaderViewModel.open(_:leaving:)`, never
  `loadNext`/`loadPrevious`: their failure path lands on the last page, which would record the chapter as read.
  Two pages side by side in landscape are off by default, except on an open iPhone Duo; `ReaderSpreads` groups the pages and
  `currentPage` stays a page, never a pair. A pair records its **second** page as the position.
- **iPhone Duo:** `FoldLayout` holds the rules (page clear of the camera, narrower vertical strip) and `DisplayRegions` measures the
  fold; only iOS 27.1 reports one. `reader.twoPages` is optional: unset follows the fold. Opening or closing keeps a vertical reader's
  place (ADR-0014, amendment of 2027-01-01). With `reader.coverWhenClosed` on (off at first), closing it mid-chapter shows `ClosedBookView` on
  the outer screen; only closing an open phone does, never opening a chapter there. A sideways row beside toolbar buttons or the clock needs `.clippedAtSides()`; plain `.clipped()` hid
  Library's heading, which iOS draws inside the page's first scroll view.
- **Missing chapters:** the card between two chapters names any whole numbers the Source's list skips. `ChapterGap` holds the
  rule and stays silent on any doubt (unnumbered chapters, sparse lists, files, servers).
- **Library tools:** search, sort and "Unread only" are pure in `LibraryArrangement`; search also matches a Work's `knownTitles`. A pin is `LibraryItem.isPinned`, so it travels with the saved title through backup, moves and merges.
  Its closures are only called when needed, because an unread count walks the whole history.
- **Search all Sources:** the "All" chip runs `AllSourcesSearch`, one independent section per visible, searchable Source. It appears
  only with two or more. Adult visibility is read at each search, so a hidden Source is never asked.
- **Private reading and the lock:** `HistoryStore.isPrivate` is checked in `record`, the one door all reading goes through, so it also
  stops Work minting and MyAnimeList. `AppLock` draws in its own window (`AppLockCover`), above sheets; inactive covers, only background locks.
  "Crop empty borders" (off) trims a single paged image at display time through `PageBorders`; cached files,
  pairs, webtoon strips and PDFs are never cropped.
- **Read state:** read/unread is per Work, matched by chapter ordinal across its Listings;
  storage remains Listing-keyed (ADR-0027). `isRead` means **read to the end, or manually
  marked** — `ReadingEntry.isComplete` is `pageCount > 0 && page >= pageCount - 1`. An
  opened-and-abandoned chapter is *not* read, so it still counts toward the unread badge.
- **Background refresh:** ADR-0021 shipped 2026-08-30 (PR #101, issue #92). The library now
  polls for new chapters on its own — `LibraryRefreshCoordinator` runs the pipeline,
  `UpdateScheduler` drives it from `BGTaskScheduler` plus foreground activation, and
  `UpdateNotifier` posts authorization-gated new-chapter notifications. Update state persists
  in `updates.json` (`UpdateStateStore`); "newly discovered" is tracked separately from
  `isRead` and clearing it never marks anything read.
- **AniList sync** (ADR-0033): sends finished chapters to AniList through the same coordinator and
  outbox types as MyAnimeList, with its own file, account and ids. The Settings row appears only when
  `Secrets.xcconfig` has `ANILIST_CLIENT_ID`; `-uitest-anilist` shows the signed-in page without one.
- **MyAnimeList import** ([ADR-0036](docs/adr/0036-a-tracker-import-stores-nothing-until-a-source-has-the-title.md)): `LibraryImportModel` runs
  the page, `LibraryImporter` adds titles and undoes the last import from a receipt written first. Import only adds, and never goes through
  `HistoryStore.record`. Read marks live in `read-marks.json` (`ReadMarkFile`), not `UserDefaults`, which an iPhone caps at about 4 MB.
  `-uitest-library-import` shows the flow without a network.
- **Fulfillment:** ADR-0004 shipped 2026-08-31 (PRs #116, #118). A Work with more than one
  Listing is served by a ranked choice, not by whichever source was seen first —
  `FulfillmentRouter` ranks, `ListingCountCache` supplies the chapter counts ranking needs (24h
  TTL), and `FulfillmentCoordinator` ties the two to the registry. Two user controls override it:
  a **primary source** in Settings, which settles *ties only*, and a **per-Work pin** on the
  detail page, which beats the ranking outright and persists (`SourcePreferenceStore`).
  Switching genuinely re-fetches — `MangaDetailViewModel.retarget(to:using:)` moves fulfillment
  while the displayed `Manga` stays put, because ADR-0001 makes the Work the identity and a
  Listing only one source's copy. A `nil` chapter count means **unknown, never zero**; see
  ADR-0004 and its amendments for the evidence tiers and the reasoning behind each control.
- **Extension runtime:** Phase 3 shipped 2026-09-11 — a JavaScriptCore substrate for
  configuration-backed Sources, per ADR-0003 and the Host API design. `ExtensionRuntime` builds one
  `JSContext` per invocation from a bundle script plus a validated `SourceDeclaration`;
  `SourceDeclarationValidator` and `ExtensionDomainValidator` police what goes in and what comes
  back; `SourceLifecycleRegistry` owns disable/uninstall/reinstall. An engine is one bundle script
  serving differently configured Sources with no site baked into it; WeebCentral is a declaration,
  not code.
- **Phase 4 (repository format + installer) is complete** as of 2026-09-22: all three host
  capabilities are bridged (#170); `RepositoryIndexValidator` parses format-1 indexes (#173);
  `RepositoryStore` + `ExtensionInstaller` mint identity, install, update and persist over
  `SourceLifecycleRegistry` (#175, #183); and `ExtensionSource` is the `MangaSource` adapter over
  `ExtensionRuntime` (#184). **Installed Sources are now live in the app graph:** at launch
  `ExtensionSourceRegistrar` restores every active install from the store into
  `AppComposition.registry`, *added* beside the built-in Source, never substituted. The host stamps
  `Manga.sourceId` with the qualified id on every conversion path, and a
  disabled or uninstalled Source fails as unavailable while its Listings, pins and history are kept.
  **S5 and S6 landed 2026-09-21** (#193, #192): Settings has a repository manager (add by URL,
  refresh, change URL, remove; install/update/disable/enable/uninstall) over the production
  `URLSessionRepositoryTransport`, and a `mixed`/`adultOnly` install always shows the declared-age
  sheet (ADR-0022 A2; format design §7.1 — a confirmed reader sees the class named but is not asked
  again); a `mixed` Source is then visible and the "Show adult content" switch filters its adult
  titles (ADR-0022 A6).
  **No remote content Source ships in the app** (ADR-0003 Amendment 6, removed 2026-09-25).
  `builtInSources()` is Local alone; MangaDex and WeebCentral are engines in a separate public
  repository that the reader adds by URL, and the app links to none. The in-app MangaDex client
  (`MangaDexSource`, `MangaDexAPI`) was deleted 2026-09-30: nothing had registered it since
  the removal, and AniList, MAL and the resolver reach MangaDex through the registry. Devices
  that ran a bundled-WeebCentral build have that repository retired at composition
  (`ExtensionComposition.retireBundledSources()`), which keeps its data. Legacy `mangadex` and
  bundled-WeebCentral records stay dormant — `SourceRegistry` never routes them to another
  Source — until the reader installs a matching Source and accepts the reconnect prompt
  (`InstalledSourceIDMigration`, Amendment 7). `WeebCentralIdentityMigration` still rewrites bare
  `"weebcentral"` ids from before the bundle.
- **Repository links** (ADR-0003 Amendment 21): `etoki://add-repository?url=` fills in "Add a repository" and never adds by itself (`RepositoryLink`).
- **Install notice** (ADR-0003 Amendment 18): every Source install shows one acknowledgement sheet, with the
  notice above any other disclosures; updates ask only when a disclosure changes. **Report a problem**
  (`ProblemReport`, `ReportProblemButton`) opens a mail draft from Settings › About and from each Source's row.
- **Signed repositories** (ADR-0003 Amendment 17): format-2 indexes bind an explicitly
  trusted signing key. Low-risk Source updates apply automatically; disclosure changes wait
  on their Settings row. Signing-key rotations show both fingerprints and pause automatic
  updates until dismissed. Publication-window and trust UI verification follow the
  [format-2 plan](docs/superpowers/plans/2026-12-09-repository-format-2.md).
- **Scores and reviews** ([ADR-0037](docs/adr/0037-scores-and-reviews-are-shown-not-kept.md)): `RatingsSection` shows MyAnimeList's and AniList's scores and AniList's
  reviews on the title page and the recommendation preview. `AniListReceptionCache` holds AniList's answer in memory only; never store it.
- **Image-load reports** shipped 2026-09-28 (#275–#281, ADR-0003 Amendments 9 and 10). A Source
  whose declaration has `network.imageLoadReports` (Host API 1.3) has the host report each
  network page-image load to that Source's endpoint. `ImageCache` measures the load and
  `ImageLoadReporter` sends the report. The reader passes the Source's target; covers never do.
  **Views must use the `\.imageCache` environment value, not `ImageCache.shared`**, which has no
  reporter and survives only as that key's default for previews. The install sheet discloses
  reports on install and on the update that adds them, and the privacy label declares them.
  The published MangaDex engine (bundle v3, Host API 1.3 minimum) declares them since 2026-10-05
  (#341); delivery to a live endpoint is not yet verified.
- **Open asset origins** (ADR-0003 Amendment 13, Host API 1.4): a Source declaring
  `network.openAssetOrigins` may return page and cover URLs on any public HTTPS origin; every other
  §10 check still applies, and it is disclosed at install. Every image load is cookieless, capped
  at 32 MiB while streaming and 100 megapixels before decode.
- **Source language** (ADR-0003 Amendment 14, Host API Amendment 8): a `selectable`/`mixed` Source
  reads in one language the reader picks on its row in Settings, defaulting to the first declared.
  `SourceLanguageSetting` stores it per qualified id; `ExtensionSource` passes the effective language
  on `chapters`, `latestUpdates` and the four listing ops, and keys its paging cache by it. A change
  invalidates that Source's `ListingCountCache` entries. The MangaDex engine fixture (bundle v4) maps
  host tags to MangaDex codes (`es-419` → `es-la`, otherwise lower-cased).
- **Page-image Referer** (ADR-0003 Amendment 15, Host API Amendment 9, Host API 1.6): a Source may
  declare one fixed origin-only Referer sent on **page** image loads to its exact declared
  destination origins; covers are unaffected unless the Source opts them in (below). `ImageRefererPolicy` → `PageImagePolicy` travels
  from `ExtensionSource` through the reader into `ImageCache`, whose memory, disk, peek and
  prefetch keys include the qualified Source id and the full policy, never the URL alone. Install,
  and any update that changes the normalized policy, asks before persisting; decline keeps the
  whole old bundle. Verification: `docs/superpowers/specs/image-referer-verification.md`.
- **Cover Referer opt-in** (ADR-0003 Amendment 16, Host API Amendment 10, Host API 1.7):
  `imageReferer.covers: true` sends the same Referer on that Source's cover loads. A cover's policy
  is `registry.coverImagePolicy(for: listing.sourceId)` — exact id, never the active fallback.
- **Volume covers** (ADR-0031, ADR-0003 Amendment 19, Host API 1.8): a Source declaring `covers` can
  list more covers for a Listing, and `CoverChoiceStore` holds the reader's choice per Work.
  **A screen that shows a title's cover uses `WorkCoverImage`**, which applies the choice, the right
  Source's policy and the fallback; widgets read the same `candidates(for:ownURL:)`. Only a list that
  compares Sources passes a Listing's own cover to `CachedAsyncImage(pagePolicy:)`.
  The MangaDex fixture (bundle v5) has `covers`; it is not published yet.
- **Rotating cover's book:** `CoverBook.usdz` is generated by `scripts/cover-model/build_book.py` (Blender); change the script,
  never the file. `CoverBookModel` loads it with SceneKit and stretches it to the cover's shape, `CoverJacket` prints it, `CoverTurn` turns it.
- **Chapter downloads** ([ADR-0034](docs/adr/0034-a-download-belongs-to-its-listing.md)): `DownloadCenter` runs the queue and `DownloadFiles` owns the
  folder. A chapter folder with a valid `chapter.json` and every page is a download; nothing else is, and loading never deletes. Pages come only through
  `ImageCache.pageData`. **Open the reader with `downloads.readerSource(for:)`, not `registry.source(for:)`**, or saved pages are missed.
  On iOS 26 `DownloadBackgroundRun` keeps the same queue running after the app is left (Amendment 1); the simulator refuses it, so check it on a device.
  A saved chapter serves its own Listing only. `DownloadPolicy.current` is the one switch for which Sources may be downloaded.
- **Backup and restore** ([ADR-0032](docs/adr/0032-backup-and-restore.md)): `LibraryBackupService` writes one JSON file and stages a restore, which
  `AppComposition.init` applies before any store exists. A new store or setting the reader would miss belongs in its
  allow lists; anything granted or secret never does. A store it restores needs a `canRead` that refuses what loading would trap on.
- Design/spec/plan for shipped work live in `docs/superpowers/{specs,plans}/`.

Still minimal: no cross-device sync. Content refresh is no longer manual-only (see above);
`MetadataUpgradeQueue` also runs on its own on `scenePhase` becoming active.

## Agent skills

### Issue tracker

Issues live in GitHub Issues for `eliasmagdaleno/MangaCarta`, via the `gh` CLI.
See `docs/agents/issue-tracker.md`.

### Triage labels

The five canonical roles, each label string equal to its name (`needs-triage`, `needs-info`,
`ready-for-agent`, `ready-for-human`, `wontfix`). See `docs/agents/triage-labels.md`.

### Domain docs

Single-context. The glossary is `docs/glossary.md` — **not** `CONTEXT.md`, which does not exist
here — and decisions are the numbered ADRs in `docs/adr/`. See `docs/agents/domain.md`.

### Handoffs

`docs/superpowers/handoff/` holds **exactly one file: the live one.** Everything else lives in
`archive/` and is a historical record — never work from it.

Writing a new handoff means `git mv`-ing the current one into `archive/` first, and **carrying
anything still owed into the new document.** A handoff is the complete picture of what is
outstanding, not the newest slice; if the previous session left work unfinished, that work is
now yours to restate, not to leave behind in a file nobody will open.

This replaced a convention of banner-marking each file "consumed" by hand. Sixty of sixty-six
carried no marker, which is what a rule that depends on remembering is worth. Currency is now a
fact about location. The cost of forgetting is visible in one `ls`.

The rot this prevents has hit this repository five times; the fifth changed what an agent *did*
rather than merely what a document said. See `docs/superpowers/handoff/archive/README.md`.

### Document ownership

**Every fact about this project has exactly one owning document. Non-owners link; they never
restate.**

| Owner | Owns |
|---|---|
| `docs/adr/` | Decisions and their reasoning. **Amend, never correct.** |
| `docs/glossary.md` | Terms. What a word means here. |
| `CLAUDE.md` | Build and agent conventions, and current implementation state. |
| `PRODUCT.md` | Intent, users, positioning, and open product questions. |
| `DESIGN.md` | The visual system — tokens, components, do's and don'ts. |
| `README.md` | A stranger's first sixty seconds: what this is, a screenshot, how to run it. |
| `docs/superpowers/handoff/` | What is outstanding *right now* (see "Handoffs" above). |

The failure this prevents is not a document going stale — it is the *same fact stated twice* and
the two copies diverging, which is three of the five known instances of rot here. A duplicate
cannot be kept true by diligence; both copies need updating by someone who remembers both exist,
and the archive convention above records what a rule like that is worth.

So the fix for a stale claim is usually **deletion plus a link**, not a correction. Before adding
a fact to a document, ask whether that document owns it. If it does not, the fact belongs in the
owner and this document gets a pointer — or nothing at all.

Two consequences worth stating outright:

- **`README.md` carries no shipped/next/deferred roadmap and no architecture breakdown.** Both
  were duplicates — of the live handoff and of `CLAUDE.md`'s "Architecture" and "Current state"
  — and both were wrong when the rule was written: the README still called the extension system
  "shelved" after it had become the critical path, and still gave build commands for the wrong
  simulator. Its Features list stays, because *what the app does* is what a stranger came for;
  it is a description, not an inventory of what has landed.
- **A decision that lives only in a handoff is not recorded.** Handoffs get archived, and
  archived handoffs are explicitly never to be worked from. Promote it to an ADR — or to an
  amendment, if it revises one — while the handoff is still live.
