# Komga / OPDS slice 2 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Date:** 2026-12-14

**Status:** Plan for review; field mappings and the other owner questions below are not decisions. The owner confirmed on 2026-12-14 that unrated server titles remain visible and only clearly adult-marked titles filter.

**Goal:** Build the stored, authenticated server Source behind injected test registration, proving design AC 5–8, 10–12 and 14–16.

**Architecture:** A compiled `ServerSource` consumes slice 1's pure OPDS values and opaque ids through a same-origin transport. Separate server and installed registry segments preserve identity; explicit search and external-matching capabilities describe what callers may do. Classification plugs into the existing discovery gate only after the owner chooses its field/value evidence; unrated server titles remain visible.

**Tech Stack:** Foundation, Security/Keychain, URLSession, Swift Testing; no third-party dependencies.

**Spec:** [Komga / OPDS design](../specs/2026-11-09-komga-opds-source-design.md), whole document including its 2026-12-14 note. Read alongside [slice 1's plan](2026-12-08-komga-opds.md), [ADR-0029 Amendment 1](../../adr/0029-a-readers-own-server-is-a-compiled-source.md#amendment-1--slice-2-owner-answers-2026-12-14), [ADR-0022 Amendments 6–8](../../adr/0022-no-adult-source-in-the-release-build.md#amendment-6--a-mixed-source-is-visible-the-gate-hides-adult-titles-not-the-source), and [the glossary](../../glossary.md). ADRs supersede the design's original adult exemption and search presentation.

**Evidence baseline:** `origin/main` at `885d98b`, after parser/id PR #488. File names and member names below were checked at this baseline; historical line numbers in the design are not current.

## Owner answers (2026-12-14)

The owner approved proceeding with the recommendations after merging #496:

1. Use OPDS evidence only for classification; the recorded feeds remain unrated and visible. Native-API rating adapters are deferred beside slice 6. See [ADR-0022 Amendment 8](../../adr/0022-no-adult-source-in-the-release-build.md#amendment-8--the-adult-content-switch-applies-to-the-readers-own-server-2026-12-14).
2. Recognize recorded Komga latest-series and Kavita recently-added URL shapes, without localized labels or recursive crawling. No usable feed means no Home rail.
3. Disable Suwayomi page-load progress writes, including prefetch; see [ADR-0029 Amendment 2](../../adr/0029-a-readers-own-server-is-a-compiled-source.md#amendment-2--page-loads-do-not-write-progress-2026-12-14).
4. A PSE `{maxWidth}` template with unknown original dimensions is unsupported at original quality; never guess a width.
5. Reserve every real chapter number first, then assign duplicates the first unused decimal in feed order: `[1, 1, 1.1]` becomes `[1, 1.2, 1.1]`.

## Global constraints

- iOS 17.5; no package manager or additional dependency.
- Scope is design §9 slice 2. No UI, Info.plist change, live-server probe, DEBUG launch hook, image loading, production server registration, or Komga REST/progress implementation.
- Server instances are registered **only from tests**. `AppComposition` changes only the two metadata eligibility closures described below; `builtInSources()` remains Local alone.
- `server:<lowercased UUID>` is a Source, a series is a Listing, and browsing does not Mint a Work. No library/history/schema migration.
- Credentials are device-only, never synchronizable. Passwords and Kavita keys never enter JSON, UserDefaults, Listing ids, cover/page values, diagnostic descriptions, or error messages.
- No Extension Host API or public-image destination-policy relaxation. Network authority is scheme + host + effective port of a configured server; cross-origin redirects are refused.
- Hide search without OpenSearch; do not filter previously loaded titles as a substitute. This slice exposes the capability; slice 4 consumes it in UI.
- ADR-0022 A8 applies. Unrated server titles stay visible (owner direction, 2026-12-14); only clearly adult-marked titles filter. Do not implement the field/value mapping, age threshold or category heuristic before owner question 1 is answered. Task 5 is a merge gate, not a discretionary follow-up.

## Review focus

1. A removed server must remain unavailable after an Extension sync **and a relaunch**, never route its Listing through the active Source (Task 6).
2. A Kavita cover's query key is as secret as its catalog path key; sanitization must happen before a `Manga` escapes the adapter (Tasks 1 and 4).
3. A failed second chapter page or Suwayomi detail fetch must not publish a partial chapter count as a successful refresh (Tasks 3, 4 and 7).
4. No-search must dispatch through `any MangaSource`, independent of Home-feed capabilities; malformed OpenSearch must not accidentally enable local search (Tasks 3 and 4).
5. Both `AppComposition` metadata gates must change; changing only `listingParticipates` leaves `metadataEligibility` sending server titles to providers (Task 7).

## Conventions for every task

- TDD: add named tests with the assertions below, run red, implement minimally, run green, inspect the diff, commit the task. Compile failure establishes a missing interface only; behavioral assertions must also run before completion.
- New suites use Swift Testing (`@Suite`, `@Test`, `#expect`, `#require`), with in-memory transport/Keychain and isolated `TestDefaults`/`TestDirectory` as existing suites do. Fixtures load via `OPDSFixture` and `#filePath`; no real network or private library in CI.
- Only the holder of the native build lease runs builds/mutations. Planning this document runs **no `xcodebuild`**. Execution uses:

  ```sh
  xcodebuild -scheme MangaCarta \
    -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
    -parallel-testing-enabled YES test -only-testing:MangaCartaTests/ServerSourceTests
  ```

  Substitute the task's suite(s), retain `OS=26.5`, and leave parallel testing enabled. Red means the intended assertion fails; green means all selected tests pass.
- `Models/` and `Services/` are synchronized groups. `MangaCartaTests/` is not: add every new Swift test file with `xcp add-file "$PWD/MangaCarta.xcodeproj" --file "$PWD/MangaCartaTests/<Name>.swift" --targets MangaCartaTests`. Fixtures and docs require no Xcode entry. `Views/` is also not synchronized but is out of scope; nested `Views/Components/` is synchronized.
- Check `git diff --stat MangaCarta.xcodeproj` immediately before staging; Xcode can rewrite the project while open. Keep only task-relevant project changes.
- Open the implementation PR as a draft early for CI; this document's PR is docs only and does not claim runtime proof.

### CI constraints (Xcode 16.4 / Swift 6.0)

CI uses `macos-15`, Xcode 16.4 / Swift 6.0; local Xcode 27.2 / Swift 6.4 cannot establish syntax compatibility. No isolated conformances (`extension X: @MainActor P`), `nonisolated(nonsending)`, `@concurrent`, or `Task.immediate`. No exit tests, `Attachment.record`, raw-identifier test names, or `Issue.record` severities requiring later Swift Testing. Use an actor for mutable server state and a conventional delegate/wrapper for URLSession, not newer isolated conformance syntax. Create XML parser delegates inside synchronous parsing calls; never carry them across `await`.

## Seams and files

Slice 1 already provides `OPDSFeedParser.parse(_:)`, `OPDSEntry.detailHref`, `adoptingStream(from:)`, `ServerMangaID(serverID:href:serverOrigin:pathKey:)`/`init(rawValue:)`, and the analogous chapter id. Keep those id spellings: origin-relative path/query, UUID prefix for manga ids, literal `{key}` token, split at the first `|`. Host/port moves work; changing a reverse-proxy base path is not promised to preserve ids.

| File | Action / responsibility |
|---|---|
| `MangaCarta/Services/ServerStore.swift` | New synchronized: versioned `ServerRecord`, atomic store, retained known server ids |
| `MangaCarta/Services/ServerCredentialStore.swift` | New synchronized: secret values, injected data store, Keychain adapter, reinstall protection |
| `MangaCarta/Services/ServerTransport.swift` | New synchronized: protocol, URLSession transport, request policy and secret substitution |
| `MangaCarta/Models/ServerSource.swift` | New synchronized: MangaSource adapter, errors, book numbering/page expansion |
| `MangaCarta/Models/ServerCatalog.swift` | New synchronized: immutable discovered capabilities and small fixture-backed catalog layout adapter |
| `MangaCarta/Models/ServerOpenSearch.swift` | New synchronized: bounded OpenSearch description parser/template expansion |
| `MangaCarta/Models/ServerContentPolicy.swift` | New synchronized **only after question 1**: chosen classification seam |
| `MangaCarta/Models/AdultContentFilter.swift` | After approval: explicit unrated-server admission override, preserving Extension defaults |
| `MangaCarta/Models/MangaSource.swift` | Add protocol requirements `supportsSearch`, `participatesInExternalMatching` and defaults |
| `MangaCarta/Models/ExtensionSource.swift` | Derive `supportsSearch` from declaration `.search`; preserve rating/filter behavior |
| `MangaCarta/Models/LocalSource.swift` | Explicit `supportsSearch = false` |
| `MangaCarta/Services/SourceRegistry.swift` | Third segment, recomposition, separate known-id ownership |
| `MangaCarta/Services/ExtensionSourceRegistrar.swift` | Keep its known-id setter Extension-owned; it must not erase server knowledge |
| `MangaCarta/Services/ServerSourceRegistrar.swift` | New synchronized: injected store/transport factory/registry; explicit test-invoked `sync()` only |
| `MangaCarta/Services/AppComposition.swift` | Replace `participatesInUpdates` in **both** metadata-upgrade eligibility closures; no registrar construction |
| `MangaCartaTests/ServerStoreTests.swift`, `ServerCredentialStoreTests.swift`, `ServerTransportTests.swift`, `ServerOpenSearchTests.swift`, `ServerSourceTests.swift`, `ServerContentPolicyTests.swift`, `ServerSourceRegistrarTests.swift`, `SourceCapabilityTests.swift` | New, each needs `xcp`; policy suite waits for owner choice |
| `MangaCartaTests/SourceRegistryTests.swift`, `LibraryRefreshCoordinatorTests.swift`, `ListingCountCacheTests.swift`, `MetadataUpgradeQueueTests.swift` | Extend existing suites; no new Xcode entries |
| `MangaCartaTests/__Fixtures__/opds/synthetic/` | Add small adversarial/numbering/catalog fixtures with comments; never edit recordings to fit code |
| `docs/superpowers/specs/komga-opds-slice2-mutations.json` | Execution adds exact mutation manifest and proof report beside existing proof artifacts |

**Slice 3 seam, design only here:** retain a key-free URL containing `{key}` (URL may serialize its braces as `%7Bkey%7D`) for pages and covers, substituting secrets only while authorizing a request. The future `ServerRequestAuthorizing.authorizedRequest(for:) async -> URLRequest?` shares the transport's exact-origin and substitution rules. Inject it into the composition's `ImageCache`; previews retain no-op authorization. Do not edit `ImageCache` now. Its current memory/disk/prefetch keys include Source-qualified Referer policy when present; do not copy the design's historical claim that all keys are URL-only. Slice 3 must retain byte/pixel limits, cookieless requests and redirect restrictions and verify token handling before any image is loaded.

## Tasks

### Task 1 — Non-secret records and secure credentials (AC 14, 15)

**Files:** `ServerStore.swift`, `ServerCredentialStore.swift`; corresponding test suites.

**Interfaces:** `ServerRecord: Codable, Equatable, Sendable` carries design §3.4's `id: UUID`, `name: String`, `catalogURL: URL`, `authMode: ServerAuthMode` (`none`, `basic`), `username: String?`, `flavour: ServerFlavour` (`opds`, `komga`), `addedAt: Date`, `allowsCleartext: Bool`. Catalog URLs contain only the `{key}` token. Task 5 may add only fields the approved mapping requires before this unreleased v1 schema is finalized. `ServerStore` is an actor with `init(directory: URL)`, `records() throws -> [ServerRecord]`, `upsert(_:) throws`, `remove(id: UUID) throws`, `knownServerIDs() throws -> Set<UUID>`. Version-1 envelope has `version`, `servers`, `knownServerIDs`; removals retain only the UUID tombstone, no address or secret.

`ServerCredentialStore` is an actor with `load(serverID:) throws -> ServerCredential?`, `save(_:serverID:) throws`, `delete(serverID:) throws`. Inject `ServerCredentialDataStore` with `read(account:)`, `replace(_:account:)`, `delete(account:)`, `deleteAllServerItems()` throwing operations, and a separate installation-marker store. `ServerCredential` contains optional `password` and `pathKey`; descriptions/debug descriptions are redacted. Prefix enumeration deletes only this service's `server.` accounts, never MAL credentials.

- [ ] Add `ServerStoreTests.roundTripsAndRefusesUnknownVersion`: two records round-trip preserving UUID/order; unknown version and malformed data throw on load **and mutation**, original bytes stay unchanged. Missing file is empty; failed atomic write leaves previous data readable. `removalRetainsOnlyKnownIdentity` verifies UUID tombstone survives reopening, while the removed record is gone.
- [ ] Add `ServerCredentialStoreTests.secretsLiveOnlyInKeychain`: assert accounts `server.<lowercase uuid>.password` and `.pathKey`; write/read/delete both; inspect JSON and isolated defaults bytes for absence of sentinel secrets. Inspect production adapter's injected SecItem request dictionaries for generic password, bundle-id service, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, and no synchronizable true value. A separate test service may exercise real Keychain cleanup; hermetic assertions must not touch production items.
- [ ] Add `reinstallClearsAllServerSecretsBeforeMarkingInstallation`, `keychainFailureDoesNotWriteMarkerOrEraseRecords`, `missingKeyDoesNotBecomeEmptyCredential`, `descriptionsRedactSecrets`: all accounts, including orphaned ids, are cleaned on missing marker; failed cleanup propagates and is retried; locked/unreadable differs from not-found.
- [ ] Run both suites red, implement atomic v1 persistence and injected Keychain adapter, run green, commit. Do not instantiate either store in production composition.

### Task 2 — Same-origin authenticated transport (AC 8)

**Files:** `ServerTransport.swift`, `ServerTransportTests.swift`; add AC-named adapter test in Task 4.

**Interfaces:** `protocol ServerTransport: Sendable { func get(_ url: URL) async throws -> Data }`; immutable transport binds one `ServerRecord`, credential store, and injected session/data-fetch boundary. `URLSessionServerTransport` builds requests from key-free URLs, retrieving credentials at request time. Shared `ServerRequestPolicy.authorizedRequest(for:record:credential:) throws -> URLRequest` performs token substitution and origin checking; slice 3 reuses it. Transport has injected `@Sendable (UUID) async -> Void` sign-in-required callback, no Settings dependency.

- [ ] Add `ServerTransportTests.basicAndNoneAuth`: exact UTF-8 `username:password` base64; `.none` has no Authorization even if a stale password exists. Cookie storage, automatic cookies and credential storage are disabled. Missing Basic password throws before network; unreadable Keychain propagates.
- [ ] Add `sameOriginRedirectsOnly`: allow normalized same-origin port (implicit 443 equals explicit 443), refuse changed scheme/host/port before sending the redirected request; test the actual redirect delegate through injected session events. Reject direct cross-origin feed, `next`, search, detail and template URLs, URL userinfo, non-HTTP(S), scheme-relative escapes, backslashes/control characters. No secret-bearing URL in failure descriptions.
- [ ] Add `pathAndQueryKeysSubstitutedOnlyInRequest`: use Kavita recording for `/api/opds/{key}` **and** `apiKey={key}` covers; raw and URL-escaped token forms work; a key containing reserved characters is encoded for its component once. Key-free URLs remain unchanged outside the request. A missing key fails before GET.
- [ ] Add `errorsAndLimitsAreBounded`: 401/403 and Suwayomi's recorded `404` **with** `WWW-Authenticate: Basic` signal unauthorized; ordinary 404 does not. Map connection failures to unreachable, TLS failure to certificateUntrusted, cancellation to cancellation. Enforce 8 MiB while receiving feed/OpenSearch bodies, timeout 30 seconds and at most 5 same-origin redirects. Do not return partial bytes on failure.
- [ ] Run red, implement against injectable request/response/delegate boundary, run green, commit. Cleartext origin validation is implemented here for later Settings reuse: reject public HTTP names and CGNAT `100.64.0.0/10`; allow LAN IP literals/unqualified/`.local` names per design §3.6. `allowsCleartext` is not permission to bypass that validation. ATS keys/device proof remain slice 3.

### Task 3 — Discovered capabilities, OpenSearch and catalog layout

**Files:** `ServerCatalog.swift`, `ServerOpenSearch.swift`, `ServerOpenSearchTests.swift`, `MangaSource.swift`, `ExtensionSource.swift`, `LocalSource.swift`, `SourceCapabilityTests.swift`.

**Interfaces:** protocol requirements `supportsSearch: Bool` (default `true` to preserve existing conformers), `participatesInExternalMatching: Bool` (default `participatesInUpdates`). Extension search derives from `declaration.capabilities.supports(.search)`, Local search is false. `ServerOpenSearch.parse(_ data: Data) throws -> ServerOpenSearch` and `url(query: String, relativeTo: URL) throws -> URL` select one Atom results template with `{searchTerms}`; optional unknown placeholders are removed, required unknown placeholders refused. Apply slice 1's 8 MiB/64-level/entity restrictions. `ServerCatalog.discover(record:transport:) async throws -> ServerCatalog` fetches root and search description once and produces immutable `search: ServerOpenSearch?`, `newTitlesURL: URL?`.

- [ ] Add `SourceCapabilityTests.capabilitiesDispatchThroughExistential`: `any MangaSource` observes no-search and no-external-matching overrides; unchanged Extensions update/match as before and Local matches neither. Include an Extension declaration without `.search`.
- [ ] Add `ServerOpenSearchTests.recordedTemplatesEncodeTerms`: all three recorded descriptions; `灯 & +?#` occupies one escaped query value; no query injection; relative URLs resolve against the description response URL. `malformedOrHostileDescriptionsAreRefused` covers HTML, namespace spoof, DTD/entities, depth/size and required unknown template variables.
- [ ] Add `ServerOpenSearchTests.catalogHasNoSearchWithoutOpenSearch`: `synthetic/no-search.xml` yields `catalog.search == nil` without fetching a search description. Task 4 then pins `supportsSearch == false` via an existential and `search` throwing `unsupported("search")` without a GET or cached-title fallback. Advertised but malformed/unreachable description fails discovery explicitly, never synthesizes search. Slice 4 will hide UI from this capability, including empty Home states.
- [ ] Add `ServerOpenSearchTests.catalogDiscoveryUsesRecordedLayouts` after owner question 2: standard `sort/new`; Komga root's `/opds/v1.2/series/latest` navigation; Kavita's `/recently-added`; unsupported generic root gets no rail. Match documented path shapes relative to catalog prefix, **not translated labels**. Adapter layout detection must not silently set `flavour = komga` or enable REST.
- [ ] Add `ServerOpenSearchTests.seriesDetectionDoesNotMistakeFoldersForListings` after question 2: accept recorded Komga `/series/<id>`, Kavita `/api/opds/{key}/series/<id>` and Suwayomi `/series/<id>/chapters`; reject root, library/publisher/collection folders, individual acquisition books and book-detail entries. For an unrecognized generic subsection, perform at most one child-feed inspection to establish PSE books or book-detail links; do not recursively crawl a library.
- [ ] Run red, implement, run green, commit. Transport alone is insufficient to parse OpenSearch: slice 1 intentionally rejects descriptions as non-Atom feeds.

### Task 4 — ServerSource adapter, pagination, chapters and pages (AC 5–8)

**Files:** `ServerSource.swift`, `ServerSourceTests.swift`, synthetic fixture additions.

**Interfaces:** `ServerSource: MangaSource` is an immutable struct initialized with `record: ServerRecord`, `catalog: ServerCatalog`, `transport: any ServerTransport`, `redactedHref: @Sendable (String) async throws -> String`, plus Task 5's injected policy. The async redactor binds the credential store and hides the actual path/query key in raw feed hrefs before they reach id constructors or output values; it returns origin-relative/template text and never substitutes secrets into outgoing values. Task 2 owns this redactor beside the request policy so raw/percent-encoded key handling is tested once. It implements the existing protocol signatures verbatim. Identity is `server:<uuid>`; stamp it on **every** returned `Manga` (search, newTitles, `manga(id:)`). `mangaDetail` maps subtitle/summary, authors and categories; `manga(id:)` recovers from feed header without prior browse. Updates true; external matching false; browsable true; prefetch concurrency 4; no external ids, webURL, image report or Referer policy. `popular`/`latestUpdates` throw unsupported; Home rails are `["", "", "Latest series"]` with only `.newTitles` when discovered.

- [ ] Add `pageURLsSurviveAddressChange` (AC 5): existing self-describing chapter id works after new Source construction with changed host/port, without a feed GET; exact pages `0..<count`, query retained and `{key}` still redacted. Data saver expands `{maxWidth}` to 1600; full-quality behavior waits for question 4. Malformed ids, foreign server UUID in manga id, absent page placeholder and excessive counts throw; proposed bound 100,000 pages avoids hostile `Int.max` allocation.
- [ ] Add `chaptersPaginateAndNumber` (AC 6): two-page Suwayomi fixture gives 12 unique books; a duplicate book across pages is included once by canonical relative book/detail href or stream id, **not number**. Marker-first decimal extraction (`Vol.`, `Volume`, `Ch.`, `Chapter`, `#`), then first decimal, then original 1-based feed position; test `Saga 2024 Chapter 2.5` → 2.5, unnumbered title → position, and owner-approved duplicate-number rule (question 5). Keep recorded descending feed order; do not renumber by display sorting.
- [ ] Add `chapterPaginationStopsAtFiftyAndReportsIncomplete`: looping fixtures stop on repeated canonical `next` or at 50 pages, whichever comes first; 51 distinct pages and a later network failure throw incomplete/unreachable rather than return a successful partial count. Cancellation between pages stops further requests. This tightens the design's unspecified cap outcome to preserve AC 11.
- [ ] Add `suwayomiBookDetailsSupplyStreams`: fetch `detailHref`, call `adoptingStream(from:)`; one detail level only, reject ambiguous/multiple entries; direct-PSE variant fetches no detail. Parameterize malformed/failed detail replies: failures throw; genuinely unstreamable books are counted/skipped. `unstreamableSeriesThrowsAndMixedSeriesCountsSkippedBooks` asserts Komga's EPUB skipped count is 1 and all-unstreamable throws `noStreamableBooks`. Retain the count in an internal chapter-load result for slice 4 diagnostics; public API stays `[Chapter]`.
- [ ] Add `searchUsesOpenSearchTemplate` (AC 7): fixtures plus no-search branch; only series results, each `sourceId` exact. `transportAuthorizesSameOriginOnly` (AC 8) uses the real transport with injected wire responses, traverses root/search/next/book detail and asserts headers/refusals from Task 2.
- [ ] Add `listingPagesFollowNextWithoutWholeLibraryFetch`: limit/offset are logical unfiltered-entry windows; follow server-provided next links, never invent page-number bases (Komga is zero-based, others differ). A ledger keyed by operation/query/limit remembers next URLs; restarting Source can replay bounded pages, out-of-range offset fails explicitly. Filtering happens **after** selecting a window; an all-filtered page is terminal per ADR-0022 A7. No unbounded fetch to fill a visible page.
- [ ] Add `allConversionPathsStampIdentityAndRedactKeys`: recorded Kavita covers have no `TESTKEY0000` after mapping; thumbnail preferred then image; manga id/header/detail fallback all retain Source identity and unrated evidence. Root-relative and directory-relative hrefs resolve against their containing feed then pass exact-origin validation. Reuse slice 1 id constructors instead of a second encoding.
- [ ] Add `suwayomiProgressParameterFollowsOwnerChoice` after question 3; test expanded URLs and prefetch implications, without writing progress APIs.
- [ ] Run suite red, implement minimal adapter, run green with parser/id suites, commit. Policy-dependent discovery assertions use an explicit test policy, never a production fallback classification.

### Task 5 — Classification approval gate and later discovery integration (required before merge)

**Files:** `ServerContentPolicy.swift`, `ServerContentPolicyTests.swift`, `ServerSource.swift`, `MangaSource.swift`, `AdultContentFilter.swift`, `SourceRegistry.swift`; `ServerStore.swift` only if the approved option needs stored evidence. No UI. All changes in this task wait for field/value approval.

**Interfaces:** `ServerContentPolicy` produces `isNSFW: Bool`, `declaresAdultTitles: Bool`, and `rating(for entry: OPDSEntry) -> String?` for the approved evidence only. Inject it explicitly into Source construction; no implicit `false/false + nil` exemption. Keep title mapping separate from `AdultContentFilter.admits` so the owner choice slots in without rewriting transport/chapters. After approval, add protocol requirement `admitsUnratedTitlesForDiscovery: Bool` (default false, ServerSource true) and an `admitsUnratedTitles: Bool = false` argument to `AdultContentFilter.admits`. For nil ratings, admit when that override is true or the Source does not declare adult titles. Registry and ServerSource pass the same override; Extension callers retain the default. This preserves mixed-Extension unknown hiding while permitting mixed-server unknown visibility and keeping `declaresAdultTitles` truthful. If REST is chosen, update scope/fixtures/plan before implementing it.

- [ ] First record owner question 1's answer in the owning ADR amendment (do not rewrite ADR history); pin its exact field/value mapping here and promote the already-confirmed unknown-visible rule to an ADR-0022 amendment before implementation. **Stop this task until answered.** Do not infer approval from this plan's recommendation.
- [ ] Add `ServerContentPolicyTests.ownerApprovedEvidenceMapsWithoutGuessing`: rated adult, rated general, missing/unknown and contradictory evidence against the chosen table; numeric age and a source nsfw flag must not automatically become a sexual-content rating unless explicitly approved. `recordedFixturesRemainUnrated` proves `Test` category/ordinary descriptions do not magically yield safe/adult.
- [ ] Add `ServerSourceTests.adultSwitchFiltersDiscoveryOnly`: switch off removes erotica/pornographic, admits safe/suggestive, and always admits nil for server titles per the owner answer (while mixed Extension nil still hides); switch on admits all; search and newTitles both covered. `manga(id:)`, detail, chapters, saved-library refresh and history remain usable; `SourceRegistry.admitsForDiscovery` agrees, including recommendations using recovered listings. `SourceRegistryTests.serverAdultDeclarationControlsVisibility` pins mixed versus whole-adult visibility and `hasAdultSource`.
- [ ] Run red, implement chosen classification and call the existing filter at adapter discovery exits (as `ExtensionSource` does), run green, commit. Slice 4 still owes declared-age/toggle presentation; this slice proves only policy and registry behavior in tests.

### Task 6 — Registry segment, retained identity and test-only registrar (AC 16)

**Files:** `SourceRegistry.swift`, `ServerSourceRegistrar.swift`, `ExtensionSourceRegistrar.swift` if necessary; registry/store/registrar suites.

**Interfaces:** `setServerSources(_ servers: [MangaSource])` and existing installed setter recompute `builtIn + servers + installed` through one restoration helper. Keep `setKnownSourceIDs(_:)` Extension-owned; add `setKnownServerSourceIDs(_:)` and union the sets only at resolution, so replacing either snapshot cannot erase the other. Store tombstones provide server ids on relaunch. `@MainActor ServerSourceRegistrar.init(store: ServerStore, registry: SourceRegistry, makeSource: @escaping (ServerRecord) async throws -> ServerSource)` and `sync() async throws` load records/known ids and replace the server segment. Call explicitly from tests, no automatic production subscription or startup registration yet.

- [ ] Add `SourceRegistryTests.serverSourcesSurviveInstalledSourceChanges` (AC 16): register two servers plus Local/Extension; install, disable and uninstall Extension; server order, visibleSources and source ids preserved. Removing a server preserves its saved Listing but `source(for:) == nil`; never falls back.
- [ ] Add `knownServerIDsSurviveExtensionSyncAndRelaunch`: new registry, reopened store, registrar sync then Extension registrar sync, including empty lifecycle set; removed server still unavailable. Extension retired/disabled ids also remain unavailable. No `server:` string-prefix workaround at metadata call sites.
- [ ] Add `ServerSourceRegistrarTests.restoreEditRemovePreserveIdentity`: address edit keeps UUID and rebuilds Source; removing deletes both secret items through an explicit registrar `remove(id:) async throws` operation, retains tombstone and Library/history/pins, then syncs. A failed secret deletion is reported and retryable, not swallowed. New add gets a fresh UUID. `failedDiscoveryDoesNotInventZeroChapters` leaves an unavailable configured record retained for later retry.
- [ ] Add `SourceRegistryTests.serverAndInstalledSettersRestoreChosenSource`: stored server choice before sync, missing/returned source, adult-hidden choice, inverse setter ordering; Local remains first and non-browsable. `ServerSourceRegistrarTests.productionCompositionRegistersNoServers` checks injected composition retains its existing default Source set and performs no server GET.
- [ ] Run red, implement, run green with existing Extension registrar/registry suites, commit.

### Task 7 — Refresh, count-cache and privacy proof (AC 10–12)

**Files:** `AppComposition.swift`; existing coordinator/cache/queue test suites. `MetadataUpgradeQueue.swift` only if the mixed-Work privacy test below exposes unfiltered evidence aggregation. Change refresh/count production code only if these tests identify a real integration gap.

- [ ] Add `LibraryRefreshCoordinatorTests.serverListingRefreshesAndBacksOffWhenUnreachable` (AC 10): test-registered Source, saved Work, first successful chapter baseline then new book → one update event; unreachable retry → backoff and no event; no loss of previous frontier/read state. Use controlled clock, not sleeps.
- [ ] Add `ListingCountCacheTests.failedServerFetchRecordsNothing` (AC 11): exercise `FulfillmentCoordinator.reconcile` and refresh integration rather than only the cache's methods; failure with missing entry stays nil; failure with a prior successful count retains it, never writes 0. Later-page failure and cap-incomplete from Task 4 behave identically. Genuine successful empty feed may record 0; all-unstreamable failure may not.
- [ ] Add `MetadataUpgradeQueueTests.serverListingNotMatchedExternally` (AC 12): through composition's queue wiring, a server-only Work (including after server removal) causes zero resolver/provider calls and stays provisional, an Extension Work is eligible, Local's existing explicit-match behavior is unchanged. Exercise both ordinary queue eligibility and `metadataEligibility`; linked server+Extension Work may use eligible Extension evidence, never private server titles. If the current title aggregation includes server-only spellings for a mixed Work, identify that privacy gap and fix at the evidence selection seam with a focused test before claiming AC 12.
- [ ] Run red; change **both** `AppComposition` closures (baseline lines 550 and 553) to `participatesInExternalMatching`; known server Sources must remain matching-ineligible when unavailable, using retained registry membership. Preserve the historical eligible fallback for unregistered non-server ids (including dormant legacy and disabled Extension Listings); test both branches explicitly. Keep refresh and Library chapter-count gates on `participatesInUpdates`. Run green including existing local-matching/metadata regressions, commit.

### Task 8 — Mutation proof and whole-slice verification

- [ ] After focused suites pass, commit all target files so `scripts/mutate.py` can run its clean-target guard. Create the manifest below, replacing sketch tokens with exact landed strings; `--check` must validate every non-equivalent edit.
- [ ] Run focused suites, full `MangaCartaTests`, then the required repository CI checks on Xcode 16.4. No live server in CI. Run full scheme/UI checks if the repository's integration gate requires them; this slice adds no UI test or manual image-loading claim.
- [ ] Run mutations under the native build lease, attach table/report, fix survivors or explain equivalence. Review diff for accidental production registration, newer Swift syntax, Xcode churn and secrets. Commit proof artifacts and update PR.

## Mutation manifest outline

Execution file: `docs/superpowers/specs/komga-opds-slice2-mutations.json`, `{"runner":"swift","mutations":[...]}`. Paths below are under `MangaCarta/` unless tests; **old/new are sketches for planned code, not claims they exist now**. Match exact unique landed expressions before running. Each row's `tests` uses `MangaCartaTests/<Suite>`; named cases explain the expected kill. Do not count build errors as kills.

| id | File | old → new | tests / assertion |
|---|---|---|---|
| S2-ST1 | `Services/ServerStore.swift` | `version == 1` → `version >= 1` | `ServerStoreTests` / unknown version refused |
| S2-ST2 | `Services/ServerStore.swift` | `knownServerIDs.insert(id)` → omit insertion | `ServerStoreTests`, `SourceRegistryTests` / removed identity survives relaunch |
| S2-K1 | `Services/ServerCredentialStore.swift` | `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` → `kSecAttrAccessibleAfterFirstUnlock` | `ServerCredentialStoreTests` / inspect production request attributes |
| S2-K2 | `Services/ServerCredentialStore.swift` | `try dataStore.deleteAllServerItems()` → omit call | `ServerCredentialStoreTests` / missing marker cleans orphan secrets |
| S2-T1 | `Services/ServerTransport.swift` | `sameOrigin(destination, origin)` → `true` | `ServerTransportTests` / redirect leaves origin refused |
| S2-T2 | `Services/ServerTransport.swift` | `if record.authMode == .basic` → `if false` | `ServerSourceTests` / Basic on every feed traversal |
| S2-T3 | `Services/ServerTransport.swift` | replace query `{key}` → leave query token unchanged | `ServerTransportTests` / Kavita cover request has substituted key |
| S2-C1 | `Models/ServerSource.swift` | `0..<id.count` → `1...id.count` | `ServerSourceTests` / exact zero-based pages |
| S2-C2 | `Models/ServerSource.swift` | `pageCount < 50` → `pageCount < 51` | `ServerSourceTests` / exact cap and no partial success |
| S2-C3 | `Models/ServerSource.swift` | `entry.adoptingStream(from: detail)` → `entry` | `ServerSourceTests` / default Suwayomi stream recovered |
| S2-C4 | `Models/ServerSource.swift` | `sourceId: self.id` → `sourceId: ""` | `ServerSourceTests` / all conversion paths stamp identity |
| S2-C5 | `Models/ServerSource.swift` | `uniqueBooks.append(book)` guarded by seen id → unconditional append | `ServerSourceTests` / duplicate-page book appears once |
| S2-O1 | `Models/ServerSource.swift` | `catalog.search != nil` → `true` | `ServerSourceTests` / no-search existential capability |
| S2-O2 | `Models/ServerOpenSearch.swift` | encoded query substitution → raw `query` | `ServerOpenSearchTests` / reserved characters cannot inject parameters |
| S2-R1 | `Services/SourceRegistry.swift` | `builtIn + servers + installed` → `builtIn + installed` | `SourceRegistryTests` / Extension changes keep servers |
| S2-R2 | `Services/SourceRegistry.swift` | known-server union → Extension known ids only | `SourceRegistryTests` / removal cannot route through active |
| S2-M1 | `Services/AppComposition.swift` | first `participatesInExternalMatching` → `participatesInUpdates` | `MetadataUpgradeQueueTests` / zero provider calls |
| S2-M2 | `Services/AppComposition.swift` | second `participatesInExternalMatching` → `participatesInUpdates` | `MetadataUpgradeQueueTests` / metadataEligibility independently tested |
| S2-A1 | `Models/ServerSource.swift` | discovery `.filter(admits)` → no filter | `ServerSourceTests` / switch off filters discovery only |
| S2-A2 | `Models/ServerContentPolicy.swift` | owner-selected adult field/value mapping → no adult rating | `ServerContentPolicyTests` / fill exact old/new **after owner answer** |
| S2-A3 | `Models/ServerSource.swift` | `admitsUnratedTitlesForDiscovery = true` → `false` | `ServerSourceTests` / unrated server remains visible; mixed Extension unchanged |

```sh
python3 -I scripts/mutate.py docs/superpowers/specs/komga-opds-slice2-mutations.json --check
python3 -I scripts/mutate.py docs/superpowers/specs/komga-opds-slice2-mutations.json --report mutations.md
```

Paste the table into the implementation PR. KILLED or documented equivalent is acceptable; SURVIVED is work remaining; ERROR is infrastructure/build failure requiring diagnosis and rerun. This planning PR has no manifest to run against nonexistent code.

## Owner questions

### Evidence for adult classification

The fixtures do **not** establish an age-to-content-rating mapping. Their captured versions are Komga 1.30.3, Kavita 0.9.1.4 and Suwayomi 2.4.2373 (each fixture README, 2026-12-09). Inspecting every recorded XML entry finds no `AgeRating`, `ageRating`, `isNsfw` or adult classification field. Concrete evidence:

- `kavita/library.xml`: `<category term="" label="Test" />`; `komga/search-result.xml`: `Paper Lanterns` has a subsection link but no category/rating. A genre is not an age certification.
- `suwayomi/library-series.xml`: `<category scheme="/api/opds/v1.2/library/genres" term="test" label="Test" />` and `Status: Unknown | Source: Local source (LOCALSOURCELANG) | Language: localsourcelang`. The recording used the Local source with **no installed extension**; it cannot prove how an nsfw extension is represented.
- Current `OPDSEntry.categories` keeps only label-or-term strings, losing scheme. Classification based on structured categories would need a deliberate value/parser extension and new fixtures, not string matching titles or descriptions.

Upstream evidence checked 2026-12-14 (current source snapshots are **not** new fixture captures):

- Komga stores numeric series age ratings and imports ComicInfo age labels; its [ComicRack AgeRating adapter](https://github.com/gotson/komga/blob/72fe1d6586a7e701a5d32400f6327f7831915013/komga/src/main/kotlin/org/gotson/komga/infrastructure/metadata/comicrack/dto/AgeRating.kt) maps Adults Only/R18+/X18+ to 18, M/Mature 17+ to 17, and unknown/pending to no number. The [OPDS v1 entry DTO](https://github.com/gotson/komga/blob/72fe1d6586a7e701a5d32400f6327f7831915013/komga/src/main/kotlin/org/gotson/komga/interfaces/api/opds/v1/dto/OpdsEntry.kt) has no structured age-rating member. A REST-supported rating does not prove the OPDS feed transmits it. See also [Komga metadata import](https://komga.org/docs/guides/scan-analysis-refresh/).
- Kavita has an explicit [AgeRating enum](https://github.com/Kareadita/Kavita/blob/85721e1a452e0a204876a5b2abe50d4bc1ae09b0/Kavita.Models/Entities/Enums/AgeRating.cs), including Unknown, RatingPending, Mature17Plus and AdultsOnly; its [OPDS series builder](https://github.com/Kareadita/Kavita/blob/85721e1a452e0a204876a5b2abe50d4bc1ae09b0/Kavita.Services/OpdsService.cs#L1038) emits genre categories. The recorded feed has no age field. Server-side account restrictions can limit what is served but do not supply a trustworthy per-title app rating for unclassified results.
- Suwayomi exposes a Source-level [isNsfw flag](https://github.com/Suwayomi/Suwayomi-Server/blob/4081b05f02456ec099c85127dfa5253e968d48a7/server/src/main/kotlin/suwayomi/tachidesk/manga/model/dataclass/SourceDataClass.kt), described as the Source's `@Nsfw` annotation. Its [OPDS entry builder](https://github.com/Suwayomi/Suwayomi-Server/blob/4081b05f02456ec099c85127dfa5253e968d48a7/server/src/main/kotlin/suwayomi/tachidesk/opds/impl/OpdsEntryBuilder.kt) emits genre categories; the flag is **Source-level evidence through another API**, not a per-title rating established by these recordings. Fetching it requires a native adapter and Source association; do not infer it from a source's display name.
- [ComicInfo 2.0](https://anansi-project.github.io/docs/comicinfo/schemas/v2.0) defines optional `AgeRating` defaulting to Unknown, with multiple age labels. ComicInfo lives inside books; OPDS does not guarantee its delivery and this slice does not download archives. Age suitability (possibly violence) does not directly mean MangaCarta's erotica/pornographic axis. A threshold is a product choice.

**1. Which server fields and values count as clearly adult for Komga, Kavita and Suwayomi?** Recommendation: approve explicit server-supplied adult evidence only, with the per-server proposal below; unrated titles remain visible as the owner already directed. Do not implement the mapping until approved. Options:

- **A — OPDS evidence only:** accept a structured, explicitly documented adult rating/category value, never arbitrary genre text, with all other titles unrated and visible. This keeps OPDS-first scope, but none of the current recordings proves such a field. It would filter no recorded title and cannot promise native age-rating support yet.
- **B — explicit native metadata, narrowly mapped (recommended):** Komga numeric `ageRating >= 18`; Kavita `AdultsOnly`, `R18Plus`, `X18Plus` (enum values 13, 12, 14 at the inspected revision); Suwayomi the associated Source `isNsfw == true`. These are proposed adult signals, not equivalent to proven pornography. Leave missing/unknown/pending and lower age values unrated and visible; do not treat genre tags as age ratings. Map an approved adult signal to `erotica` for the existing binary discovery gate without claiming a more specific sexual classification. This requires owner agreement that age-18 suitability and Source-level nsfw are sufficient signals, plus separate native adapter fixtures; no automatic threshold guess. The current plan must gain a bounded authenticated metadata-enrichment subtask before this option is executable.
- **C — ComicInfo/curated category mapping:** recognize exact ComicInfo `Adults Only 18+`, `R18+`, `X18+`, or explicit rating-scheme categories only when a server actually exposes them in a recorded feed/API. Preserve category scheme/term/value, use a small reviewed whitelist and leave all other values unrated/visible. This requires new fixtures/parser values and cannot justify fetching entire CBZ archives during discovery. Do not classify `M`, `Mature 17+`, generic `Adult` genre text, or translated descriptions without a separate owner ruling.

For option B, server-specific metadata stays on the reader's configured origin, never a public classifier. Capture original/public-domain titles explicitly marked with each proposed rating and unknown controls before adding code. Current fixture evidence cannot establish that native fields reach OPDS: a native DTO is not an OPDS contract. If the owner wants to retain strictly OPDS-only slice 2, choose A explicitly and record native enrichment as a later dependency rather than silently promising age-rating filtering.

**2. Should v1 recognize the recorded server navigation paths for Latest series and series detection, with one-level inspection for unknown generic OPDS entries?** Recommendation: yes; use path shapes rather than localized labels, recognize Komga Latest series and Kavita Recently Added, and reject folders/books as Listings. Do not recursively crawl a generic catalog; a server without a usable discovery feed gets no Home rail (and no search when OpenSearch is absent).

**3. Should v1 disable Suwayomi's `updateProgress=true` on page URLs, including prefetch requests?** Recommendation: yes, set it to false in the native adapter pending an explicit progress-sync design; prefetch must not silently mark unread pages on the server. The recorded `book-detail.xml` contains `/api/v1/manga/1/chapter/1/page/{pageNumber}?updateProgress=true&opds=true`, and the fixture README says its write effect was not tested. Upstream [OPDS configuration documentation](https://github.com/Suwayomi/Suwayomi-Server/wiki/Configuring-Suwayomi%E2%80%90Server#opds) says enabling page progress marks pages read when images download. This choice must be recorded in ADR-0029 before altering the recorded template on expansion.

**4. What should full-quality page loading do when a generic PSE template contains `{maxWidth}`?** Recommendation: use the server's documented original-size value only after a rated-free synthetic/live compatibility check records it; otherwise report that template unsupported at original quality. The design fixes data saver at 1600 but specifies no original-size substitution, and no recorded server uses `{maxWidth}`. Do not guess that 0 or an empty string means original.

**5. How should duplicate chapter numbers be made unique when a generated suffix collides with a real decimal chapter?** Recommendation: preserve the first occurrence of every explicit number, reserve those numbers before assigning suffixes, then choose the first unused decimal suffix for duplicate/fallback collisions in feed order. Test `[1, 1, 1.1]` without losing or renaming the real 1.1; this makes the design's `.1`, `.2` rule deterministic rather than risking overwritten read state.

**6. Where should the public-domain App Review demo server be hosted, and what cost is approved?** Recommendation: owner-provided hosting/account and budget, addressed before slice 4/App Store preparation; no provisioning or payment in slice 2. ADR-0029 A1 has already chosen a running demo server and the wording “OPDS servers such as Komga and Kavita”; neither Suwayomi naming nor server-versus-recording is being reopened.

Questions 1–5 block the corresponding implementation steps and must be answered before claiming slice 2 complete. Question 6 is a later launch dependency and does not block this backend slice. Do not substitute this plan's recommendations for recorded owner answers.

## Definition of done (slice 2)

- AC 5–8, 10–12 and 14–16 map to the exact named tests above and pass locally on `iPhone 17 Pro, OS=26.5`; parser/id regressions remain green. Full unit suite and required CI checks pass on Xcode 16.4 / Swift 6.0.
- Owner questions 1–5 have recorded decisions; chosen classification is tested on discovery and saved-title paths. No provisional adult exemption, title/genre guess, silent local-search fallback, or partial-success count remains.
- Transport tests cover actual production request construction and redirect callback behavior, not merely a policy stub; credential tests inspect actual Keychain adapter attributes. Runtime tests never require a real server.
- Mutation manifest passes `--check`; every mutation is KILLED or equivalent with a reason; no unresolved ERROR/SURVIVED. Proof table/report attached to implementation PR.
- Secrets absent from non-Keychain persistence and adapter values; remove/reinstall/error paths are tested. Extension synchronization cannot drop server Sources or known server ids, including after relaunch.
- Production registers no server, makes no server request and adds no UI/Info.plist/ImageCache behavior. Slice 3 still owes image authorization, ATS keys and the moved real-device ATS check; slices 4–5 still owe Settings, declared-age/search presentation and end-to-end UI proof.
- This planning PR delivers only this plan, not implementation or runtime verification. Never merge on behalf of the owner.
