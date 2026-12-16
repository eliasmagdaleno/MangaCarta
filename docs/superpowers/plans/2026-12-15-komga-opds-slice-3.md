# Komga / OPDS slice 3 Implementation Plan

**Scope:** Implement design §9 slice 3 and AC 9 only, following [the design](../specs/2026-11-09-komga-opds-source-design.md#35-authenticated-private-network-image-loading-through-imagecache) and [slice 2’s seam](2026-12-14-komga-opds-slice-2.md#seams-and-files). No UI, server registration, entitlement, signing, or Host API change.

**Seam (review revision):** `ServerRequestAuthorizing.authorization(for:sourceID:)` returns one of authorized request, ordinary public load, or refusal. It reads ServerStore once per network load, delegates request construction to ServerRequestPolicy, and binds the record to both requesting Source id and exact origin. A failed read refuses server-Source loads while leaving other Sources on the normal public-destination path. ServerSource supplies a Source-only PageImagePolicy (no Referer); existing reader, cover-registry and prefetch wiring forwards it. Its Source-qualified cache identity prevents foreign Sources from reading an authorized image out of cache. The sign-in callback carries Source identity, not a substituted secret URL. Shared/default caches provide no server authority. Server loads never report.

**Transport:** Separate cookieless URLSession image transport allows private peers only after authorization, retaining the 32 MiB streaming limit and 100 MP pre-decode limit. Redirects may keep the exact scheme/host/effective port only, retain Basic authorization, and never carry cookies; userinfo or unresolved key tokens are refused. Missing credentials and 401/403 fail without unauthenticated retries. Public image validation remains unchanged.

## Steps

- [x] Write `ServerImageAuthorizationTests` first, register with xcp, run red (missing interface), then implement the authorizer and ImageCache integration; run behavioral green.
- [x] Cover AC 9, Basic/none, path/query substitution, missing/inaccessible credentials, sign-in responses, origin/port/scheme mismatch, secret-free memory/disk/peek/prefetch/report behavior, Referer isolation, byte/pixel limits, cookies and redirect delegate behavior. Exercise composition injection and the production plist dictionary.
- [x] Add only `NSAppTransportSecurity/NSAllowsLocalNetworking = YES` and the design’s `NSLocalNetworkUsageDescription`. No Bonjour or arbitrary-load exemption.
- [x] Commit clean mutation targets; validate and run `docs/superpowers/specs/komga-opds-slice3-mutations.json`. Mutate authorization lookup, public fallback denial, request selection, cache identity, reporting suppression, byte/pixel checks, peer enforcement, redirects, cookies, sign-in notification, and plist keys. Each mutation names the declared Swift test type.
- [x] Run focused suites, full MangaCartaTests, all mutations and SwiftLint (zero errors); review diff, commit, push and open/update PR with proof table and deviations.

**Definition of done:** All named tests pass; every mutation is killed or documented equivalent; no unresolved errors/survivors; no secrets outside request construction and Keychain; existing public-image and Referer tests pass. PR records exact counts and leaves the real-device HTTP/ATS check (AC 13 manual half) owed to the owner. Never merge.

## Coordinator review fixes

- [x] (a) Prove other Sources cannot authorize a configured server origin or read its memory/disk/prefetch entries; prove the reader and cover registry carry the server Source-only policy. Add Source-binding and cache-isolation mutations.
- [x] (b) Prove unreadable/corrupt server configuration leaves public images usable while server-Source images fail closed; mutate the error decision.
- [x] (c) Prove at most one records read per uncached load and none for a memory hit, using a counting records provider over the real ServerStore; mutate an extra read. No second configuration cache or persistent store is introduced.
- [x] Rerun focused tests, full unit suite, all mutations and SwiftLint; replace proof report and PR counts, push each commit and remove derived data. Device ATS verification remains owed to the owner.

## Current verification

See the [current verification and mutation proof](../specs/komga-opds-slice3-mutation-report.md). The real-device ATS/HTTP check remains owed to the owner.
