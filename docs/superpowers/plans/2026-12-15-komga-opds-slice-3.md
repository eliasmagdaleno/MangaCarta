# Komga / OPDS slice 3 Implementation Plan

**Scope:** Implement design §9 slice 3 and AC 9 only, following [the design](../specs/2026-11-09-komga-opds-source-design.md#35-authenticated-private-network-image-loading-through-imagecache) and [slice 2’s seam](2026-12-14-komga-opds-slice-2.md#seams-and-files). No UI, server registration, entitlement, signing, or Host API change.

**Seam:** `ServerRequestAuthorizing.authorizedRequest(for:) async -> URLRequest?` delegates to `ServerRequestPolicy.authorizedRequest(for:record:credential:)`. A companion `permitsPublicFallback(for:)` distinguishes unrecognized origins from configured-but-denied servers; store failures deny fallback. An authorization-failure callback records sign-in-required state without publishing a secret. The composition injects the store-backed authorizer; shared/default caches use a no-op authorizer. Cache identities always use the original key-free URL and existing Source/Referer policy, never the authorized request URL. Server loads never send image-load reports.

**Transport:** Separate cookieless URLSession image transport allows private peers only after authorization, retaining the 32 MiB streaming limit and 100 MP pre-decode limit. Redirects may keep the exact scheme/host/effective port only, retain Basic authorization, and never carry cookies; userinfo or unresolved key tokens are refused. Missing credentials and 401/403 fail without unauthenticated retries. Public image validation remains unchanged.

## Steps

- [x] Write `ServerImageAuthorizationTests` first, register with xcp, run red (missing interface), then implement the authorizer and ImageCache integration; run behavioral green.
- [x] Cover AC 9, Basic/none, path/query substitution, missing/inaccessible credentials, sign-in responses, origin/port/scheme mismatch, secret-free memory/disk/peek/prefetch/report behavior, Referer isolation, byte/pixel limits, cookies and redirect delegate behavior. Exercise composition injection and the production plist dictionary.
- [x] Add only `NSAppTransportSecurity/NSAllowsLocalNetworking = YES` and the design’s `NSLocalNetworkUsageDescription`. No Bonjour or arbitrary-load exemption.
- [x] Commit clean mutation targets; validate and run `docs/superpowers/specs/komga-opds-slice3-mutations.json`. Mutate authorization lookup, public fallback denial, request selection, cache identity, reporting suppression, byte/pixel checks, peer enforcement, redirects, cookies, sign-in notification, and plist keys. Each mutation names the declared Swift test type.
- [x] Run focused suites, full MangaCartaTests, all mutations and SwiftLint (zero errors); review diff, commit, push and open/update PR with proof table and deviations.

**Definition of done:** All named tests pass; every mutation is killed or documented equivalent; no unresolved errors/survivors; no secrets outside request construction and Keychain; existing public-image and Referer tests pass. PR records exact counts and leaves the real-device HTTP/ATS check (AC 13 manual half) owed to the owner. Never merge.

## Verification (2026-12-15)

Final iPhone 17 Pro / iOS 26.5 runs: focused suites 47 passed, 0 failed; full MangaCartaTests 2,188 passed, 6 skipped, 0 failed (2,194 total). SwiftLint: zero errors; mutation manifest --check passes. [Mutation proof](../specs/komga-opds-slice3-mutation-report.md): all 23 killed, no survivors, equivalents or remaining errors. Author self-review found no further changes required; independent review and CI remain separate gates. The real-device ATS check remains owed to the owner.
