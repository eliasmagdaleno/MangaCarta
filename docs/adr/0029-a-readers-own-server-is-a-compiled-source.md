# ADR-0029 — A reader's own server is a compiled Source

- **Status:** Accepted (2026-12-14, by the owner).
- **Related:** ADR-0001, ADR-0003 (Amendments 2, 4, 6, 7, 9, 13), ADR-0004, ADR-0021, ADR-0022
  (Amendment 6), ADR-0025, ADR-0027
- **Design:** [`docs/superpowers/specs/2026-11-09-komga-opds-source-design.md`](../superpowers/specs/2026-11-09-komga-opds-source-design.md)
  (accepted 2026-11-10; §2.2 and §10 decision 1 name this ADR)
- **Plan:** [`docs/superpowers/plans/2026-12-08-komga-opds.md`](../superpowers/plans/2026-12-08-komga-opds.md)

## Context

Readers who run Komga, Kavita or Suwayomi at home want to read that server's books in MangaCarta.
Those servers speak OPDS 1.2 with the Page Streaming Extension (PSE), usually over plain HTTP on a
private address (`http://192.168.1.20:25600`), behind Basic auth. The design (§2.1) settles the
protocol; this ADR settles **where the client lives and why that is allowed**.

Two existing rules decide the question:

1. **The Extension Host API cannot reach such a server, on purpose.** Extensions may reach only
   HTTPS hosts that resolve to public addresses (`HostDestinationPolicy`,
   `MangaCarta/Services/HostURLPolicy.swift`, `isPublic` at `:190`); they may not set
   `Authorization` or `Cookie` (`HostHTTPClient.swift`); and their origins come from a declaration a
   repository publishes, with Source ids minted by the installer (ADR-0003 Amendments 2 and 4), not
   from a URL the reader types. Those rules are what stop a malicious engine from probing the
   reader's router or NAS.
2. **The App Store build ships no built-in and no bundled Source** (ADR-0003 Amendment 6). Its test
   is "whose content the shipped app displays, and on whose permission". ADR-0025 applied that test
   to the reader's own files and found `LocalSource` is host functionality, not a content Source.

## Options

### A. A compiled `ServerSource` in the app, one instance per configured server (the design's recommendation)

The app ships a protocol client and no server, catalog or address. The reader types the address and
credentials; each server becomes its own `MangaSource` with id `server:<uuid>`, minted when the
reader adds it.

- **For:** the Host API's rules stay absolute for every Extension. The network exception the client
  needs (cleartext to private addresses, an `Authorization` header) is confined to host code keyed
  to origins the reader typed, and is testable in one place. Fits ADR-0001 unchanged: a series is a
  Listing of that server's Source. Fits ADR-0004: two servers are two Sources and rank as such.
- **Against:** the app now contains network code that deliberately does what the Extension layer
  forbids. That exception has to be narrow and stay narrow (see Consequences). Every server change
  is an app release, not an engine update.

### B. An engine in the public engines repository, run by `ExtensionRuntime`

- **For:** no new compiled code path; updates ship without an app release.
- **Against:** it cannot work. A home server fails all three Host API checks above (HTTP, private
  address, Basic auth). Making it work is option C.

### C. An engine, plus a widened Host API that lets a "server" declaration reach private hosts with auth headers

- **For:** one mechanism for every Source.
- **Against:** the widening applies to every engine that claims to be a server declaration, so any
  third-party repository could ship an engine that reaches `192.168.0.1` with headers it chooses.
  That is the SSRF route the Host API rules exist to close. Rejected in the design (§2.2).

### D. Do not support home servers

- **For:** no new attack surface, no ATS or Local Network exceptions.
- **Against:** gives up the use case ADR-0003 Amendment 6 itself cites as the acceptable App Store
  posture (Paperback, "An Ad-Free Komga client for iOS"), and the most direct route for a reader to
  read content they host.

## Decision

**Option A.** A server the reader runs themselves is served by a compiled `ServerSource`, one per
configured server, with id `server:<uuid>`.

1. **Compatibility with ADR-0003 Amendment 6.** The app ships with no server, no catalog and no
   address. It shows only what the reader's own server serves, at an address the reader typed. It is
   a client protocol, like a browser's HTTP, not a content site, which is the same answer ADR-0025
   gives for `local`. Amendment 6 cites a Komga client on the App Store as the acceptable posture;
   this is that case, not an exception to it.
2. **The Host API is not widened.** No Extension, declaration or Host API version gains private-host,
   cleartext or `Authorization` access. The only code that talks to a server is host code built for
   it (`ServerTransport`, and the `ImageCache` authorizer, design §3.5), and it talks only to the
   exact origin (scheme, host, port) of a server the reader configured, refusing cross-origin
   redirects.
3. **Identity.** A server's id is minted when the reader adds it, not derived from its URL, so a
   changed address keeps Listings, read state and pins (the rule Repositories already follow). A
   removed server's Listings, Library items and History are kept, as for an uninstalled Extension;
   re-adding a server mints a new id (design §10 decision 7).
4. **Privacy.** Server Listings take part in update polling (ADR-0021) but are never sent to
   external matching (MAL, AniList, MangaDex resolution). This needs a declared capability separate
   from `participatesInUpdates`; the refresh path does not string-match `server:` (design §3.9).
5. **Content rating.** Server Sources declare `isNSFW = false` and `declaresAdultTitles = false`, so
   they sit outside the adult-content gate (ADR-0022): it is the reader's own content, and the gate
   exists for Sources the app helps the reader find (design §10 decision 5). See the open point on
   Suwayomi below.

## Consequences

- **A permanent, narrow network exception in host code.** `ImageCache` consults an injected
  authorizer before its public-destination policy; only a URL whose origin equals a configured
  server's is let through with credentials; everything else is unchanged. A test must show the same
  private HTTP URL is still refused when no server matches it (design AC 9). Any future change that
  lets an Extension influence which origins the authorizer recognises reopens option C and needs its
  own amendment.
- **Two Info.plist additions:** `NSAppTransportSecurity` → `NSAllowsLocalNetworking` (and not
  `NSAllowsArbitraryLoads`), and `NSLocalNetworkUsageDescription`. The app also refuses `http://` to
  a public host itself, so a reader sees a clear message rather than an ATS failure (design §3.6).
  No entitlement is needed for unicast local-network access; Bonjour discovery, which would, is out
  of scope (design non-goals).
- **Secrets in the Keychain**, device-only, never in `servers.json` or UserDefaults; Kavita's
  key-bearing catalog URL counts as a secret (design §3.4). The exact storage choice is an owner
  question at acceptance (see below).
- **The `MangaSource` protocol gains one requirement** (external matching), defaulting to
  `participatesInUpdates` so `LocalSource` and every Extension behave as today.
- **`SourceRegistry` gains a third segment** (`builtIn + servers + installed`) so an Extension
  lifecycle event cannot drop a server (design §4.3).
- **App Review** sees an app with no content until a server is added. Review notes need either a
  reachable demo server or a screen recording (design §10 decision 9 leaves the choice to the owner).
- **Suwayomi is a supported target** (owner, 2026-12-01). A Suwayomi server can itself fetch from
  third-party sites through its own extensions. The app still sees only an OPDS feed on the reader's
  network at an address the reader typed, so point 1 holds as written. Point 5's premise ("the
  reader's own content") is weaker for such a server; whether it still holds is an open point for
  the owner before acceptance.

## Open points for acceptance

These are left for the owner; the draft does not settle them.

1. Does point 5 (outside the adult gate) hold for a Suwayomi server that proxies third-party sites,
   or should a server carry a per-server "may contain adult titles" switch from v1 (the design's
   later option, which needs no migration)?
2. Should point 5 be recorded here, or as an amendment to ADR-0022, which owns the adult gate?
3. Keychain storage: device-only (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`, as MAL uses)
   is the design's choice. It needs no entitlement or paid membership, and it means a server's
   password does not follow the reader to a new device through iCloud Keychain or the ADR-0028 sync.
   Confirm, or choose a synchronizable item, which interacts with ADR-0028.

## Amendment 1 — slice 2 owner answers (2026-12-14)

The owner accepted this ADR and the recommendations below on 2026-12-14.

- **Adult content:** decision 5 and the adult-gate open points above are superseded by
  [ADR-0022 Amendment 8](0022-no-adult-source-in-the-release-build.md#amendment-8--the-adult-content-switch-applies-to-the-readers-own-server-2026-12-14).
- **Public wording:** in-app text and the App Store listing say "OPDS servers such as Komga and
  Kavita" and do not name Suwayomi. Listing text lives in
  [the submission copy](../app-store/submission-copy.md#3-listing-copy).
- **Search:** hide search for a server without OpenSearch. Do not fall back to filtering titles
  already loaded.
- **App Review:** provide a demo server with public-domain books, kept running by the owner.
  This settles the earlier server-or-recording choice. Hosting and cost remain open and go back
  to the owner before anything is paid for or set up.

The earlier Keychain open point was answered in the
[slice 1 owner answers](../superpowers/plans/2026-12-08-komga-opds.md#owner-answers-for-slice-1-2026-12-09).

## Amendment 2 — Page loads do not write progress (2026-12-14)

The owner approved disabling Suwayomi PSE `updateProgress=true`: the adapter changes it to
`false` on every expanded page URL, including URLs consumed by prefetch. Fetching an image is
not evidence that the reader read it. Explicit progress synchronization remains slice 6.

## Amendment 3 — Adding a removed server again reconnects its titles (proposed 2026-12-24)

**Status: proposed; merging it accepts it.** Removing a server says its titles can't be read "until you add
the server again", but a server added again received a new id, so they never came back.

`ServerStore` now keeps a SHA-256 fingerprint of each server's address beside its id, and a server added at
a removed one's address takes the old id. The address itself is still not kept after removal. The scheme and
a trailing slash do not count, so moving to HTTPS keeps the identity; another port or path is another server.
While a saved server uses the identity, a second one at the same address gets its own. Servers removed before
this change cannot be recognized.
