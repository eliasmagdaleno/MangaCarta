# Komga / OPDS slice 1 — parser, ids, fixtures

**Date:** 2026-12-08
**2026-12-14 note:** the draft-status statements under "Decision" and after the slice 1 owner
answers are historical. See [ADR-0029's status and Amendment 1](../../adr/0029-a-readers-own-server-is-a-compiled-source.md#amendment-1--slice-2-owner-answers-2026-12-14)
for the owner's acceptance and slice 2 answers, and
[ADR-0022 Amendment 8](../../adr/0022-no-adult-source-in-the-release-build.md#amendment-8--the-adult-content-switch-applies-to-the-readers-own-server-2026-12-14)
for the adult gate. The original plan remains below.

**Status:** Plan. Slice 1 is in progress; owner answers below.
**Spec:** [`docs/superpowers/specs/2026-11-09-komga-opds-source-design.md`](../specs/2026-11-09-komga-opds-source-design.md)
(accepted 2026-11-10). This plan builds that spec's **slice 1** (§9) and nothing else. Where this plan
and the spec disagree, the spec wins, except for the three points under "Spec ambiguities this plan
resolves" below, which a reviewer should check.
**Decision:** [ADR-0029](../../adr/0029-a-readers-own-server-is-a-compiled-source.md) is a **draft**
(Status: Proposed). Slice 1 does not depend on it. **Slice 2 must not merge until the owner accepts
it** (spec §2.2, §10 decision 1).
**Test target:** Suwayomi is the owner-approved OPDS test target (owner decision 2026-12-01 on #445's research
questions, recorded in `docs/superpowers/handoff/archive/2026-12-01-parallel-sessions.md:14`). The spec predates that answer and names only Komga and Kavita
fixtures. This plan adds a `suwayomi/` fixture set beside them.
**Evidence baseline:** `main` at `0e65c7b`. Every `file:line` below was grepped at that commit. The
spec's line numbers were taken at `34c2257` and several have moved; use the ones here.

## Owner answers for slice 1 (2026-12-09)

- **Credentials** are device-only and never synchronizable (slice 2 code).
- **No Bonjour** discovery.
- **The real-device ATS check** (Task 6, AC 13 manual half) **moves to slice 3**.
- **Servers may be run locally** to record fixtures, and all four fixture sets stay: `suwayomi/`,
  `komga/`, `kavita/` and `synthetic/`.
- **If Suwayomi's feed shape does not fit, write an adapter.** This replaces Task 0's stop condition.
- **Hostile input:** the parser must load no external entity and must bound size and depth. Neither
  this plan nor the spec said so before. Task 2 also refuses internal entity declarations.

ADR-0029 is still Proposed. These answers do not accept it.

### What the recordings changed (2026-12-09)

The observations are in each fixture directory's `README.md`. These four contradict the spec or
this plan, and slice 2 has to settle the last three:

1. **Suwayomi's default series feed has no stream links.** Each book links to a one-entry feed that
   has it. `OPDSEntry.detailHref` and `adoptingStream(from:)` are the approved adapter. Fetching
   the detail feed is slice 2's job.
2. **Komga's root has no `sort/new` link**, so AC 1 is tested without one. The spec's `newTitles`
   and `homeFeedCapabilities` (§3.3) rely on that link and would be empty on Komga.
3. **Komga and Kavita mark series links `kind=navigation`**, the same as folders. The spec's rule
   for what counts as a series (§3.2) cannot use the link type alone.
4. **Kavita's cover URLs contain the key.** The spec stores covers as absolute URLs in
   `Manga.coverURL` (§3.2), which would write the key into Library and History.

## Scope

**In (spec §9 slice 1):** `OPDSFeed`, `OPDSEntry`, `OPDSLink`, `OPDSFeedParser`, `ServerMangaID`,
`ServerChapterID`, recorded fixtures, and the ATS device check (AC 13, manual half; see Task 6).
**Accept:** AC 1–4.

**Out:** everything that talks to a network, stores anything or touches the app graph:
`ServerSource`, `ServerStore`, `ServerCredentialStore`, `ServerTransport`, the registry slot, the
`ImageCache` authorizer, Info.plist keys, Settings UI, the UI test. Also out: expanding a
`ServerChapterID` into page URLs (AC 5 belongs to `ServerSourceTests`, slice 2), series detection
(spec §3.2 "What counts as a series", used by `search`/`newTitles` in slice 2), and chapter-number
derivation (AC 6, slice 2).

Slice 1 is pure code: data in, values out. It has no reason to touch `SourceRegistry`,
`AppComposition`, `ImageCache` or any `.shared` singleton, and a diff that does is out of scope.

## Conventions for every task

- **TDD.** Write the test, run it red, implement, run it green, commit. One commit per task.
- **Run one suite** (whoever holds the native build lease):
  ```sh
  xcodebuild -scheme MangaCarta \
    -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
    test -only-testing:MangaCartaTests/OPDSFeedParserTests
  ```
  Keep `OS=26.5`. Parallel testing stays on (`CLAUDE.md`, "Commands").
- **New files.** `MangaCarta/Models/` is a synchronized group: `OPDSFeed.swift` and
  `ServerSourceIDs.swift` need no `project.pbxproj` edit. `MangaCartaTests/` is **not**
  synchronized: each new test file needs
  ```sh
  xcp add-file "$PWD/MangaCarta.xcodeproj" \
    --file "$PWD/MangaCartaTests/OPDSFeedParserTests.swift" --targets MangaCartaTests
  ```
  Fixture files under `MangaCartaTests/__Fixtures__/` need nothing: they are read from `#filePath`
  (`MangaCartaTests/__Fixtures__/README.md`). Run `git diff --stat MangaCarta.xcodeproj` immediately
  before `git add`, not right after `xcp` (`CLAUDE.md`, "Adding files to the project").
- **Swift Testing** (`@Test`, `#expect`, `#require`, `@Test(arguments:)`) for both new suites.

### CI constraints (Xcode 16.4 / Swift 6.0)

CI pins `macos-15` (`.github/workflows/`, the `runs-on` lines at :129, :163, :240), which builds with
Xcode 16.4 / Swift 6.0. Local is Xcode 27.2 / Swift 6.4, so a green local run proves nothing about
newer syntax. In this slice:

- **No** isolated conformances (`extension X: @MainActor P`), `nonisolated(nonsending)`,
  `@concurrent` or `Task.immediate` (`CLAUDE.md`, "Commands"). Slice 1 needs none of them: every
  type is a nonisolated value type and the parser is synchronous.
- **No** Swift 6.2+ test-side features: no exit tests (`#expect(processExitsWith:)`), no
  `Attachment.record`, no raw-identifier test names (`` func `parses the root` ``), no
  `Issue.record` severities. Name tests as the spec's §8 names them.
- **`XMLParserDelegate` is a non-`Sendable` `NSObject`.** Follow `ComicInfo.parse`
  (`MangaCarta/Models/ComicInfo.swift:21-38`, delegate at `:51`): create the delegate inside one
  synchronous call, never store it, never cross an `await` with it. The public result types are
  `Sendable` structs.
- Open the PR as a draft early so CI's 16.4 build runs before review.

## Seams (now and for the slices that follow)

Slice 1 adds none. These are the rules later slices must keep; they are listed here so a reviewer of
slice 1 can check the types do not paint slice 2 into a corner.

| Seam | Rule | Where it lands |
|---|---|---|
| Registry | `ServerSourceRegistrar` takes the composition's `SourceRegistry` as an init parameter. Never `SourceRegistry.shared`, which survives only as the production default and in previews (`CLAUDE.md`, Architecture; the 2026-09-02 bug). Registration goes through a new `setServerSources(_:)`; `setInstalledSources` (`SourceRegistry.swift:108`) replaces the whole non-built-in tail today, so servers need their own segment (spec §4.3). | Slice 2 |
| Images | The `ServerRequestAuthorizing` instance is passed into the `ImageCache` that `AppComposition` builds (`AppComposition.swift:622`). Views read that cache from `\.imageCache` (`AppComposition.swift:174`); `ImageCache.shared` keeps a no-op authorizer so previews are unchanged. | Slice 3 |
| Transport | `ServerTransport` is a protocol; tests inject a stub that maps paths to the fixtures this slice records. Nothing reaches a real server in CI. | Slice 2 |
| Credentials | Injected `ServerCredentialStore` over a data-store protocol, mirroring `MALKeychainCredentialDataStore` (`MALCredentialStore.swift:114`, accessibility at `:142`). Tests use an in-memory store. See Owner questions in the PR. | Slice 2 |
| Capability split | `participatesInExternalMatching` is a protocol **requirement** beside `participatesInUpdates` (`MangaSource.swift:87`, default `:132`), and replaces it at the metadata-upgrade gate (`AppComposition.swift:506`, `listingParticipates`). | Slice 2 |

Slice 1's types are plain values that slice 2 consumes, so none of the above changes them.

## Spec ambiguities this plan resolves

1. **Where a `ServerMangaID` path is relative to.** §3.2 says the path is "relative to the server
   root" (example `/opds/v1.2/series/0A1B2C`), then that `ServerMangaID` "must strip the record's
   catalog-root prefix". Those disagree on Komga: its catalog root is `/opds/v1.2/catalog` and its
   series live at `/opds/v1.2/series/…`, which is not below the catalog root. **This plan takes
   "relative to the origin" (scheme + host + port removed, path and query kept), and replaces the
   Kavita key segment with the literal token `{key}`**, the same token §3.4 already uses for the
   stored `catalogURL`. That meets every AC 4 clause (relative, unique, key-free) and keeps the id
   fetchable: slice 2 substitutes the key from the Keychain only when building the `URLRequest`.
   Consequence: a server behind a reverse proxy with a base path (`https://host/komga/opds/…`) that
   is later reached without one changes its ids. The spec's address-change promise holds for host
   and port changes, which is the case it names.
2. **Which type `notOPDS` belongs to in slice 1.** §5 lists `notOPDS` as a `ServerSourceError`, which
   is a slice-2 type. Slice 1 throws `OPDSFeedError.notOPDS` from the parser; slice 2 maps it to
   `ServerSourceError.notOPDS`. AC 3's test asserts the parser error.
3. **PSE's namespace prefix.** The spec writes `pse:count`. The prefix is whatever the document
   declares for `http://vaemendis.net/opds-pse/ns`; a server may use another. The parser resolves
   attributes by namespace, not by the literal `pse:` (Task 2, mutation P2).

## Files

| File | New/changed | Holds |
|---|---|---|
| `MangaCarta/Models/OPDSFeed.swift` | new | `OPDSFeed`, `OPDSEntry`, `OPDSLink`, `OPDSStreamLink`, `OPDSFeedError`, `OPDSFeedParser` |
| `MangaCarta/Models/ServerSourceIDs.swift` | new | `ServerMangaID`, `ServerChapterID` |
| `MangaCartaTests/OPDSFeedParserTests.swift` | new, `xcp` | AC 1–3 and the fixture cases below |
| `MangaCartaTests/ServerSourceIDsTests.swift` | new, `xcp` | AC 4 and the id cases below |
| `MangaCartaTests/__Fixtures__/opds/suwayomi/` | new | Recorded Suwayomi responses + `README.md` + `provenance.json` |
| `MangaCartaTests/__Fixtures__/opds/komga/` | new | Recorded Komga responses (spec §7 list) |
| `MangaCartaTests/__Fixtures__/opds/kavita/` | new | Recorded Kavita root + one series, key replaced by `TESTKEY0000` |
| `MangaCartaTests/__Fixtures__/opds/synthetic/` | new | Hand-written edge cases (Task 4) |
| `MangaCartaTests/__Fixtures__/README.md` | changed | One table row per new directory |
| `docs/superpowers/specs/komga-opds-slice1-mutations.json` | new | Task 5 (beside the other slices' mutation files) |

## Tasks

### Task 0 — Capture the recorded fixtures (one-time, on the dev machine, never in CI)

A live server is used **once**, to record responses. Tests never fetch anything.

1. Run each server locally (container or jar), bound to `127.0.0.1`. Record the exact server
   version in each directory's `README.md`.
2. Load **only public-domain or original books** (spec §7). For Suwayomi this means its built-in
   *Local source* with files placed in its local folder, **not** any installed extension: an
   extension would make the fixture a recording of a third-party site, which is what ADR-0003
   Amendment 6 keeps out of this repository. Two series of three short CBZ books each is enough.
3. Capture with `curl` and Basic auth to a throwaway account; save bodies byte-for-byte.
   - **Suwayomi** (`/api/opds/v1.2`): root, the navigation feed that lists series, one series feed
     with its books, a page-2 feed if Suwayomi paginates, the OpenSearch description and one search
     result, if Suwayomi serves them.
   - **Komga** (`/opds/v1.2/catalog`): spec §7's list — root, "latest series" page 1 with a `next`
     link, page 2, a series with three books (one without a PSE link; a PDF/EPUB book gives this),
     OpenSearch description, a search result.
   - **Kavita** (`/api/opds/<key>`): root and one series; replace every occurrence of the key with
     `TESTKEY0000`, and nothing else.
4. Write `provenance.json` per directory (request URL with host replaced by `http://127.0.0.1:<port>`,
   capture time UTC, SHA-256 of the saved body), following `__Fixtures__/mangakatana/`.
5. Scrub check: `rg -n -i "authorization|password|apikey|<real key>|<your LAN IP>"` over the new
   directories finds nothing.

**Stop condition.** Suwayomi's feed layout is unverified (`docs/research/2026-11-30-source-candidates.md:184-186`).
If its series feed does **not** list books that carry PSE stream links, stop after recording and
report what the feed does contain. Do not bend the parser to fit; whether v1 supports a differently
shaped server is an owner question.

Commit: fixtures and READMEs only.

### Task 1 — Value types

`MangaCarta/Models/OPDSFeed.swift`, value types only (no parser yet):

```swift
struct OPDSLink: Equatable, Sendable {
    let rel: String?          // e.g. "search", "next", "subsection", "http://opds-spec.org/sort/new"
    let type: String?         // media type, kept verbatim (Komga/Kavita put ";profile=…;kind=…" here)
    let href: String          // raw, unresolved; resolving against a base URL is slice 2's job
    let title: String?
}

struct OPDSStreamLink: Equatable, Sendable {
    let hrefTemplate: String  // still contains "{pageNumber}" (and "{maxWidth}" if present)
    let count: Int?           // nil when the PSE count attribute is missing or not an integer
}

struct OPDSEntry: Equatable, Sendable {
    let id: String?           // Atom <id>, kept for diagnostics only (spec §3.2 rejects it as identity)
    let title: String
    let summary: String?      // <summary>, else <content> text
    let authors: [String]
    let categories: [String]  // <category label>, else term
    let links: [OPDSLink]     // non-PSE links of this entry only
    let stream: OPDSStreamLink?
    /// A book is streamable only when it has a PSE link **with** a usable count.
    var isStreamable: Bool { (stream?.count ?? 0) > 0 }
}

struct OPDSFeed: Equatable, Sendable {
    let id: String?
    let title: String
    let subtitle: String?
    let links: [OPDSLink]     // feed-level links only, never an entry's
    let entries: [OPDSEntry]
    func link(rel: String) -> OPDSLink? { links.first { $0.rel == rel } }
}

enum OPDSFeedError: Error, Equatable, Sendable { case notOPDS }
```

No test of its own: Task 2's tests cover it. Commit with Task 2 if preferred.

### Task 2 — `OPDSFeedParser` (AC 1, 2, 3)

```swift
enum OPDSFeedParser {
    static func parse(_ data: Data) throws -> OPDSFeed
}
```

**Red first**, in `OPDSFeedParserTests`:

| Test | Fixture | Asserts |
|---|---|---|
| `parsesKomgaRootCatalog` (AC 1) | `komga/root.xml` | title; `link(rel: "http://opds-spec.org/sort/new")` and `link(rel: "search")` present; the navigation entries by title; **no** entry link leaks into `feed.links` |
| `parsesPSEStreamLinks` (AC 2) | `komga/series.xml` | three entries; two have `hrefTemplate` containing `{pageNumber}` and the recorded `count`; the third has `stream == nil` and `isStreamable == false` — present, not dropped |
| `rejectsMalformedAndNonAtom` (AC 3) | `synthetic/malformed.xml`, `synthetic/not-atom.html`, `synthetic/feed-without-atom-namespace.xml` | each throws `OPDSFeedError.notOPDS`; none crashes |
| `parsesSuwayomiRootCatalog` | `suwayomi/root.xml` | title and its navigation entries |
| `suwayomiSeriesBooksCarryPSE` | `suwayomi/series.xml` | every book streamable with its recorded count (skip-free only if Task 0 found PSE; otherwise this test is not written and the stop condition applies) |
| `parsesKavitaRootAndSeries` | `kavita/*.xml` | title, entries; hrefs contain `TESTKEY0000` verbatim (the parser does not strip; ids do) |
| `readsPSECountUnderAnyPrefix` | `synthetic/pse-other-prefix.xml` (declares the PSE namespace as `ps:`) | count read |
| `missingCountIsUnstreamable` | `synthetic/pse-missing-count.xml` | `stream != nil`, `count == nil`, `isStreamable == false` |
| `keepsTextSplitAcrossCallbacks` | `synthetic/non-ascii.xml` (CJK title, `&amp;` entity, CDATA summary) | exact title and summary strings |
| `doesNotResolveExternalEntities` | `synthetic/external-entity.xml` (a `SYSTEM "file:///…"` entity in the title) | title does not contain the referenced file's text |

Implementation notes:

- `XMLParser(data:)` with `shouldProcessNamespaces = true` and `shouldReportNamespacePrefixes = true`;
  `shouldResolveExternalEntities` stays `false` (its default; set it explicitly so a mutation can
  flip it).
- Match elements by `namespaceURI` + local name: Atom `http://www.w3.org/2005/Atom`, PSE
  `http://vaemendis.net/opds-pse/ns`. Track declared prefixes from `didStartMappingPrefix` to find
  the PSE count attribute, whose dictionary key is prefixed. Pin the observed key shape with the
  `ps:` fixture rather than assuming it.
- The root element must be Atom `feed`; otherwise, or when `parse()` returns `false`, throw
  `notOPDS`.
- A link is a PSE stream link when its `rel` is `http://vaemendis.net/opds-pse/stream`.
- Accumulate text with `+=` and trim at element end (`ComicInfo.swift:70`, `:72-78` do the same).
- Track depth so `<link>` under `<entry>` goes to the entry, under `<feed>` to the feed.

### Task 3 — `ServerMangaID` and `ServerChapterID` (AC 4)

`MangaCarta/Models/ServerSourceIDs.swift`:

```swift
struct ServerMangaID: Equatable, Hashable, Sendable {
    let serverID: UUID
    let path: String          // origin-relative path + query, Kavita key replaced by "{key}"
    static let keyToken = "{key}"

    /// `href` may be absolute or origin-relative. Returns nil for a different origin than `serverOrigin`.
    init?(serverID: UUID, href: String, serverOrigin: URL, pathKey: String?)
    init?(rawValue: String)   // "<lowercased uuid>|<path>", split on the FIRST "|"
    var rawValue: String
}

struct ServerChapterID: Equatable, Hashable, Sendable {
    let count: Int            // > 0
    let template: String      // origin-relative, "{pageNumber}" kept, key replaced by "{key}"
    init?(count: Int, hrefTemplate: String, serverOrigin: URL, pathKey: String?)
    init?(rawValue: String)   // "<count>|<template>", split on the FIRST "|"
    var rawValue: String
}
```

**Red first**, in `ServerSourceIDsTests`:

| Test | Asserts |
|---|---|
| `mangaIDIsRelativeUniqueAndKeyFree` (AC 4) | from the Kavita fixture's series href with `pathKey: "TESTKEY0000"`: `rawValue` starts with the lowercased UUID then `|`; contains no scheme, host or port; does not contain `TESTKEY0000`; contains `{key}`; round-trips through `init(rawValue:)`. Two different server UUIDs with the same href give different `rawValue`s |
| `mangaIDKeepsQueryAndPipes` | a path with a query string and a `|` in it round-trips intact |
| `mangaIDRefusesOtherOrigins` | an absolute href on a different host or port returns nil |
| `mangaIDRejectsMalformedRaw` | `""`, `"not-a-uuid|/x"`, `"<uuid>"` with no separator, `"<uuid>|"` with an empty path → nil |
| `chapterIDRoundTrips` | from the Komga series fixture's stream link; `{pageNumber}` survives; round-trips |
| `chapterIDRejectsBadCounts` | count `0`, `-1`, non-numeric → nil, both from init and from `rawValue` |
| `chapterIDIsKeyFree` | from the Kavita fixture: no `TESTKEY0000`, `{key}` present |

Zero-based page numbering (spec §3.2, "to be confirmed against the fixture") is **recorded** here,
not built: Task 0's README notes what the recorded `pse:count` and the server's own page-1 URL show,
so slice 2's AC 5 test can assert it.

### Task 4 — Synthetic fixtures and the fixture README

Hand-written, minimal, each with a one-line comment saying what it exercises: `malformed.xml`
(truncated mid-element), `not-atom.html`, `feed-without-atom-namespace.xml`, `no-search.xml`,
`pagination-loop-1.xml` / `pagination-loop-2.xml` (each `next` points at the other; used by slice 2's
cap test, recorded now so the fixture set is whole), `pse-missing-count.xml`, `pse-other-prefix.xml`,
`non-ascii.xml`, `external-entity.xml`.

Add rows to `MangaCartaTests/__Fixtures__/README.md`: `opds/suwayomi/`, `opds/komga/`, `opds/kavita/`
(real, with server versions and capture dates) and `opds/synthetic/` (hand-written).

### Task 5 — Mutation testing

Run by whoever holds the lease, after Tasks 1–4 are green:

```sh
python3 -I scripts/mutate.py docs/superpowers/specs/komga-opds-slice1-mutations.json --check
python3 -I scripts/mutate.py docs/superpowers/specs/komga-opds-slice1-mutations.json --report mutations.md
```

Paste the table into the PR. The `old` strings below match the sketches above; **adjust each to the
landed code, keeping the intent**, then `--check`.

| id | File | Mutation (`old` → `new`, intent) | Should be killed by |
|---|---|---|---|
| P1 | `OPDSFeed.swift` | root check drops the Atom namespace test (accept any `feed`) | `OPDSFeedParserTests/rejectsMalformedAndNonAtom` |
| P2 | `OPDSFeed.swift` | count attribute looked up by the literal `"pse:count"` instead of the declared prefix | `OPDSFeedParserTests/readsPSECountUnderAnyPrefix` |
| P3 | `OPDSFeed.swift` | `(stream?.count ?? 0) > 0` → `stream != nil` | `OPDSFeedParserTests/missingCountIsUnstreamable` |
| P4 | `OPDSFeed.swift` | ignore `parse()`'s `false` and return what was read | `OPDSFeedParserTests/rejectsMalformedAndNonAtom` |
| P5 | `OPDSFeed.swift` | entry-depth check removed, so entry links land in `feed.links` | `OPDSFeedParserTests/parsesKomgaRootCatalog` |
| P6 | `OPDSFeed.swift` | text `buffer += string` → `buffer = string` | `OPDSFeedParserTests/keepsTextSplitAcrossCallbacks` |
| P7 | `OPDSFeed.swift` | `shouldResolveExternalEntities = false` → `true` | `OPDSFeedParserTests/doesNotResolveExternalEntities` (if it SURVIVES because the platform refuses the entity anyway, mark it `equivalent` with that reason) |
| P8 | `OPDSFeed.swift` | books without a PSE link skipped instead of kept with `stream == nil` | `OPDSFeedParserTests/parsesPSEStreamLinks` |
| I1 | `ServerSourceIDs.swift` | split on the last `|` instead of the first | `ServerSourceIDsTests/mangaIDKeepsQueryAndPipes` |
| I2 | `ServerSourceIDs.swift` | Kavita key replacement removed | `ServerSourceIDsTests/mangaIDIsRelativeUniqueAndKeyFree` |
| I3 | `ServerSourceIDs.swift` | UUID not lowercased | `ServerSourceIDsTests/mangaIDIsRelativeUniqueAndKeyFree` |
| I4 | `ServerSourceIDs.swift` | keep the absolute URL instead of the origin-relative path | `ServerSourceIDsTests/mangaIDIsRelativeUniqueAndKeyFree` |
| I5 | `ServerSourceIDs.swift` | query dropped when relativising | `ServerSourceIDsTests/mangaIDKeepsQueryAndPipes` |
| I6 | `ServerSourceIDs.swift` | origin check removed (any host accepted) | `ServerSourceIDsTests/mangaIDRefusesOtherOrigins` |
| I7 | `ServerSourceIDs.swift` | `count > 0` → `count >= 0` | `ServerSourceIDsTests/chapterIDRejectsBadCounts` |
| I8 | `ServerSourceIDs.swift` | chapter template key replacement removed | `ServerSourceIDsTests/chapterIDIsKeyFree` |

Every `tests` entry uses the `MangaCartaTests/<Suite>` form `scripts/mutate-examples/updates-timeline.json`
uses (whole suite per mutation is fine for a suite this size).

### Task 6 — The ATS device check (AC 13, manual half)

The spec puts this in slice 1, while the `NSAllowsLocalNetworking` key itself lands in slice 3. The
check needs a physical iPhone on the owner's network and a server on a private IPv4 address; no agent
can run it. Proposed procedure, if the owner keeps it in slice 1:

1. On a throwaway local branch (never pushed), add `NSAppTransportSecurity` →
   `NSAllowsLocalNetworking = YES` to `MangaCarta/Info.plist` and a DEBUG-only button that loads
   `http://<private IPv4>:<port>/<catalog path>` with a bare `URLSession` data task.
2. Install on device with the existing development team, tap it, confirm the Local Network prompt
   appears and, once allowed, a 200 (or 401) arrives.
3. Change the URL to `http://<a public host name>` and confirm ATS refuses it.
4. Record device model, iOS version, server and both outcomes in the slice-1 PR. Delete the branch.

Whether to do this now or move it to slice 3 is an owner question (PR body).

## Definition of done (slice 1)

- AC 1–4 tests and the extra cases above green locally on `iPhone 17 Pro, OS=26.5`.
- CI green on Xcode 16.4 (draft PR opened early).
- Mutation table: every mutation KILLED, or `equivalent` with a stated reason.
- Fixture READMEs record server versions, capture dates and the scrub check.
- AC 13 manual half recorded in the PR, or explicitly moved to slice 3 by the owner.
- No change outside the files table. In particular no `SourceRegistry`, `AppComposition`,
  `ImageCache` or `Info.plist` edit on the merged branch.
