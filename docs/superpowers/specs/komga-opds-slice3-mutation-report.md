# Komga / OPDS slice 3 verification

Implementation: `2621b84`; policy comments: `269e2b4`. Runs used iPhone 17 Pro / iOS 26.5, parallel testing, and worktree-local derived data.

- Expanded focused suites: **107 passed, 0 failed, 0 skipped**.
- Full MangaCartaTests: **2,192 passed, 6 skipped, 0 failed** (2,198 total).
- SwiftLint: **zero errors**. Mutation manifest `--check`: passed.
- One complete mutation run with a green baseline: **28 killed, 0 survived, 0 equivalent, 0 errors**.

## Review fixes

(a) Authorization requires both the requesting Source id and its configured origin before reading credentials. ServerSource supplies a Source-only PageImagePolicy, forwarded by existing reader rendering/prefetch and exact-Listing cover-registry paths. Memory, disk and peek identities include the owning Source; foreign and absent Source identities cannot reuse authorized images. Tests exercise foreign loads, prefetch, memory/disk reuse, and production reader/cover policy propagation. The original foreign-Source test failed before implementation.

(b) A store read failure refuses server-Source loads while other Sources retain normal public-destination validation. It never grants private-network access or credentials to those Sources. The public-image test failed on the reviewed implementation before this fix.

(c) One authorization decision replaces the separate request/fallback lookups, so each uncached image load reads ServerStore once; memory hits read it zero times. The sign-in callback carries only the Source id and performs no store read. A counting provider over the real store proves the budget and observes removal on the next load; no second configuration cache is introduced.

## Mutation table

| id | description | result | killed by |
|---|---|---|---|
| S3-A1 | Select the wrong configured Source | KILLED | `ServerImageAuthorizationTests/otherSourcesCannotAuthorizeOrReadServerImages()` +1 more |
| S3-A2 | Return no authorized request | KILLED | `ServerImageAuthorizationTests/missingPathKeyNeverSendsAPlaceholder()` +8 more |
| S3-A3 | Allow public fallback for configured server | KILLED | `ServerImageAuthorizationTests/unreadableSecretsAndCorruptConfigurationDenyFallback()` +1 more |
| S3-A4 | Allow fallback after corrupt store | KILLED | `ServerImageAuthorizationTests/unreadableSecretsAndCorruptConfigurationDenyFallback()` +1 more |
| S3-A5 | Omit sign-in state after HTTP unauthorized | KILLED | `ServerImageAuthorizationTests/signInResponsesFailCleanly()` |
| S3-C1 | Skip image authorization | KILLED | `ServerImageAuthorizationTests/missingPathKeyNeverSendsAPlaceholder()` +9 more |
| S3-C2 | Let configured auth failure use public transport | KILLED | `ServerImageAuthorizationTests/corruptStoreDoesNotBlackOutPublicImages()` +6 more |
| S3-C3 | Send unresolved placeholder to an unknown public origin | KILLED | `ServerImageAuthorizationTests/missingCredentialsNeverFallBackEvenOnPublicHTTPS()` |
| S3-C4 | Store memory image using substituted secret URL | KILLED | `ServerImageAuthorizationTests/keySubstitutionNeverChangesCacheIdentityOrPrefetch()` +2 more |
| S3-C5 | Store disk image using substituted secret URL | KILLED | `ServerImageAuthorizationTests/otherSourcesCannotAuthorizeOrReadServerImages()` +1 more |
| S3-C6 | Report authorized server loads to remote endpoints | KILLED | `ServerImageAuthorizationTests/serverImagesNeverReportAndRetainSourceRefererKeys()` |
| S3-C7 | Remove server image byte bound | KILLED | `ServerImageAuthorizationTests/authorizedImagesKeepBytePixelAndResponseGuards()` |
| S3-C8 | Decode oversized server pixels | KILLED | `ServerImageAuthorizationTests/authorizedImagesKeepBytePixelAndResponseGuards()` |
| S3-C9 | Accept server response from another origin | KILLED | `ServerImageAuthorizationTests/authorizedImagesKeepBytePixelAndResponseGuards()` |
| S3-C10 | Omit sign-in notification on image response | KILLED | `ServerImageAuthorizationTests/signInResponsesFailCleanly()` |
| S3-C11 | Relax server streaming limit | KILLED | `ServerImageAuthorizationTests/authorizedRedirectsPreserveOriginAndCookiesStayDisabled()` |
| S3-R1 | Forward credentials on a cross-origin redirect | KILLED | `ServerImageAuthorizationTests/authorizedRedirectsPreserveOriginAndCookiesStayDisabled()` |
| S3-R2 | Forward cookies on a server redirect | KILLED | `ServerImageAuthorizationTests/authorizedRedirectsPreserveOriginAndCookiesStayDisabled()` |
| S3-R3 | Drop Basic authorization on same-origin redirect | KILLED | `ServerImageAuthorizationTests/authorizedRedirectsPreserveOriginAndCookiesStayDisabled()` |
| S3-P1 | Disable local ATS exemption | KILLED | `ServerImageAuthorizationTests/plistAllowsOnlyLocalNetworking()` |
| S3-G1 | Omit composition authorization injection | KILLED | `ServerImageAuthorizationTests/compositionInjectsAuthorizationWithoutRegisteringServers()` |
| S3-K1 | Leave path key placeholder unsubstituted | KILLED | `ServerImageAuthorizationTests/missingPathKeyNeverSendsAPlaceholder()` +1 more |
| S3-K2 | Leave query key placeholder unsubstituted | KILLED | `ServerImageAuthorizationTests/missingPathKeyNeverSendsAPlaceholder()` +1 more |
| S3-RA1 | Authorize by origin instead of requesting Source | KILLED | `ServerImageAuthorizationTests/otherSourcesCannotAuthorizeOrReadServerImages()` |
| S3-RA2 | Drop Source from the Source-only cache identity | KILLED | `ServerImageAuthorizationTests/otherSourcesCannotAuthorizeOrReadServerImages()` |
| S3-RA3 | Omit server Source policy from reader and covers | KILLED | `ServerImageAuthorizationTests/serverSourceIdentityReachesReaderAndCoversWithoutReferer()` |
| S3-RB1 | Black out public images after server configuration read failure | KILLED | `ServerImageAuthorizationTests/corruptStoreDoesNotBlackOutPublicImages()` |
| S3-RC1 | Read servers.json twice per uncached load | KILLED | `ServerImageAuthorizationTests/oneStoreReadPerNetworkLoadAndNoneForMemoryHits()` |

28 killed, 0 survived, 0 equivalent, 0 error (of 28).

The real-device ATS/HTTP check (AC 13 manual half) remains owed to the owner. CI and owner review remain separate gates; no merge is authorized here.
