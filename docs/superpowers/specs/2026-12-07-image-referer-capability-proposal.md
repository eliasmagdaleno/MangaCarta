# Image Referer capability — PROPOSAL, NOT APPROVED

2026-12-07. Design/research only, against app commit `f6790a9e472b4ec9b854ff7d549dfe2f07cd9007`.
No implementation, tests, native builds, simulator work, engine edits or publication were performed.
References below are a dated investigation, not replacement owners of project facts. Decisions
remain in ADR-0003 and the wire contract in the Host API design. Nothing here approves either.

## Recommendation and owner decisions

Add an optional **declaration-supplied, origin-only Referer for page images**, tentatively Host
API **1.6**. Keep `Page.headers` reserved. Send it only to an explicit list of exact asset origins;
keep image redirects refused. Initially exclude `openAssetOrigins` combinations and cover loads.
Carry the validated policy beside existing page URLs through every reader/cache entry point.
Partition opted-in cache entries by qualified Source identity and policy as well as image URL.

The owner needs to settle these three choices before implementation:

| Decision | Recommended option | Alternative and cost |
|---|---|---|
| Value and authority | One fixed HTTPS origin per Source, serialized with `/`; origin must already be in its exact `httpOrigins` or `browserOrigins`. No path, query, fragment, userinfo or dynamic values. | A fixed full URL can disclose declaration-embedded tokens/path data. Returned per-page metadata can disclose chapter/browsing context and requires a new result contract and page model. Neither has demonstrated need. |
| Destinations | Explicit nonempty exact HTTPS destinations, each covered by `assetOrigins`; no destination wildcard, no redirects, reject combination with `openAssetOrigins: true`. | Allow existing asset wildcards for rotating CDNs, or permit open assets with a separate exact Referer list. Both enlarge the initial policy matrix; neither is needed by the evidence currently recorded. Never interpret open origins as permission to send Referer everywhere. |
| Scope and reader choice | Pages only initially; disclose on install and on adding/changing the policy in an update; accept the Source with this capability or decline it. Separate cache identity is mandatory. | Include covers now only if the owner wants that scope: it requires explicit Source context through all cover surfaces and evidence that they need it. A per-reader toggle would add failure modes/settings beyond existing capability acknowledgement. |

The recommendations in this table are **unsettled contract/privacy/product choices**, not builder
discretion or coordinator approval. Exact type names, bounded parsing limits, deterministic key
encoding and test organization are implementation details once that contract is approved.

## Settled constraints and evidence

- ADR-0003 Amendment 2 owns declarative least authority, qualified Source identity and negotiation
  (`docs/adr/0003-extension-substrate.md:122`). `docs/glossary.md:187` distinguishes Source from
  Extension; a Listing's cover is defined at `docs/glossary.md:17`. This capability belongs to a
  configured Source, not an engine-wide interceptor or Work setting.
- Host API §2.5 explicitly reserves `Page.headers` and requires whole-result failure for invalid
  pages (`docs/superpowers/specs/2026-09-02-host-api-design.md:240`). §4.1 permits validated
  Referer/Origin on **engine HTTP**, not on images (`:303`); §7 owns additive negotiation (`:436`),
  §4.4 owns redaction (`:367`), and §10/10.2 own destination/transport policy (`:518`, `:565`).
- ADR-0003 Amendments 9/10 own image reporting and its acknowledgement, not Referer authority
  (`docs/adr/0003-extension-substrate.md:788`, `:842`). Amendment 13 owns open assets, redirects
  refused, cookieless loads and resource caps (`:910`). Amendment 14's language choice (`:951`)
  supplies no image-header authority. Keep cookieless transport, streaming **32 MiB** cap and
  predecode **100 megapixel** cap for all network images. Local/vector behavior stays intact.
- Queue/gates were checked in `origin/main:docs/superpowers/handoff/2026-12-06-coordinator-running.md`,
  lines 74–96 and 269–277: MangaKatana → this capability → MangaBox; transforms #445 Q2 remain
  owner-gated and outside this proposal. No arbitrary headers, cookies, authentication, image
  transforms, browser identity transfer or general request framework is proposed.

**MangaBox need, with limits.** Existing catalogue research describes four mirrors of one catalogue,
not four independent catalogues (`docs/research/2026-11-30-paperback-catalog.md:139`, `:209`). Its
recorded interceptor observation is `referer: <site>/` (`:182`), and the proposed first Source was
MangaKakalot (`:250`). That research explicitly had not downloaded images (`:273`). The later live
handoff entry above records MangaBat and SushiScans returning 403 without Referer, and owner
authorization to design this capability. It does **not** record a reproducible successful root-only
request, exact CDN list, cover requirement, or a check of every MangaBox mirror. Thus root-only is
an evidence-aligned recommendation, not a claim that all mirrors are verified compatible. No live
images or site scripts were fetched/executed in this investigation, and no extension code copied.
The next MangaBox slice must first preserve that missing evidence; if a root Referer fails, stop
and return the requirement instead of silently widening the capability.

Primary protocol reference consulted: [RFC 9110 §10.1.3](https://www.rfc-editor.org/rfc/rfc9110.html#section-10.1.3)
permits truncation to the referring origin and forbids userinfo/fragments;
[§17.9](https://www.rfc-editor.org/rfc/rfc9110.html#section-17.9) explains browsing-context/URI
disclosure. This supports minimizing the value; it establishes no MangaBox-specific requirement.
These are the only external documentation URLs fetched for this proposal.

## Actual production path and smallest proposed seam

| Stage | Evidence in this checkout | Proposed treatment |
|---|---|---|
| Declaration and version | `SourceDeclarationValidator.swift:250` selects the highest intersection before parsing `network`; `:442` rejects unknown network keys and gates reports/open assets. `NetworkPolicy` is in `SourceDeclaration.swift:122`; `HostAPISupport.v1` advertises 1.0–1.5 at `HostAPIVersion.swift:88`. All paths here are under `MangaCarta/Models/`. | Add one optional typed policy, absent means no Referer. Validate vocabulary/version/value/destinations and incompatible combinations before creating a declaration. Add 1.6 support only with the entire path complete. |
| Runtime and result schema | `MangaCarta/Services/ExtensionRuntime.swift:173` captures selected version and network policy per invocation. `MangaCarta/Models/ExtensionDomainSchemas.swift:157` has URL-only `ExtensionPage`; `:371` rejects nonempty headers and maps all items atomically; `:544` checks declared/open asset policy. | No per-image JS hook or page metadata. Preserve Page schema and whole-chapter validation. A declaration policy does not make raw headers valid under 1.6. No new executable host method is needed. |
| Adapter/source boundary | `ExtensionSource.swift:169` captures validated declaration/validator; `:346` maps page results to `[URL]`; `:357` checks lifecycle before invocation. `MangaSource.swift:59` returns URLs and `:92` already carries a separate reporting target, with nil default at `:133` (all under `MangaCarta/Models/`). | Add a separate optional, value-based page-image policy to `MangaSource`, nil by default; `ExtensionSource` derives it from its declaration and qualified id. Keep `[URL]`, no `URLRequest` or header dictionary on the Source protocol. |
| Reader model and preload | `MangaCarta/Models/ReaderPage.swift:3` distinguishes `.image(URL)` / `.pdf`; `ReaderViewModel.swift:74` captures reporting context/cache, `:163` commits pages then prefetches image URLs, and `:193` selects vector provider or URL adapter. | Capture the same immutable policy for rendered pages and prefetch alongside report target. `.image(URL)` and vector provider can stay as-is for a fixed per-Source policy. Change the prefetch seam as well as its production closure; URLs alone must not discard context. |
| Paged and webtoon | `MangaCarta/Views/ReaderView.swift:114` builds the VM with the graph cache; `:512` passes report target to `ZoomablePage`; `:576` passes it to `WebtoonPage`. Paged load/retry is `:779`/`:795`, vertical load/retry `:842`. | Pass policy through both branches and retry paths. Include full request identity in paged content identity and async task identity so an unchanged URL with a changed policy reloads correctly. Preserve page order/progress/strip measurement. |
| Shared view/cache entry | `MangaCarta/Views/Components/CachedAsyncImage.swift:29` receives URL/report target, reads `\.imageCache`, and keys its task only by URL (`:46`). `MangaCarta/Services/ImageCache.swift:220` peeks by URL, `:228` loads memory → file → disk → network, `:311`/`:319` prefetch by URL and memory-check first. | Give load, peek, rendered view and both prefetch variants one consistent optional policy/request identity. Resolve header eligibility centrally, not independently in each view. Keep graph injection (`AppComposition.swift:621`, `MangaCartaApp.swift:318`). |
| Network and redirects | `MangaCarta/Services/ImageCache.swift:174` builds a bare request, checks public connected peer/nonlocal response/exact URL/status; `:198` disables cookies/proxy/system cache; `:241` checks DNS first. `:272` uses capped `URLSessionDataFetcher`; its `:34` refuses redirects, `:112` caps accumulated bytes, `:131` rejects oversized declared lengths. Pixel inspection is `ImageCache.swift:279`. | Build the request with the sole approved Referer only after destination eligibility is established; retain all existing checks and limits on every retry. Recheck policy in the loader, not just declaration/adapter. Preserve refusal of every 3xx, including same-origin: no forwarding question is delegated to URLSession defaults. Do not reuse cookie-bearing engine HTTP for images. |
| Reports | `ImageCache.swift:247` selects covered report target; `:253` reports network retrieval before decode, `:259` handles attempts, `:291` builds report. `MangaCarta/Services/ImageLoadReporter.swift:73` uses a fresh jar and Content-Type only; `:94` fixes its five-field payload. | Keep existing reporting eligibility/timing and report target separate from Referer policy. No Referer in report headers/payload, no new endpoint or report on memory/disk hits. Prefetch remains a network retrieval when it misses. |

Filenames in compact cells are relative to the directory explicitly named in that cell; all line
numbers refer to the investigation commit above.

## Proposed contract details (subject to those owner decisions)

Illustrative vocabulary, not accepted API or a real site's origin list:

```json
"network": {
  "httpOrigins": ["https://site.example.test"],
  "assetOrigins": ["https://images.example.test"],
  "imageReferer": {
    "origin": "https://site.example.test",
    "destinations": ["https://images.example.test"]
  }
}
```

Validate strict object/keys/types, one canonical HTTPS origin under existing declaration rules (exact membership in the
Source's HTTP/browser origins), and a bounded nonempty distinct exact destination list covered
by its declared assets. Reuse `DeclaredOrigin` canonicalization and the existing asset matcher
for coverage (`SourceDeclarationValidator.swift:759`, `ExtensionDomainSchemas.swift:578`), with
strict raw control/whitespace checks before header construction. Reject full paths rather than
silently truncate them; only empty path or `/` is accepted. Serialize the canonical origin plus
`/` as the HTTP field value. This field causes no request to the referring origin; public-DNS and
connected-peer enforcement still apply to the actual image destination. Do not derive it from a chapter URL, engine HTTP headers, browser
history, cookies, Source configuration, query string or currently active browse Source.

Destination matching is exact scheme/host/effective port, with default 443 canonicalized;
subdomains and deeper names do not inherit permission. Unmatched permitted image URLs retain
ordinary no-Referer loading; this capability neither opens destinations nor changes page counts.
Reject `imageReferer` with `openAssetOrigins: true` at declaration validation, even if destinations
are separately listed. A future relaxation would require an explicit new decision. Reports may
coexist under their existing separate declared-origin checks. Header eligibility cannot come
from the report target. Local files/PDF references never acquire this policy or generate reports.

**Covers:** keep every cover load no-Referer. `MangaCoverCard.swift:24` uses plain
`CachedAsyncImage(url:)`; other cover consumers also need no change for the recommended scope.
Never globally map URL/hostname to an installed Source: two Sources can share a CDN, and persisted
Listings outlive their installation. If cover support is chosen instead, review all
`CachedAsyncImage`/image-cache cover consumers and thread Listing Source context explicitly;
do not attach mutable network authority to persisted `Manga.coverURL` or guess it from active Source.

**Local/vector:** `MangaCarta/Models/LocalSource.swift:63`/`:71` provides local URLs/references;
`ImageCache.swift:230` bypasses network for files. `ReaderViewModel.swift:195` preserves vector
selection and excludes PDFs from prefetch. Paged PDF canvas (`ReaderView.swift:813`) and vertical
PDF path (`:923`) remain outside the image-header path. Raster local imports remain header-free.

## Cache, compatibility and lifecycle

Current memory keys are NSURLs and disk keys SHA-256(URL) (`ImageCache.swift:125`, `:214`). A
header-only patch would mix different representations and let a cache hit hide missing header
wiring. For opted-in remote page loads, use a versioned deterministic identity containing image
URL, qualified Source id, canonical Referer and canonical sorted destination set. Apply it to
memory, disk, peek, prefetch skip and view task/content identity. Length-delimited or structured
encoding avoids concatenation collisions. Do not include report target, chapter id or language
unless they change the request; a different resulting URL already changes identity.

No opted-in read may fall back to a legacy URL-only entry, nor write into it. Unopted loads,
covers and files retain existing keys/behavior. Old entries can age out under the existing disk
cap; no eager cache purge, store migration or user-data deletion is needed. Changed policy gets
a new namespace; its removal returns to ordinary header-free loading. Any future in-flight
deduplication must use the same full identity, never just URL.

Recommend requiring declarations using this key to state `hostAPI.minimum >= 1.6`, and rejecting
the key when selected version is below 1.6. Older hosts already reject unknown declaration
network keys; they must not install and silently skip required Referer. Existing Sources without
the key retain behavior, including when negotiating 1.6; capped ranges still select their older
minor. Page results with nonempty headers still fail under every supported version. This is an
additive declaration capability, not repository format 2 or permission to reinterpret v1 headers.

Installed declarations persist raw and are revalidated at launch
(`MangaCarta/Services/RepositoryStore.swift:65`, `ExtensionInstaller.swift:250`). The new field needs
no separate preference/consent store: only an acknowledged declaration is committed. Downgrading
to a host lacking the capability refuses that Source at restore and retains records; it must not
strip the key. Registrar sync rebuilds adapters when declaration/script changes and omits inactive
Sources (`ExtensionSourceRegistrar.swift:43`, `:73`). Preserve qualified identity, Listings, pins,
history and language setting. Current active-invocation checks do not revoke previously returned
URLs or already displayed pages; this proposal adds no promise of immediate image cancellation
on disable/update. A new reader uses the newly registered policy; do not mutate an in-flight
reader's policy and key independently.

## Install/update acknowledgement and owning amendments

Existing seams are `AdultInstallAcknowledgement` (`ExtensionInstaller.swift:43`), install gate
(`:381`), update delta (`:454`), staged all-or-nothing bundle update (`:491`), copy
(`RepositorySettingsViewModel.swift:103`) and the sheet title/buttons (`SettingsView.swift:493`).
Recommended delta: ask before persistence on any install with the policy, on absent → present,
and on any normalized value/destination change. Reordering equivalent destinations asks nothing;
removal asks nothing. Asking again for even a narrower changed policy is a simple conservative
rule. Declining any bundled Source's change keeps **every** prior script/record/registration.
Do not copy reports' presence-only delta rule: it would silently allow Referer/destination changes.

Proposed copy for owner review: “This Source sends its website address as a Referer when loading
pages from its declared image hosts. Those hosts can tell which Source you are reading from.
No chapter address or cookies are added by this permission.” Name the actual canonical referring
origin and exact destination list in accessible sheet content; handle a general-content Source
without calling the feature image-load reports. “No chapter address” concerns the Referer value;
the ordinary image URL still reaches the image host. Reuse Install/Update/Cancel and existing adult
acknowledgement where applicable. A privacy-text/label review must consider this actual bounded
disclosure; do not assume Amendment 10 already approves or categorizes it.

After owner approval, an **ADR-0003 amendment** must own the approved authority/value, destinations,
cover scope, open-origin interaction, acknowledgement/update semantics and privacy trade-off.
Amend Host API §§1.2/2.5/7/10 with the exact declaration vocabulary, version/failure behavior and
the continuing reservation of Page.headers. Cross-link the approved design; update implementation
state only when shipped. Do not rewrite previous amendments as though they always authorized it.

## Ordered implementation and verification outline, after approval

1. Record the accepted amendment/contract, then add typed policy, strict declaration/version
   validation and raw persistence/restore coverage. Extend installer install/update/decline logic
   and accessible combined disclosure. No engine release is needed to exercise synthetic policy.
2. Expose policy through the Source adapter/default protocol seam; thread it into reader VM,
   both reader branches, `CachedAsyncImage`, retry/content/task identity and all prefetch APIs.
   Keep URL page results and vector/local paths intact. Prove production graph cache injection.
3. Centralize exact eligibility, request construction and cache identity in the image layer;
   retain guarded session, refusal of redirects, caps and reports. Use the existing
   `sessionFetcher` request seam (`ImageCache.swift:154`/`:175`) to inspect real URLRequests;
   URL-only raw fetch overrides cannot prove transmitted headers.
4. Under a later granted native lease, run focused declaration/schema/adapter, installer/settings,
   reader pipeline/view-model, transport/cache/reporting and local/vector regressions. Existing
   anchors include `SourceDeclarationValidatorTests`, `ExtensionDomainSchemaTests`,
   `ExtensionSourceTests`, `ExtensionInstallerTests`, `RepositorySettingsViewModelTests`,
   `ReaderPagePipelineTests.testPrefetchGetsOnlyImageURLs`, `ReaderViewModelTests`,
   `HostCapabilityTests`, `MangaCartaTests`, `LocalImageCacheTests` and `PDFPageCanvasTests`.
   Exercise uncached paged and webtoon loads/retries and preload through production wiring;
   assert header absence on covers/local/vector/report requests and unrelated Sources.
5. Mutation targets: bypass version gate; accept a path/query or undeclared destination; broaden
   exact matching to a subdomain; allow open-origin combination; drop context only from prefetch,
   paged or webtoon; reuse URL-only memory/disk/peek/task identity; follow a redirect; send cookies;
   bypass streamed byte/pixel checks; leak policy into reports; skip update-change acknowledgement;
   persist part of a declined bundle update. Require named behavioral assertion failures using
   `scripts/mutate.py --keep-logs`, not build errors or zero-test “passes,” per `CLAUDE.md`.
6. Only in the later authorized MangaBox slice, establish exact destination/root-value/cover
   requirements using permitted live checks, then build one Source declaration and evidence.
   If the bounded proposal is insufficient, return to the owner. Engine publication, native
   live checks and all merges remain separately gated; this research consumes no build lease.
