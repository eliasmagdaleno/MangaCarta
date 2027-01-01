# ADR-0003 — Extensions are JavaScript: JavaScriptCore for logic, WKWebView for fetching

- **Status:** Accepted in principle (2026-07-24); host API undesigned. **Amendment 1 below
  narrows "ship zero built-in aggregator sources": MangaDex stays built in as the resolution
  bridge, and extensions are additive.** **Amendment 6 (2026-09-22) reverses Amendments 1 and 5:
  the App Store build ships no built-in and no bundled Source.**
- **Related:** ADR-0001, ADR-0002, ADR-0004, ADR-0016, ADR-0022

## Context

The goal is user-installable sources, in the shape Paperback and Aidoku have — the app ships as
an empty reader and the user adds source extensions themselves. Distribution target is the **App
Store, plus TestFlight for other users**, which constrains the design more than the engineering
does.

iOS forbids shipping executable code downloaded after review: no dylibs, no JIT. The established
workaround, and the reason both comparable apps look the way they do, is an **interpreter plus a
defined host API** — interpreted content is not executable code for guideline purposes. Paperback
runs JavaScript; Aidoku runs WebAssembly.

The codebase is already most of the way here, by earlier design rather than by accident:

- `MangaSource` was deliberately written bridge-friendly — "every parameter is an `Int`/`String`
  and every return value is a value/Codable domain type … keeps the door open for a future
  dynamic-extension runtime (JS/WASM)" (`MangaSource.swift`).
- `WebViewService` already loads a page in a shared off-screen `WKWebView`, injects a JS script
  whose final expression is a `JSON.stringify(...)`, and decodes the result into Codable DTOs.
- **`WeebCentralSource` is effectively a hardcoded JavaScript extension already** — its
  per-page extraction scripts are co-located raw strings, explicitly noted as "the volatile part
  when the site redesigns."

## Decision

**Two substrates, one extension model.**

- **JavaScriptCore runs extension logic** — parsing, URL construction, mapping a site's shape
  onto `MangaSource`. It is a system framework, needs no WebView, and bridges cleanly to the
  `String`/`Int`-in, Codable-out contract `MangaSource` already has.
- **`WKWebView` performs fetches that require being a browser.** This is not an optimization:
  Cloudflare-protected sources can only be fetched by something with real cookies, a real TLS
  fingerprint, and a real DOM. `WebViewService` already holds `cf_clearance` in a persistent data
  store and surfaces interactive challenges.

An extension is therefore **one kind of thing** (a JS bundle) with **two fetch strategies**
available to it — plain HTTP, or via the WebView — chosen per request by the extension, not two
different extension formats.

WebAssembly is rejected: strongest sandboxing, but the worst authoring experience, and the
authoring cost is paid on every source written.

## Consequences

- **The host API is the real work, and it is a forever contract.** The functions exposed to
  extension code — `fetch`, `fetchViaWebView(url, script)`, `log`, `storage`, and the
  `MangaSource`-shaped entry points — cannot be broken once third-party extensions exist.
  Extension systems die of API churn far more often than of engine choice. **Undesigned; this
  ADR does not decide it.**
- **Ship zero built-in aggregator sources.** The app is an empty reader; the user adds extension
  repos. This follows from the distribution target: copyright complaints, not guideline 2.5.2,
  are the more common takedown vector for reader apps. It also means the **extension installer
  and repo format are day-one features**, not a later addition.
- `WeebCentralSource` becomes the migration proving-ground: porting it from a compiled Swift
  source to a JS extension validates the host API against a real, Cloudflare-protected site.
- A JS layer sits between the app and every source — new failure modes (script errors, bad
  extension output) that the typed Swift sources cannot currently produce.

## Sequencing

This ADR is **third** in the build order, deliberately. Per ADR-0001 and ADR-0002, Work/Listing
identity is buildable today against the two existing sources, and the extension system exists to
make that identity *pay off at scale*. Building extensions first, before Works exist, means every
new source multiplies duplicate entries with nothing to reconcile them.

## Amendment 1 — MangaDex stays built in (2026-08-31)

"Ship zero built-in aggregator sources" above is **narrowed**: the app ships with MangaDex
registered, and the empty-reader posture applies to every *other* source.

The reason is not convenience. ADR-0016 makes MangaDex the **resolution bridge** — it is the one
source whose entries carry `links.mal`, which is what lets the app know that a title here and a
title there are the same manga. For You, More Like This and MyAnimeList progress sync are all
built on top of that bridge. An install with no MangaDex is not an empty reader; it is a reader
with recommendations that silently return nothing and a MAL list that never moves, and the reader
has no way to know that installing one particular extension is what would fix it.

The original consequence was reasoned from a takedown argument — copyright complaints being the
likelier vector for reader apps than guideline 2.5.2. That argument still stands, and this
amendment does not weaken it: MangaDex is an API with public documentation and a required
attribution, which the app carries, and it is the source the app is already named around in its
own README.

So **extensions are additive**. The built-in set is the bridge and nothing more; everything a
reader adds, they add themselves. If the bridge is ever replaced — a metadata provider that does
not need a chapter source attached — this narrowing should be revisited rather than inherited.

This was decided during the fulfillment work and recorded only in a session handoff, which under
`CLAUDE.md`'s document-ownership rule is not a record at all: handoffs are archived, and archived
handoffs are explicitly never to be worked from. Phase 2's host API design will amend this ADR
again, and that amendment should assume MangaDex is present.

## Amendment 2 — the Host API is declarative, capability-based, and configuration-first (2026-09-02)

The substrate decision above stands. This amendment settles the architectural boundary that the
original ADR deliberately left undesigned. The versioned wire contract is specified in the
[Phase 2 Host API design](../superpowers/specs/2026-09-02-host-api-design.md); this amendment owns
the decisions and their reasons.

### Context

The first extension cannot define the architecture by accident. Paperback's catalog evidence shows
that most sources are instances of reusable site themes: 55 generic-theme sites and 23 bespoke
ones, with Madara alone accounting for 29 sites. A design in which every installed Source must be a
separate hand-written program would make configuration masquerade as code, multiply review and
update work, and prevent a theme fix from repairing every site that uses it.

The existing Swift seam also cannot simply be exported. It mixes discovery metadata, UI copy,
optional behavior inferred in several ways, Foundation values, source-specific pagination, and an
unbounded `throws` channel. `SourceContext` exposes no plain HTTP capability, while its WebView
capability accepts a Swift metatype and returns a decoded Swift value. Those are useful internal
seams, not a stable cross-runtime contract.

### Decision

**An Extension is an engine; a Source is a manifest-declared, configured instance of that engine.**
One installed bundle may declare many Sources and may apply one executable theme engine to many
configuration records. Source identity, display metadata, adult classification, supported
operations, language behavior, allowed origins, and presentation hints are declarative. The host
can therefore inspect, gate, and register a Source without executing untrusted code. Executable
entry points implement only the operations declared for that Source and receive its immutable
configuration as invocation context.

**The Host API is a versioned message boundary, not a projection of `MangaSource`.** Requests,
results, and failures cross as JSON-compatible values validated by the host. The host owns mapping
to Swift domain types, source-id stamping, input validation, URL policy, and user-facing error
copy. Optional behavior is declared, never discovered by calling code and waiting for an
unsupported error. Compatibility is negotiated from an Extension-declared Host API range; no
best-effort execution occurs when the ranges do not intersect.

**Host services are explicit capabilities with least authority.** Version 1 exposes plain HTTP,
browser extraction, bounded key/value storage, and redacted structured logging. Network access is
restricted to manifest-declared HTTPS origins. Browser identity and cookies are host-owned and
partitioned by Source plus origin; an Extension cannot set the browser user agent or access another
Source's browser state. Secrets and arbitrary filesystem access are not part of version 1.

**The host schedules and bounds all work.** Extensions may not create detached host operations.
Cancellation ends the invocation and invalidates later callbacks. HTTP concurrency, origin rate,
response size, browser occupancy, script time, and image prefetch width are host-enforced budgets;
manifest values are requests within host clamps, not authority. Exact numeric defaults are tuning
policy and require measurement, so they are not frozen into this ADR.

**Interactive browser work is foreground-only.** A background invocation that encounters a
challenge returns a distinct interaction-required outcome without presenting UI. A foreground
caller may retry and the host identifies the Source and origin before showing the browser. Decline,
timeout, cancellation, and background deferral remain distinct outcomes.

**Stable Source ids are repository-qualified and immutable.** The installer derives the installed
identity from repository identity plus the manifest's local Source id and rejects collisions.
Updates cannot rename that identity. Disablement or uninstall makes the Source unavailable without
rewriting Listings or pins; reinstalling the same qualified identity reconnects them. Replacement
by an unrelated repository is a different identity even if it uses the same local id.

**Adult classification is mandatory, declarative, and fail-closed.** A missing or invalid
classification prevents Source registration. Repository review may strengthen a declaration but
cannot weaken it; the host may also elevate a specific Listing when validated output marks it
adult. The trust and signing policy by which repositories earn review status belongs to the later
repository-format design and remains open until that evidence exists.

### Alternatives rejected

- **One program per Source.** Rejected because it duplicates generic-theme logic and makes one
  site configuration the unit of executable maintenance.
- **Export `MangaSource` directly.** Rejected because Swift defaults, metatypes, Foundation URLs,
  unconstrained errors, and source-specific paging do not form a stable language-neutral ABI.
- **Infer capabilities from exported functions or failures.** Rejected because the host must know
  what it may display and schedule before running extension code, and failure is not discovery.
- **Give extension code a general network/browser/filesystem object.** Rejected because origin,
  privacy, resource, and lifecycle policy would become unenforceable or depend on author
  cooperation.
- **Share one browser identity across Sources.** Rejected because cookies can carry authentication
  or tracking state and must not become an undeclared cross-extension communication channel.
- **Permit best-effort version mismatches.** Rejected because silent semantic drift is harder to
  diagnose and less safe than refusing an incompatible Extension with an actionable reason.
- **Trust `adult: false` as an optional author hint.** Rejected because that value controls source
  visibility and notification disclosure; absence cannot safely mean non-adult.

### Consequences

- Theme engines and their configurations can evolve independently: one engine fix can repair many
  Sources without inventing a new Host API operation.
- The runtime adapter will be deeper than a JavaScriptCore wrapper around `MangaSource`; it needs
  manifest validation, message validation, capability brokers, scheduling, and domain mapping.
- Existing compiled Sources remain internal adapters. MangaDex remains built in under Amendment 1;
  the WeebCentral port is the first conformance test for the external contract.
- Repository installation must establish repository identity, validate Source-id uniqueness, and
  define review/signing metadata. That work is deliberately sequenced after the Host API contract.
- Version 1 omits credentials and arbitrary cache files. Adding either later requires a new
  optional Host API capability rather than widening storage or network authority implicitly.

## Amendment 3 — per-Source browser state is a `WKWebsiteDataStore(forIdentifier:)`, and background invocations never present UI (2026-09-03)

Amendment 2 and the [Phase 2 Host API design](../superpowers/specs/2026-09-02-host-api-design.md)
both stand unchanged. This amendment closes **evidence gate 2** — the design's second deliberately
open gate, "the WebKit mechanism that provides both persistent clearance and strong per-Source
isolation on iOS 17.5" — and fills the one contract gap the prototype had to resolve to answer it.

### Context

Section 9 of the design requires two things that pull against each other. Cookies and website data
must be **partitioned by qualified Source id and origin**, so that two configured Sources on the
same site cannot read each other's state. And Cloudflare clearance must **survive relaunch**, or
the reader re-solves a challenge every time they open the app.

The shipped `WebViewService` sits on one side of that tension deliberately: one shared
`WKWebsiteDataStore.default()` plus a pinned User-Agent, chosen precisely so `cf_clearance` lives
across launches. That is real persistence bought with zero isolation. The design named the fallback
in advance — "separate nonpersistent stores plus explicit loss of cross-launch clearance, never a
shared global store" — because it could not say whether the deployment target offered anything
better.

It does.

### Decision

**Each Source gets its own persistent `WKWebsiteDataStore(forIdentifier:)`.** The fallback is not
taken, and the shared default store is rejected for Extension-backed Sources.

- The identifier is a **name-based (version 5) UUID over a fixed host namespace and the qualified
  Source id**. The same Source resolves to the same store on every launch with no mapping to
  persist and no migration to write, and distinct Sources cannot collide by accident. Version 5
  also forces a nonzero version nibble, which sidesteps `dataStoreForIdentifier:`'s documented
  "throws exception if identifier is 0". **The namespace is permanent**: changing it orphans every
  reader's clearance at once.
- **The store must be attached to a `WKWebView`.** A `WKWebsiteDataStore` held on its own, with no
  web view ever constructed against it, does not become durable — see the evidence below.
- **A freshly opened store's cookie jar must be warmed up before it is read.** Its on-disk cookies
  load asynchronously, and `getAllCookies` issued before that finishes returns an empty jar with no
  error. Any host code that decides "this Source has no clearance" from an immediate read is
  reading a race, not a fact.

**Section 4.2's `interaction` parameter has exactly two cases: `allowForeground` (the default the
design already shows) and `never`.** The design's signature named only the default while §9 and
acceptance criterion 8 both require a mode that presents nothing; the enum was missing from the
contract, and this is the slice with the evidence to settle it.

The two cases are an **author** request, not a statement about app state — an engine cannot know
whether the app is foregrounded, and §9 makes the no-UI rule a property of the invocation. So the
effective policy is the **intersection** of the author's request and the host's own invocation
context: a sheet may be presented only when the author passed `allowForeground` *and* the host is
running foreground. `never` exists for speculative or bulk work an author does not want
interrupting the reader even in the foreground. Every other combination returns
`interaction_required`, which stays distinct from `interaction_declined`,
`interaction_timed_out`, and `cancelled`.

### Evidence

Prototype: `MangaCartaTests/WebKitPartitioningSpikeTests.swift` (isolation, identity, and the
relaunch phases), `MangaCartaTests/BrowserInteractionSpikeTests.swift` (criterion 8), and
`scripts/webkit-partitioning-spike.sh`, which drives the relaunch experiment as three separate
`xcodebuild test` runs — three separate app processes.

Measured on **iOS 17.5 (21F79)**, the runtime the design's gate names, on an iPhone 15 Pro
simulator, built with Xcode 26.6 against a 17.5 deployment target; every result below was also
reproduced on iOS 26.5 (23F77).

What the API did:

- `dataStoreForIdentifier:`, `removeDataStoreForIdentifier:` and `fetchAllDataStoreIdentifiers:`
  are declared `API_AVAILABLE(ios(17.0))` in the WebKit headers — checked in the SDK rather than
  taken from a documentation summary — so they are available on the 17.5 deployment target.
- **Isolation holds.** A `cf_clearance` cookie written into Source A's store is invisible from
  Source B's, both by `getAllCookies` and by `fetchDataRecords`, for two Sources on one origin —
  within a launch and across one. The same two Sources on `.default()` see each other completely,
  which is what the shipped service does today and is recorded as its own test so the reason for
  changing it does not become folklore.
- **Persistence holds.** Clearance written under one launch is recovered under the next, and the
  neighbouring Source still sees nothing.
- **`WKWebsiteDataStore(forIdentifier:)` vends the identical live object** for an identifier
  already open in the process. A same-process "close and reopen" therefore reads the live session,
  not the disk, and would pass even for a store that persists nothing. This is why the durability
  proof is a two-launch script and not a unit test.
- **A store no `WKWebView` was ever built against does not persist its cookies.** Writing through
  `WKHTTPCookieStore` and holding the store alive for six seconds still lost the cookie at process
  exit; constructing a web view against the store — with or without a navigation — made it durable.
- **The first read of a freshly opened store's cookie jar loses the race.** Immediately after
  opening, `getAllCookies` returned an empty jar twice in a row and then returned the cookie on a
  third read three seconds later; a three-second wait before the first read returned it
  immediately, as did any prior `fetchDataRecords`. There is no error and no partial state — just
  an empty jar. This cost this spike an hour and a wrong preliminary conclusion, and it is exactly
  the shape of bug that would ship as "Cloudflare keeps re-challenging me".
- **A store is not on disk until it is first used, and the listing is eventually consistent
  with that.** Constructing `WKWebsiteDataStore(forIdentifier:)` creates the object eagerly and
  its directory lazily, so `fetchAllDataStoreIdentifiers` does not list a store that has only
  been constructed. On an idle machine the directory lands before the next call and the
  distinction is invisible — which is how a test asserting it passed alone and failed inside the
  full test bundle, reading `false` with two identifiers listed and then `true` with three
  250 ms later. Awaiting one operation on the store (the same warm-up above) closed it in three
  consecutive full-bundle runs, because that round-trip is what materialises the session. This is
  related to the web-view rule above but not the same: a use materialises the *store*, while
  durable *cookies* additionally needed a `WKWebView`.
- **A navigation is not affected.** A page load issued immediately after opening the store *did*
  carry the restored cookie (`document.cookie` saw it). So the race is confined to the inspection
  API. The practical rule for the runtime is therefore narrow: drive the browser and let WebKit
  apply cookies; never gate behavior on an immediate jar read.
- Two cheaper ways to deliver a `cf-mitigated: challenge` header to the navigation-response
  delegate do **not** work, recorded so nobody retries them: a `WKURLSchemeHandler` response
  arrives downgraded to a bare `NSURLResponse` with every header stripped, and
  `loadSimulatedRequest` does not run the response-policy step at all. The criterion 8 prototype
  therefore serves the header from a loopback socket.

Reconsiderable if a future iOS changes any of the above; `scripts/webkit-partitioning-spike.sh`
takes a `SPIKE_DESTINATION` override so the experiment can be re-run against a new runtime.

### Alternatives rejected

- **One shared `.default()` store** — today's behavior. Rejected: it is measurably zero isolation
  between Sources, and §9 forbids it outright.
- **The design's named fallback: separate nonpersistent stores.** Rejected because it is no longer
  necessary. It would have been honest, and worth stating what it would have cost the reader: every
  Cloudflare challenge re-solved on every launch, for every protected Source, forever. That is a
  real product cost, and not paying it is the point of running this spike in Wave 1.
- **Persisting a Source-id-to-UUID mapping** instead of deriving the UUID. Rejected: it adds a file
  that can be lost or corrupted, and losing it loses every reader's clearance — the derivation has
  the same failure mode only if the namespace constant changes, which is a code change under
  review.
- **An `interaction` case per app state** (`background`, `foreground`, …). Rejected: an Extension
  cannot know the app's state, and letting an author assert it would let a Source talk its way into
  a sheet during a background refresh. The host supplies the context; the author supplies only a
  ceiling.

### Consequences

- S5's `host.browser.extract` builds on a per-Source store, not on `WebViewService`'s shared one.
  Three host rules come with it: construct the `WKWebView` for a Source's store before relying on
  its state; never treat an immediate cookie-jar read as authoritative; and never conclude a Source
  has no store from `fetchAllDataStoreIdentifiers` before that store has been used — an installer
  or data-removal screen that enumerates stores at launch is reading a listing that has not caught
  up yet, and would show a reader nothing.
- **`WebViewService` is not changed by this amendment.** It keeps its shared store for the compiled
  `WeebCentralSource` until that Source is ported (criterion 12), at which point the shared store's
  last user goes away. Until then the app deliberately holds both mechanisms.
- Clearance is now per Source. Two configured Sources on one site each solve their own challenge,
  which is more challenges than today for that specific case — the price of the isolation §9
  requires, and far cheaper than the fallback's per-launch cost.
- An explicit reader data-removal action maps onto `removeDataStoreForIdentifier:` per Source,
  which is a cleaner story than pruning one shared jar by domain.
- The UA stays host-owned and pinned, per §9. Nothing here changes that.

## Amendment 4 — repository identity is installer-minted, attestation is the maintainer's, and a typed declaration is a validated one (2026-09-11)

Amendments 1–3 stand unchanged. This amendment makes the decisions Phase 4 cannot start without:
it closes the Host API design's **evidence gates 3 and 4**, decides issue **#161**, and places
signing. The wire shapes, validation rules and operation semantics that follow from these decisions
are specified in the
[repository format design](../superpowers/specs/2026-09-11-repository-format-design.md); this
amendment owns the decisions and their reasons and does not restate the bytes.

Two of the questions here were the user's, not the design's — whether a reader-installed adult
Source is reachable at all, and whether signing is in v1 — because both are product calls with
App Review consequences. The design was written with both branches so the answer would slot in;
the answers, both the recommended branch, are recorded under "The user's answers" below.

### Context

Phase 3 proved that a Source is one engine script plus a validated declaration, and nothing else:
`HTMLSelectorThemeEngine` serves three differently configured declarations with no site in the
engine. Phase 4 has to get those bytes from a URL a reader types into `SourceLifecycleRegistry`,
and the design's "Identity lifecycle" section had already fixed the hardest constraint before any
installer existed: a repository *move* keeps its identity, a repository *replacement* gets a new
one, and Listings, pins and storage key on that identity. A URL cannot tell those two apart.

The other constraint is not technical. This project has **no moderation capacity** — no review
team, no approval queue, no one to notice an under-classified Source and act. A design that assumes
one is a design that will not be implemented, and the design's "Adult classification" section
wrote the word "approved" without being able to say who approves.

### Decisions

**1. The package format is a static index and nothing more.** One JSON document at an HTTPS URL;
per bundle, one engine script and one or more inline declaration records; per script, a SHA-256
the index states. The reader installs Sources, the installer fetches bundles, the maintainer
versions bundles with an integer. Every field beyond "a script and its declarations" was added
against a reason a reader can check, and the format design lists what was considered and left out.
The index carries its own integer `format`, separate from the per-declaration `hostAPI` range: one
versions the document the installer reads, the other the contract an engine runs against, and
giving them different grammars is deliberate so they cannot be mistaken for each other.

**2. Gate 3 — repository identity is minted by the installer, not derived from anything.** A
version-4 UUID at first add, persisted locally, bound to the URL it was added from, shown to the
reader as that URL. The qualified Source id is that UUID joined to the declaration's `localId`. A
URL change is a reader-confirmed re-point of an existing identity; a fork served from a new URL is
a new identity unless the reader chooses the re-point gesture instead. **The reader's gesture is
the only thing that distinguishes a move from a replacement, and in format 1 it is sufficient**;
the format design's "Repository identity" section tabulates each gesture. This keeps `QualifiedSourceID` stable — which is what Listings, pins,
`host.storage` and the per-Source WebKit store (Amendment 3) all depend on — with no signing
infrastructure and no key to lose.

The migration to key-based identity is named, not implied: when a signed format exists, the key
becomes an **attribute bound to the UUID** on the first verified index, never a replacement for it.
Rotation is a statement signed by the previous key; an index under a key that is neither bound nor
provably rotated is a replacement unless the reader says otherwise. Nothing keyed by the UUID
migrates when a key is bound or rotated. What a key adds that the gesture cannot provide is
recognising a move *without* a redirect or a reader's assertion.

**3. Gate 4 — the maintainer attests, the reader trusts, the host enforces what it can, and the
reader is the only reviewer there is.** Classification is attested by the repository maintainer by
serving the declaration; there is no other party. The trust decision is the reader's, made once, by
adding the repository URL, and the app treats every repository identically — **no "approved"
status exists in v1**, because no authority exists to grant it. The design's per-Listing rule is
the mechanical enforcement: a Listing an engine labels adult is adult regardless of its Source's
class, which makes honest per-Listing labelling the thing a maintainer is actually attesting.

What happens to an under-classified Source: **the reader elevates it locally**, and the effective
class is the maximum of the declared class and that elevation. The design's "Adult classification"
section said such a Source "is disabled pending corrected metadata"; that sentence assumed an
approving authority that observes the violation and there is none, so this amendment refines it:
the enforcement is the reader's elevation rather than disablement, the Source sits behind the
adult gate from that moment, and no update lowers the effective class, because lowering required
re-review and there is no reviewer. A disabled Source would punish the reader who noticed; a gated
one serves both the reader who wants it hidden and the reader who wants it labelled. "Approved"
becomes meaningful only with signing, where it can mean "signed by a key this app pins" — a
curated first-party index — and that is where it waits.

**4. #161 — a `SourceDeclaration` exists only as the validator's output.** `reinstall` keeps its
typed parameter; what changes is that the type's memberwise initialiser becomes inaccessible
outside `SourceDeclarationValidator`, so "must already have passed validation" stops being prose
and becomes a fact the compiler enforces. The installer takes the index's raw JSON, validates every
declaration from those bytes under the qualified id it minted, and hands the registry the result;
there is no other way to obtain one. A stored declaration is therefore raw JSON re-validated at
every launch, which is also the right behaviour on its own: an app update that tightens the
validator or retires a Host API version refuses the Source at launch with a sentence, instead of
running it under rules it was never checked against. Making `reinstall` itself take raw JSON was
the other option
and is rejected: the registry would then need the qualified id and the host's supported versions to
validate, which are the installer's inputs, and it would be parsing a document it does not own. The
type-level fix closes the same gap at the point where the value is born. The one test that
hand-builds a `SourceDeclaration` today moves to a JSON fixture. **#161 closes against this
amendment.**

**5. Signing is placed, whichever way the product answer goes.** A signed format changes exactly
three things: an index must verify under a key bound to the repository's UUID before it is parsed,
the script digest becomes something a signature vouches for rather than a maintainer's bare claim,
and automatic update application becomes defensible. An unsigned format asks the reader to trust
HTTPS, the host operator, the maintainer, and the domain staying in the maintainer's hands; what
bounds misplaced trust is the Host API's sandbox — declared origins, bounded storage, no
credentials — and the decision that **updates are offered, never applied automatically**, so a
hijacked domain reaches only a reader who taps Update. Signing protects updates, not first
install: with no curated key list, the first install is trust-on-first-use either way. Because
identity is minted rather than key-derived (decision 2), deferring costs no migration later: a key
binds to an identity that already exists. **Deferred to format 2 — the user's answer, recorded
below.**

**6. Retention is indefinite and bounded by quota, not by time; the quota number is not chosen
here.** Ordinary uninstall and repository removal retain the Source record, its storage, its WebKit
store, and every Listing and pin, until the reader's explicit erase. A time-based sweeper would need
a policy nobody has evidence for. The storage quota stays the provisional tunable already marked as
the open gate in code; the format design states the measurement that settles it and the decision
rule applied to that measurement, so that the number lands from the corpus rather than from feel.

**7. Updates are reader-confirmed and bundle-atomic; index refresh is foreground-only.** The
bundle is the unit because its Sources share one script and a Source must never run a script it
was not validated alongside. Refresh does not join the library's background pipeline, which polls
for chapters; polling for engines is a separate decision. An installed Source its repository stops
listing stays installed — the identity lifecycle already forbids deleting the reader's references on
absence, and a dropped listing cannot be told from a temporary one.

### The user's answers (2026-09-11)

- **Installed adult Sources: accepted, behind the existing gate.** The recommended option. A
  `mixed` or `adultOnly` declaration installs under the default-off "Show adult sources" gate that
  ADR-0022 deliberately retained, with a one-time acknowledgement at install. ADR-0022 Amendment 1
  records the decision and its App Review reasoning; the format design's "Adult Sources" section
  has the mechanics.
- **Signing: deferred to format 2.** The recommended option. Format 1 is unsigned; the script
  digest and the reserved key-binding slot are the seams format 2 uses; updates stay
  reader-confirmed until then. Decision 5 above is the reasoning.

### Alternatives rejected

- **Identity is the URL.** Rejected because the design already requires a move and a replacement
  to differ, and a URL cannot express the difference.
- **Identity is a maintainer-chosen id in the index.** Rejected because two maintainers can choose
  the same string, a fork inherits it, and the app cannot tell the fork from the original — the
  same reason `localId` alone is not identity.
- **Key-derived identity in v1.** Rejected because it makes signing a prerequisite for installing
  anything, puts a key-rotation format on the critical path of a phase that has none of the
  evidence to design one well, and turns a lost key into lost Listings. Minting first and binding
  a key later gets the same end state with nothing migrating.
- **An "approved repository" list, or any host-side review status.** Rejected because nobody can
  grant it. Naming it would make the design read as moderated when it is not.
- **Host-detected under-classification that disables the Source.** Rejected on the evidence of
  the first port: WeebCentral declares `none` and maps its adult tag to `erotica` per Listing,
  which is the intended use of per-Listing elevation, not a violation. One adult Listing from a
  `none` Source is normal; a machine cannot tell "occasionally labels adult" from "is an adult site
  with unlabelled Listings", and the second is the only real under-classification.
- **`reinstall` takes raw JSON.** Rejected for the reason in decision 4.
- **Automatic updates in an unsigned format.** Rejected because it removes the one point at which
  a reader stands between a hijacked domain and their device.
- **Semver for bundles.** Rejected because the installer asks one question of a version — "is it
  greater" — and a grammar with no consumer rots.
- **A time-bounded retention sweeper.** Rejected because no evidence supports any particular
  duration and the retained state per Source is quota-bounded already.

### Consequences

- S2 parses and validates the index and takes `SourceDeclaration`'s initialiser private to the
  validator; `ExtensionRuntimeTests` moves its hand-built declaration to a JSON fixture; a
  structural test in the style of `ManifestValidationCodeFreeTests` guards that no other file
  constructs one.
- S3 mints identity, persists the three records the format design names, wraps the registry's
  transitions, and re-validates stored declarations at launch. Phase 4 acceptance criterion 4 as
  worded — two repositories colliding on a qualified id — is unreachable by construction, since
  distinct UUIDs cannot collide; the test it implies is the within-index duplicate-`localId`
  rejection naming both occurrences, alongside criterion 3's proof that two repositories serving
  the same `localId` yield distinct qualified ids.
- S5's repositories screen carries the gestures this amendment makes load-bearing: "Add", "Change
  repository URL", "Remove", "Erase data", "Treat as adult", and a confirmed re-point on redirect.
  Each is an identity decision or a trust decision the reader is making, and the copy should say so.
- The Host API design's "Adult classification" sentence "the Source is disabled pending corrected
  metadata" is now read with decision 3: the enforcement is reader elevation and gating, not
  disablement. The design is not edited; this amendment is the record.
- Nothing about the Host API contract changes. Every gate closed here was an installer question.

## Amendment 5 — WeebCentral ships as a bundled package, and the compiled Source goes (2026-09-21)

Amendments 1–4 stand. Phase 4 S6 (#192) proved the WeebCentral declaration installed from a
package runs identically to the compiled `WeebCentralSource` against the port fixtures, and left
the compiled Source in `builtInSources()` because *whether the app stops using it* is a product
decision, not a slice's. This amendment records that decision, made by the user on 2026-09-21
from the two options put to them in prose.

### Context

The compiled Source's id is the bare `"weebcentral"`. An installed Source's id is
`<repository-uuid>:weebcentral` (format design §5.2), and the two id spaces cannot collide by
design. So the cutover is not a swap of implementations behind one id; it changes WeebCentral's
identity, and every Listing, history entry and pin stamped `"weebcentral"` — including the seeded
simulator fixture's `works.json` — has to follow it or be orphaned.

That forces the fork. ADR-0022 says the public release ships MangaDex and WeebCentral; ADR-0003
Amendment 4 and ADR-0022 Amendment 2 say the build ships **no default repository**, and A2's App
Review reasoning leans on it ("shipping a default repository would change this"). Either WeebCentral
stops shipping, or a package ships in a way that does not become the repository A2 was guarding
against.

### Decision

**WeebCentral ships as a bundled package: the format-1 index, the engine script and the
declaration are resources in the app bundle, installed through the ordinary installer at first
launch under a fixed, app-owned repository UUID. The compiled `WeebCentralSource` is deleted, and
`builtInSources()` is MangaDex alone (Amendment 1).**

The parts, each with its reason:

1. **The same installer, the same records.** The bundled repository is a `RepositoryStore` record
   like any other and its Source is an `ExtensionSource` like any other; there is no second code
   path for "the one we ship". What differs is only the transport, which reads the bundle instead
   of the network, and the identity, which is constant instead of minted. The format design's
   "Bundled repositories" section owns the shape.
2. **A fixed UUID, chosen once by the developer.** Amendment 4 mints identity at first add
   because a URL cannot be trusted to name a repository; a bundle resource has no such problem, and
   a *constant* identity is what makes the id migration deterministic — the same qualified id on
   every device, every install, every test — and what lets the fixture be re-seeded once rather
   than per device. This is the one exception to "the installer mints", and it is an exception
   the reader cannot reach: no gesture creates or re-points a bundled repository.
3. **Updates arrive with app updates only.** The bundled index is versioned like any bundle
   (integer `version`); at launch the installer compares it to the installed record and offers
   the update by the ordinary reader-confirmed path (Amendment 4, decision 7). No network fetch,
   no URL, nothing to hijack. It is not a channel for shipping engine changes between releases,
   and it must not become one, because that is exactly the "software offered in your app" that
   ADR-0022 A2's defence rests on not existing.
4. **It stays a Source the reader controls.** Disable, uninstall and erase work as for any
   installed Source (format design §6.5, §6.8). What the reader cannot do is *remove the bundled
   repository* or *change its URL* — there is no URL, and the app re-offers the Source on the
   repositories screen after an uninstall, the way any repository re-offers a Source it still
   lists. An uninstalled bundled WeebCentral is not reinstalled behind the reader's back at the
   next launch; first-launch install happens once, keyed on the absence of any record for the
   fixed id.
5. **A one-time, deterministic identity migration.** On the first launch after the cutover,
   every persisted reference to source id `"weebcentral"` — Listings, history entries, pins,
   update state, source preferences — is rewritten to the fixed qualified id, before the
   installed Source registers. It runs once, is idempotent, and the seeded simulator fixture is
   re-seeded so the new id is what tests find. The cutover PR lists each store it touches.

### What this means for ADR-0022 Amendment 2

A2 says: "the build ships no default repository, no source list and no index … Shipping a default
repository would change this; that decision, if it is ever made, reopens this amendment." **This is
not that decision.** A2's sentence is about a *network* repository — an index the app fetches and
whose Sources it offers, which is what "software offered in your app" (guideline 4.7) reaches. A
package embedded in the binary is app content under 2.5.2's ordinary rules, exactly as the compiled
Source was, and Review sees what it sees today: a `none`-class source, no repository to add, no
index reachable from outside the bundle. ADR-0022 Amendment 3 records the clarification on that
ADR's side so the two cannot drift.

### Alternatives rejected

- **Ship nothing; the reader installs WeebCentral from a repository they add.** Cleanest against
  the no-default-repository rule and nothing to migrate to. Rejected because it reverses
  ADR-0022's "the public release ships MangaDex and WeebCentral" for no product reason — a
  first-launch reader with MangaDex only is the reader Amendment 1 argued against creating — and
  because a network repository *somewhere* would then have to exist for WeebCentral to be
  installable at all, which is the thing A2 does not want the app pointing at.
- **Keep the compiled Source as a fallback beside the package.** Rejected: two copies of one
  Source is the divergence the S6 brief named ("keeping both *silently* is how two copies of one
  fact diverge"), and the port fixture is already the Swift constant verbatim plus a marker.
- **Keep the bare `"weebcentral"` id for the bundled Source.** Rejected: it would make the bundled
  repository's Sources the one place a qualified id is not `<uuid>:<localId>`, which every store,
  the registrar and the id-space non-collision argument in §5.2 depend on. A migration once is
  cheaper than an exception forever.
- **A bundled repository that also polls a network URL for updates.** Rejected by part 3.

### Consequences

- The cutover PR deletes `WeebCentralSource.swift`, the compiled entry in `builtInSources()`, and
  the compiled side of `WeebCentralPortTests` / `ExtensionPortHarness`; the fixture engine in
  `MangaCartaTests/__Fixtures__/weebcentral/` (or the bundled package itself) becomes the only
  copy of the script. `HTMLSelectorThemeEngine.bundleScript` as a Swift constant goes with it, or
  becomes a resource read — whichever, there is one copy.
- `ExtensionSourceRegistrar` restores the bundled Source like any other; nothing in the app graph
  knows which repository is bundled except the repositories screen (no Remove / Change URL) and the
  first-launch installer.
- The glossary gains **Bundled package**; the format design gains "Bundled repositories".
- ADR-0022's "the public release ships MangaDex and WeebCentral" stays true; how WeebCentral
  ships changed, not whether.
- The evidence-gate-1 corpus is unchanged: the installed Source is the one S6 measured.

## Amendment 6 — the App Store build ships no built-in and no bundled Source (2026-09-22)

Amendments 2–4 stand. **Amendment 1 (MangaDex stays built in) and Amendment 5 (WeebCentral ships as
a bundled package) are reversed.** This records a decision the owner made on 2026-09-22; it was
first noted in #186, where it also withdrew that issue's follow-up about auto-applying bundled
updates.

### Context

Amendment 5 kept WeebCentral in the binary on the argument that a package embedded in the app is
ordinary app content under guideline 2.5.2, and Amendment 1 kept MangaDex compiled in as the
resolution bridge. Both arguments were about *how code ships*. Neither faced the question that
decides App Review and takedown exposure for a reader app: **whose content the shipped app
displays, and on whose permission.** Re-reading the guidelines on that question is what changed
the answer. None of what follows is legal advice; it is the owner's reading of public documents
and precedent, recorded so the reasoning can be checked.

**Facts (from the cited sources):**

- **App Review Guidelines** (<https://developer.apple.com/app-store/review/guidelines/>):
  - 5.2.1 — an app must not use protected third-party material without permission.
  - 5.2.2 — an app that displays content from a third-party service must be specifically
    permitted to do so under that service's terms, and must provide the authorization on request.
  - 5.2.3 — an app must not facilitate illegal file sharing.
  - 2.5.2 — an app must not download code that changes its features or functionality; 4.7 allows
    HTML5/JavaScript plug-ins, but "you are responsible for all such software offered in your app".
- **Precedent.** None of the comparable readers ships a Source. Aidoku is not on the App Store and
  its FAQ says it "does not host any content" (<https://aidoku.app/help/faq/>). Suwatte is
  TestFlight-only. Paperback is on the App Store, listed as "An Ad-Free Komga client for iOS"
  (<https://apps.apple.com/us/app/paperback-comic-manga-reader/id1626613373>) — positioned
  around a self-hosted server, not a content site.
- **Kakao Entertainment v. Tachiyomi (January 2024).** After the extensions were removed, Kakao
  still pursued the app itself, and development stopped
  (<https://en.wikipedia.org/wiki/Tachiyomi>). Keiyoushi, a successor extension repository, has
  had extensions removed by DMCA notice
  (<https://github.com/keiyoushi/extensions-source/issues/14260>).
- **MangaDex's Acceptable Usage Policy** (<https://api.mangadex.org/docs/>) allows third-party
  apps, provided they credit MangaDex and the scanlation groups, honour removals, and run no ads or
  paid services. That permission is MangaDex's to give for its service; it is **not** the
  copyright holders' permission for the chapters, so 5.2.1 exposure remains for a build that ships
  a MangaDex Source.

**Inferences (the owner's, labelled as such):**

- A built-in or bundled Source makes the binary itself the thing that displays third-party
  content, which puts 5.2.1 and 5.2.2 on the app rather than on what a reader chooses to install.
  An empty app moves that choice to the reader.
- Emptiness lowers risk; it does not remove it. Tachiyomi shows that a rights holder can pursue the
  app after its extensions are gone.
- An empty reader with no evident legitimate use is weak at review. That is why decision 3 gives
  the app a first-run purpose of its own.

### Decision

1. **MangaCarta ships to the App Store with no bundled and no built-in content Source.** The
   compiled MangaDex Source is removed from `builtInSources()`, and the bundled WeebCentral
   package (Amendment 5) is withdrawn. Every Source, MangaDex and WeebCentral included, is
   installed by the reader from a repository they add by URL, through the ordinary installer
   (Amendment 4).
2. **The app ships with no default, suggested or linked repository URL.** The first-party
   WeebCentral and MangaDex engines are published in a separate public repository under a separate
   GitHub account or organisation, linked neither from the app nor from its App Store listing.
   This keeps ADR-0022 Amendment 2's "no default repository" premise true without the exception
   ADR-0022 Amendment 3 carved for a bundle.
3. **The app gains a first-run purpose: importing the reader's own local files** (CBZ/ZIP/PDF)
   through the Files app. It is specified separately — local import spec (forthcoming).
4. **Accepted consequence: features that depend on MAL ids work only when an installed Source
   publishes external ids.** More Like This, the MAL/AniList metadata upgrade bridge, and the
   parts of For You that resolve through MAL ids return nothing on an install with no such Source.
   The extension contract gains an **external-ids field** (e.g. `malId`) on returned manga, so a
   MangaDex engine can supply what the compiled Source's `links.mal` supplied. This is the
   situation Amendment 1 argued against creating; it is now accepted, not avoided.
5. **#186's follow-up (bundled packages auto-apply their updates) is withdrawn as moot.** With no
   bundled package there is nothing to auto-apply.

Constraints the release must keep, because each one undoes part of the above if broken:

- No copyrighted manga in screenshots or marketing.
- No site names (MangaDex, WeebCentral or any other) in App Store metadata.
- No "free manga" wording anywhere.
- First-run copy along the lines of "MangaCarta does not provide or host content."

### Alternatives rejected

- **Keep Amendment 5's bundled WeebCentral.** Rejected: the 2.5.2 argument it rested on was sound
  but beside the point; a bundle is still content the binary displays, which is the 5.2 question.
- **Keep MangaDex built in (Amendment 1) and drop only WeebCentral.** Rejected: MangaDex's API
  permission is not the rights holders' permission (5.2.1), and a MangaDex-branded default is
  exactly what App Review would test against 5.2.2.
- **Ship empty but suggest or link the first-party repository.** Rejected by decision 2: a link
  from the app or its listing makes the repository the app's offering in 4.7's sense.

### Consequences

- Code follows in separate PRs: remove the compiled MangaDex Source from `builtInSources()`;
  remove the bundled WeebCentral package, `ExtensionComposition.installBundledSources()` and the
  `bundled.invalid` transport route. What happens to already-installed bundled records and to
  `WeebCentralIdentityMigration` on devices that ran Amendment 5 is the removal PR's to specify.
- A fresh install has no Source. Browse, search, Home feeds and recommendations must present an
  empty state that points at local import and at adding a repository, not an error.
- The extension contract (Host API design) gains the external-ids field; the MangaDex engine in
  the first-party repository must populate it for the bridge features to work.
- The format design's "Bundled repositories" section and the glossary's **Bundled package** are
  marked withdrawn, not deleted.
- ADR-0022's "the public release ships MangaDex and WeebCentral" and its Amendment 3 no longer
  describe the release, and ADR-0016's bridge is no longer guaranteed present; those ADRs are
  amended on their own side.

## Amendment 7 — reconnect persisted Source data by reader choice (2026-09-25)

Amendment 6 removes the two remote Sources that earlier builds supplied. Their persisted Listing
identities cannot be replaced at launch: a repository added by the reader receives a new UUID,
and two repositories may offer the same local Source id. Guessing from the local id would let an
unrelated repository inherit a reader's library, history, and source choices.

When a reader installs a matching Source, MangaCarta offers to reconnect the older data to that
specific installed Source. The reader may decline. The binding is saved and applied on the next
launch, before persisted stores load. Bare `mangadex` (including older library and history entries
without a `sourceId`) and the fixed bundled WeebCentral qualified id are the two legacy identities.
Only Source identities change; Work IDs, manga IDs, progress, and numerical JSON values survive.
An absent or uninstalled replacement leaves the data dormant. A collision between old and new
Listing keys stops migration for explicit resolution rather than choosing which record wins.
Retries are idempotent. A binding is spent once it applies, or once it collides, so data the
compiled or bundled Source records afterwards is offered again rather than moved silently.
Removing the compiled and bundled Sources follows after this path is verified; the migration
does not itself erase either Source or any reader data.

## Amendment 8 — the host owns rate limits, and a 429 pauses a Source's origin (2026-09-28)

The Host API design (§4.1, §6) keeps retries away from the engine: "the host does not
automatically retry", and `retryAfterSeconds` "is only advisory and the host scheduler remains
authoritative". Two changes build that scheduler. Neither was recorded here when it shipped, so
this amendment records both.

**Spacing (#242).** Every host HTTP request reserves a slot from a limiter keyed by
**Source and origin**, so two Sources never share a budget and one Source's calls to two sites
never block each other. The default spacing is 0.2 s per origin. A host-owned path rule can add a
second, stricter budget. The only one today is MangaDex `/at-home/server` at 40 requests per
minute, MangaDex's published limit for that endpoint. The rules are host constants, not
declaration fields. A Source cannot loosen them.

**Pause on 429 (#271).** Spacing alone learns nothing from a 429, and background refresh and
matching would keep sending into the limit. So a 429 now **pauses every budget that Source has
for that origin** until the server's retry time. Every caller waits, not only the one that saw
the 429. The rules:

- **Only a 429 acts.** MangaDex sends `X-RateLimit-Retry-After` on every response as the end of
  the current window, so acting on the header alone would stall healthy traffic.
- **Header order:** RFC 9110 `Retry-After` first, then `X-RateLimit-Retry-After`. A 429 with
  neither keeps ordinary spacing. There is no default pause, because a guessed value is still a
  guess.
- **Site-neutral parsing.** A bare number above 10⁹ is a Unix instant; a smaller one is seconds.
  No plausible delay is 31 years, and every Unix time since 2001 is above the line, so no host
  code names MangaDex. An HTTP date is an instant. Negative and non-finite values are ignored.
- **Capped at 5 minutes,** so a malformed or hostile header cannot lock a Source out.
- **No burst at the end.** A request already waiting when the pause begins takes a new, spaced
  slot after it, so the queue drains at the normal rate.

This refines the no-automatic-retry rule; it does not break it. The host still never re-sends a
request. It only delays the next one, which is the scheduling the design already assigned to it.

## Amendment 9 — a Source may ask the host to report its image loads (2026-09-28)

MangaDex asks every client to report each page image fetched from a MangaDex@Home node: a `POST`
to `https://api.mangadex.network/report` carrying the image `url`, `success`, `cached` (the
response's `X-Cache` starts with `HIT`), `bytes`, and `duration` in milliseconds. Its rule is
"for each image you retrieve (successfully or not) from a base url that doesn't contain
`mangadex.org`". The operator uses the reports to track node health.

The engine cannot do this, because the engine never loads images. It returns page URLs, and the
host downloads them. The host cannot do it by knowing about MangaDex either (Amendment 6: the
app ships no Source, and the host names no site). So **a Source's declaration may opt in to image-load
reports, and the host sends them.**

**The declaration names what is reported, and nothing else is.** A new optional
`network.imageLoadReports` has two fields. `endpoint` is the report URL. `origins` is a list of
image-origin patterns in the same syntax as `assetOrigins`. The host reports only a load whose
origin matches one of those patterns. An absent key means no reports. An exclusion rule ("report
everything except `mangadex.org`") was rejected. It reports by default whatever origin nobody
thought of, and this ADR's rule is that silence is never permission. For MangaDex, `origins` is
`["https://*.mangadex.network"]`. The `uploads.mangadex.org` fallback that `/at-home/server`
sometimes returns is then correctly left out.

**The validator keeps the feature from adding a new party or a new reach:**

- `endpoint` must be HTTPS, and its origin must be one of the Source's `httpOrigins`. The report
  goes only to an operator the Source already talks to.
- Every `origins` pattern must also be covered by `assetOrigins`. A Source can ask for reports
  only on images it is already allowed to load.
- The key requires **Host API 1.3**. An older app rejects the declaration instead of silently
  skipping the reports.

**The host fixes the payload. Engine code never builds it.** It is exactly MangaDex's five
fields. A per-image JavaScript hook was rejected. It would start a `JSContext` for every page, a
cost the reader pays on every turn, and it would serve a flexibility no second site has asked for.
If one does, a new payload version is an amendment, not a patch.

**Behaviour:**

- **Only network retrievals are reported.** A page served from the app's memory or disk cache
  downloaded nothing and is not reported. A download the host never attempted, because the
  destination policy refused the URL, is not reported either. A download that was attempted and
  failed is reported with `success: false`, as MangaDex asks.
- **Reports never slow reading.** Each one is fire-and-forget. It never delays showing a page or
  the next fetch. It is never retried, and a failed report is dropped. Reports go through the
  host HTTP client, so the report origin's per-Source rate limit and 429 pause (Amendment 8)
  apply to them.
- **Prefetched pages count.** A prefetch is a retrieval.
- **The reader has no switch.** A report tells the image operator how its own delivery went,
  and that operator already served the image. The App Store privacy label and the in-app
  privacy text must still describe it as data sent off the device.

**Consequence.** The image loader has to know which Source a page came from, and today it
loads by URL alone. That wiring, and carrying the `X-Cache` header and timing out of the fetch,
belong to the design, not this decision.

## Amendment 10 — reports are disclosed at install and update, and declared on the label (2026-09-28)

Amendment 9 requires the privacy label and the in-app privacy text to describe image-load reports
as data sent off the device. It did not say where the in-app text goes, and the app has no privacy
screen. The owner settled both questions.

**The label declares the reports.** Apple counts data sent to the developer or to its third-party
partners. A Source's operator is neither, because the reader chose to add that Source. They are
declared anyway, because that is the conservative choice: Diagnostics › Performance Data, not
linked to the user, not used for tracking, purpose App Functionality. The image URL names the
chapter, which makes it Usage Data › Product Interaction. The manifest already declares that type,
as linked, for MyAnimeList sync, and the stricter entry covers it.

**The in-app text is the install acknowledgement sheet, and it is shown on update too.** Before
this, the sheet appeared only for `mixed` and `adultOnly` installs (ADR-0022 Amendment 2). It now
also appears in two more cases:

- **An install whose declaration has `network.imageLoadReports`.** For a general-content Source,
  the sheet names the reports and asks no age question.
- **An update that adds `imageLoadReports`** to a Source whose installed declaration has none.
  This case is required, not optional. MangaDex will gain reports through an update to a Source
  readers already have, so an install-only disclosure would never reach them.

The sheet asks before anything is persisted, as the age acknowledgement already did. Declining an
install adds nothing. Declining an update leaves the installed version, its script and its records
exactly as they were. An update where the old and new declarations both have reports, or neither
does, does not ask. Updates run only when the reader taps Update, so a reader is always present to
answer.

**Still no switch.** The acknowledgement is the only choice the reader makes: taking the Source
with its reports, or not taking it. Amendment 9's reasoning for having no per-reader toggle still
holds.

## Amendment 11 — scanlation Sources are acceptable in the public engines repository (2026-11-30)

The owner decided on 2026-11-30 that unlicensed scanlation sites may be published as engines or
configurations in the public engines repository (`proxy-link/mangacarta-sources`), as MangaDex
already is. Choosing among candidates is a matter of technical fit to the Host API, site stability and
the site's own usage policy. It does not change Amendment 6: the app still ships no remote content
Source and links to no repository. A report proposing a Source still says plainly when a site exists
mainly to rehost licensed releases. Adult-only sites remain governed by ADR-0022.
Evidence and candidates: `docs/research/2026-11-30-source-candidates.md`.

## Amendment 12 — a Source may say how a title reads: `detail.readingMode`, Host API 1.5 (2026-12-01)

LilyManga (Madara, live 2026-11-30) serves tall webtoon strips. In the default paged mode each
strip shrinks to a thin column, and nothing a Source could return said otherwise: the declaration
and the wire schemas carried no format or reading direction. The owner chose a **per-title** hint
on 2026-12-01 over a site-wide declaration field, a host heuristic over tags, and measuring page
shape. One site can mix manga and manhwa, and Madara pages already state each title's type, so the
engine is the party that knows.

- **The Detail result gains an optional `readingMode`**: `"rightToLeft"`, `"leftToRight"` or
  `"vertical"` (a long strip). The vocabulary is the host's own and is spelled out in the validator,
  not borrowed from a Swift enum's raw values.
- **It is a hint, so a bad one costs only itself.** An unknown value or a non-string is dropped with
  an `invalidField` warning at `detail.readingMode`, and the rest of the detail stands, as with an
  invalid `externalIds.mal`.
- **Host API 1.5** is the additive minor that adds it (owner, 2026-12-01: 1.4 is Cubari's open
  asset origins). Older hosts ignore the key, so an engine may send it without raising its declared
  minimum. **This host honours the key but does not yet advertise 1.5**, because a minor implies
  every minor below it and 1.4 is not built. Whichever lands second adds both to
  `HostAPISupport.v1`. Until then no declaration may require `"minimum": "1.5"`.
- **What the host does with it** is ADR-0026's to decide; see its Amendment 1. In short, it seeds
  the Work's own mode once, the way a local import's ComicInfo `Manga` does, and never overrides
  one the reader chose.

## Amendment 13 — a Source may load images from undeclared origins (2026-12-01)

The owner approved open origins for Cubari on 2026-12-01 (#445, question 4) and, the same day,
chose option B of the design below over a fixed host list, per-series prompts, and
response-provenance rules.
Design and evidence: `docs/superpowers/specs/2026-12-01-cubari-open-asset-origins-design.md`.

**Context.** Cubari serves series whose page images live on whatever host the scanlator chose. In
five real series, pages came from 14 distinct origins. A declaration cannot list them in advance,
and the Host API's rule (§10) is that every page and cover must match a declared asset origin.

**Decision.** A declaration may set `network.openAssetOrigins: true` (Host API 1.4).
Then a page or cover URL is accepted without matching `assetOrigins`, provided it passes every
other §10 check. Nothing else opens:

- `httpOrigins` and `browserOrigins` stay declared and exact. The engine still reads responses
  only from origins it declared.
- Every asset load keeps the §10.2 transport: HTTPS only, DNS-checked against private addresses,
  proxies bypassed, connected peer public, **redirects refused, not rechecked**.
- The flag is not wildcard syntax. `https://*` stays invalid, so no origin matcher can read a
  pattern as "everything".
- It excludes `network.imageLoadReports`. Amendment 9 allows reports only on origins a Source
  already loads by declaration, and "every origin" would turn them into a log of every host.
- It requires the install acknowledgement, and an update that adds it asks again, as
  Amendment 10 does for reports.
- It names no site. Any Source may declare it, and every reader who installs one is told.

**Alongside it**, every image load becomes cookieless and gains a byte cap and a pixel cap. A
declared CDN was trusted not to track or to send an oversized image. An arbitrary host is not.

**Alternatives rejected:** a fixed host list (covers albums and about half of gists); per-series
origin prompts (the reader cannot judge a hostname, and background loads cannot prompt);
"origins named in the response" (the host cannot tell where the engine got a URL, so it is the
same rule as this one); opening `httpOrigins` (not needed, and a different boundary).

**Consequence.** For a Source with this flag, the reader's IP and the pages they open reach hosts
nobody vetted. That cost is why the flag is disclosed rather than silent.

**Host API version.** This lands after Amendment 12, so `HostAPISupport.v1` now advertises
both 1.4 and 1.5, as Amendment 12 provided for.

## Amendment 14 — the reader picks one language per Source (2026-12-01)

The owner decided on 2026-12-01 that MangaDex is read in other languages through **one Source with a
language setting**, not one Source per language. Generally:

- A `selectable` or `mixed` Source that declares more than one language gets a language picker on
  its row in Settings. The choices are the declaration's `languages.values`, in declared order; the
  app holds no list of its own.
- The reader picks **one** language (owner, 2026-12-01). An ordered fallback list was declined: it
  shows one chapter number twice and is not a backward-compatible change to Host API §8.
- The default is the declaration's **first** language (owner, 2026-12-01), not the device's. Nothing
  changes for a reader who never opens the picker.
- The choice is stored per Source under its qualified id and survives uninstall, like pins and
  history. If an update drops the chosen language, the host sends the first declared one and keeps
  the stored choice for when the language returns.
- `ExtensionSource` reads the choice on every invocation and passes it to every catalogue operation
  (Host API Amendment 8). No caller passes a language; `MangaSource.latestUpdates` no longer takes one.

**Consequences.** The Listing is the same in every language, so Works need no migration, and read
state carries across a language switch by ordinal as ADR-0027 already decides. Refresh and Updates
fetch through the same Source and follow the setting. A language change clears that Source's cached
chapter counts. Ranking (ADR-0004) is unchanged, so an English Source with more chapters can outrank
MangaDex in Spanish for a Work with both; the per-Work pin overrides it.
Design: `docs/superpowers/specs/2026-12-01-source-language-setting-design.md`.

## Amendment 15 — a Source may declare a bounded page-image Referer (2026-12-07)

**Accepted by the owner, 2026-12-07, decision `msg_5a7b0aea4d40`.** The owner approved the
bounded recommendation in proposal `27c6a14`, after MangaKatana and before MangaBox. The
[Host API design, Amendment 9](../superpowers/specs/2026-09-02-host-api-design.md#amendment-9--bounded-page-image-referer-host-api-16-2026-12-07)
owns its exact wire, validation and version rules.

A Source may declare one fixed HTTPS **origin-only Referer**, serialized with a trailing `/`,
for its page images. The referring origin must already be an exact HTTP or browser origin of
that Source. A separate nonempty list names exact destinations covered by its asset declaration.
There are no per-page values, paths, queries, fragments, credentials or destination wildcards.
`Page.headers` remains reserved. This is Host API 1.6, with an explicit minimum of at least 1.6.

The capability is **pages only**. Covers remain unchanged and header-free. It cannot combine
with open asset origins, even with an explicit destination list: open reach must never silently
become permission to disclose a Referer. Every image redirect remains refused, including a
same-origin redirect. Cookieless loads, the streamed 32 MiB cap, predecode 100 megapixel cap and
public-DNS/connected-peer policy remain mandatory. Image reporting stays a separate capability,
with its existing fixed payload and no new headers. Local/vector paths are unaffected.

The reader acknowledges it **before persistence**, on install and on any normalized referring
origin or destination change in an update. Equivalent destination reordering does not ask;
removal does not ask. Declining any Source's change leaves the whole old bundle, scripts,
records and registrations intact. The sheet names the canonical referring address and exact
image hosts accessibly, alongside adult/reporting disclosures when present. There is no toggle.
The disclosure explains that image hosts can tell which Source is being read; the Referer adds
no chapter address or cookies. Ordinary image URLs still identify the requested images.

Cache identity for opted-in remote requests includes qualified Source identity, the **complete
normalized policy** and image URL, consistently through memory/disk/peek/render/preload/retry.
There is no legacy URL-only fallback. Old Sources, covers and files retain their existing
behavior; obsolete entries may age out rather than requiring a user-data migration.

**Why this bound:** recorded MangaBox-family research used a site-root Referer, while the
host could send none for images. A full URL or per-page metadata would disclose additional
context without demonstrated need. Exact destinations make the disclosure inspectable and
keep it separate from image reach. Source/policy cache isolation prevents the same CDN URL
from reusing a representation obtained under another Source's authority.

**Not authorized:** arbitrary headers, cookies/authentication, browser identity transfer,
image transforms (#445 Q2), a general header framework or site-specific host behavior. The
existing research does not prove a root-only Referer succeeds for every MangaBox mirror or
that covers need one. If the later MangaBox slice finds the bound insufficient, return to the
owner; it may not widen this contract. Live/device checks remain the owner's final pass.

## Amendment 16 — a Source may opt its covers into the bounded Referer (2026-12-08)

**Accepted by the owner, 2026-12-08** ("merge 476, option b, mixed, yes build it"), conditional on
a read-only check that MangaGoku covers load with only the root Referer. That check passed the same
day ([MangaGoku viability](../research/2026-12-08-mangagoku-viability.md)): both cover hosts returned 200
`image/webp` with Referer `https://www.mangagoku.com/`, no cookies, no redirect and no
`Set-Cookie`. The
[Host API design, Amendment 10](../superpowers/specs/2026-09-02-host-api-design.md#amendment-10--cover-opt-in-for-the-bounded-referer-host-api-17-2026-12-08)
owns the wire, validation and version rules.

This amends Amendment 15's "pages only" rule, and nothing else in it. A Source whose explicit
minimum is at least Host API 1.7 may add `covers: true` to its `imageReferer`. Absent or false
keeps Amendment 15 exactly: covers carry no Referer. When true, cover loads for **that Source's
Listings** send the same fixed origin-only Referer, only to the same exact `destinations`. There is
still no per-cover value, path, query, wildcard, redirect, open-asset combination, cookie or other
header, and the cookieless, 32 MiB and 100 megapixel limits still apply.

A cover's Source is the Listing's own `sourceId`, resolved exactly. A legacy, unknown, disabled or
uninstalled id gets no Referer and never borrows the active Source's authority. Covers of Local or
unopted Sources are unchanged. An opted-in cover's cache identity includes the qualified Source
and the full policy, as a page's does. A policy without the flag keeps its existing identity, so
pages already cached under Amendment 15 are not invalidated.

`covers` is part of the normalized policy. Turning it on or off in an update is a policy change,
so the reader sees the acknowledgement before anything is saved, and declining keeps the whole old
bundle. Removing the whole policy still does not ask. The disclosure keeps Amendment 15's wording
and says "pages and covers" when the flag is set. No other UX is added.

**Why:** MangaGoku covers on its image hosts return 403 without a Referer, so without this its
library, browse and detail surfaces show no art. Making the opt-in explicit keeps the existing
"covers are header-free" default for every other Source, and keeps covers inside the same
disclosed, exact-destination bound rather than creating a second, wider one.

## Amendment 17 — signed automatic Source updates (recording decisions of 2026-11-09 and 2026-12-09)

**This records decisions the owner made on 2026-11-09 and signed off on 2026-11-10, and three more
made on 2026-12-09.** The design is
[repository format 2](../superpowers/specs/2026-11-09-repository-format-2-design.md), which owns the
wire format and the mechanics. Its text calls this "Amendment 11"; that number had been used by the
time it was built.

It changes Amendment 4. Decision 5 deferred signing and said updates are offered, never applied
automatically. Decision 7 made updates reader-confirmed and index refresh foreground-only. Both
still hold for format 1.

**Decisions of 2026-11-09**

1. **Trust is explicit at first add.** A valid signature is not enough. The reader must choose
   **Trust this key** before anything is saved. The key becomes an attribute of the existing
   repository UUID, as Amendment 4 decision 2 provided; it is not the repository's identity.
2. **Automatic updates are on by default for signed, low-risk format-2 updates.** A per-device
   **Automatically update Sources** switch turns them off. The existing scheduler and foreground
   activation drive the checks.
3. **The old signing key is kept for a seven-day transition window**, after the new key has been
   served for at least one normal background refresh interval. The app accepts the old key only for
   the single signed transition.

**Decisions of 2026-12-09** (owner: "yes to all three")

4. **A signed index carries an increasing sequence number.** The app refuses an index older than one
   it has already accepted from that repository. A signature proves who wrote an index, not that it
   is the latest; without this, a web host that does not hold the key could keep serving an old one.
5. **A manual update that changes a Source's adult class shows the age sheet, for format-1
   repositories too.** Before this, tapping Update could turn a general Source into an adult one
   without saying so. It is the only change to how format-1 updates behave.
6. **The live index switches to format 2 only once every device the owner supports has a build with
   all four slices of the plan.** An older build refuses format 2: its installed Sources keep
   working, but it can no longer refresh or install.

**What stays reader-confirmed.** An update that adds image-load reports or changes a Source's adult
class waits for the existing acknowledgement sheet. Format-1 repositories stay unsigned and
reader-confirmed.

**Later amendments.** Amendments 13, 15 and 16 were written after this decision. Each already
requires the reader's acknowledgement before its update is saved: opening asset origins, or adding or
changing the image Referer policy, including `covers`. An automatic update has no reader present, so
those updates wait too. This follows from those amendments and is not a new decision. The installer
derives it from the same consent rule the manual path uses, so a later disclosure is covered the same
way.

**What signing does not do.** Pinned keys, digest checks, all-or-nothing updates and the rotation
notice reduce the risk. They do not make a stolen key safe: whoever holds it can sign a malicious
update or a valid rotation. The notice makes a rotation visible and pauses automatic updates until
the reader acknowledges it. A signature says who published a Source, not that MangaCarta reviewed it.

**Why on by default.** Security and engine fixes otherwise reach only readers who watch Settings.

## Amendment 18 — every install asks first (2026-12-22)

**Accepted by the owner, 2026-12-22:** "yes, add the report link and install notice to version 1".

Before this, only a Source with something special to disclose showed a sheet: an adult class, image-load
reports, open asset origins or a Referer. An ordinary Source installed on one tap, without saying that it
would receive what the reader does in the app. App Review Guideline 4.7.3 asks for consent before data
is shared with plug-in software.

1. **Every Source install shows the acknowledgement sheet**, including a reinstall after an uninstall. It
   carries one plain sentence saying what the Source will receive, and a confirm button.
2. **There is one sheet, never two.** Where Amendments 10, 13, 15 or 16 or ADR-0022 Amendment 2 already require a
   sheet, the sentence goes on that one and its existing button confirms both.
3. **Cancelling installs nothing:** no record, no script and no registry entry, as before.
4. **Updates are unchanged.** The reader agreed when installing, so an update asks only when it changes a
   disclosure, and low-risk automatic updates stay silent (Amendment 17).

The sentence names titles from the library as well as searches and opened titles. Matching, migrating and
update checks look titles up in installed Sources without the reader typing a search, so a sentence about
searches alone would be untrue.

This lowers a review risk. It does not show that Apple accepts the sheet as sufficient under 4.7.3.

## Amendment 19 — a Source may offer more than one cover: `covers`, Host API 1.8 (2026-12-23)

Volume covers are in version 1 (owner, 2026-12-22). No Source could return more than a Listing's one
`coverURL`, so this adds an **optional operation, `covers`**, to the catalogue surface. The wire
contract is Host API Amendment 11; what the reader's choice does is ADR-0031's.

- **It is an operation, not a longer Listing.** Feeds return hundreds of Listings and nearly all of
  them never open this view, so the list is fetched only when the reader opens a title's cover.
- **It is opt-in and versioned.** A Source that does not declare it behaves exactly as before. One
  that does must declare Host API 1.8 as its minimum, because an older host refuses the unknown key
  and should say why.
- **Cover URLs get no new reach.** They pass the same asset policy as every cover, and load under the
  same Source's cover policy (Amendments 13, 15 and 16). A bad entry costs only itself (ADR-0024).
- **Nothing new is disclosed.** The Source receives the same Listing id it receives for `detail`.

**Rejected:** an array on Listing or Detail, which every feed or title page would pay for; and
letting the engine supply display text, which the app could not translate.

## Amendment 20 — Detail may say a title's status and year (2026-12-31)

**Accepted by the owner, 2026-12-31:** ask the Source each time the page opens.

Only Listings carried `status` and `year`, and a saved title does not keep its Listing. So a title opened
from the Library, History or Updates showed neither, while the same title opened from Search showed both.

- **Detail gains optional `status` and `year`**, with a Listing's values. The page prefers them and falls
  back to what it was opened with. `unknown` counts as not saying.
- **A bad value costs only itself**, as with `readingMode` (Amendment 12).
- **No version bump.** They are result fields an older host already ignores, so no engine needs a higher
  minimum.

**Rejected:** saving them with the title. It would do nothing for titles already saved, and "ongoing" would
stay on a series long after it ended.

## Amendment 21 — a link may fill in a repository's address (2026-12-31)

A repository's web page can offer a link that opens Etoki, instead of asking the reader to copy an address.

- **The form is `etoki://add-repository?url=<HTTPS address>`.** Anything else is ignored: another scheme,
  a user name or password, a fragment, or more than one address.
- **A link never adds anything and never contacts the address.** It opens "Add a repository" with the address
  filled in. The reader sees it and taps to add, and every later step (trust, notice, age) is unchanged.
- **The app still links to no repository** (Amendment 6). The link lives on a page outside the app.
- **Any app may claim `etoki://`.** The link carries only a public address, so nothing is lost if one does.

**Rejected:** adding straight from the link, because a page could then add a repository the reader never saw.
