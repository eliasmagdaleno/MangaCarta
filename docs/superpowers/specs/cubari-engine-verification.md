# Cubari engine verification

This slice adds an unpublished engine in `/Users/eliasmagdaleno/mangacarta-sources-cubari`
(`cubari-engine`) and offline integration coverage in the app's `eliasmagdaleno/cubari-engine`
branch. There is no bundled Source, new host capability, production app change, publication,
push, or PR. The engine branch was fast-forward merged from `baf6221` to published
`e54f853` through its `github-proxy-link` remote before implementation.

## Implementation and configuration

Engine head: `524911f` (implementation `36507ed`). Both commits have proxy-link author and
committer `332702946+proxy-link@users.noreply.github.com`. The app merged `origin/main` at
`3c4d230`, including the corrected mutation infrastructure classifier, before validation.
The full unit run and original 20 mutations used app head
`8ba89594524c6fa19fdbbb348b03b447802516e7`. The collision fixture/probe used
`55415e3ba05c05412fef54bfd9139d30026f33eb`.

Before the restored gate, current `origin/main` (`fee2c8b`, including #467 and the coordinator's
handoff update) was merged without rebase at `13eebb624008940fa366ef1ad672c6d057b5b7e3`.
The final focused gate and preservation/lint checks use that head. Per coordinator instruction,
the full target was not repeated solely for #467's unrelated added image test; its exact earlier
head/count evidence is retained. The final focused gate covers the strengthened Cubari fixture.

The engine and app fixture script are identical. Both index entries pin
`ad53b46ab24ad17675c1725129f4ad7808c23da4aebff796cb576b43c790a7f0`.
All previous bundle records, versions, and hashes match published `e54f853`, and every
non-Cubari engine file is unchanged. The root-index insertion is the only existing engine
repository file edited. The app project has exactly the four `xcp` entries for the new test.

Fixed language `["und"]`, with chapter language absent, is owner-approved. The production
Featured list is empty pending owner curation. Publication remains separately gated.
Captured API response provenance and checksums are in
[`MangaCartaTests/__Fixtures__/cubari/README.md`](../../../MangaCartaTests/__Fixtures__/cubari/README.md).

## Verification

Every simulator run uses `platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5` with parallel
testing enabled. Derived data is isolated at `.cubari-derived-data` in this worktree.
The ignored main `Secrets.xcconfig` was copied without printing or committing its contents.
No simulator was deleted. Validation began after the coordinator's exclusive lease grant.

- Focused baseline and final restored gate: **28 passed, 0 failed, 0 skipped** each.
- Full `MangaCartaTests` target: **1,883 passed, 0 failed, 6 skipped**, from the xcresult
  summary and test tree: 1,422 XCTest passes plus 461 Swift Testing definitions (492 executions,
  including 41 arguments across 10 parameterized definitions). The device summary counts 1,914
  passed executions; the top-level summary counts 1,883 passed definitions. The six existing
  skips are simulator seeding, App Attest capture,
  tag-pair diagnostic output, and the three manual WebKit relaunch-spike tests.
- All nine `ImageCacheNetworkTests` cases passed in the full unit run, including real
  loopback-peer refusal, untrusted-peer refusal, byte/pixel caps, cookie settings, and cache behavior.
- JavaScript syntax and 11 local JavaScript behavioral smoke checks passed. Those smoke
  checks do not stand in for the real ExtensionRuntime/ExtensionSource/host-validator tests.
- New Swift test file parses and passes changed-file strict SwiftLint. No compiler warning
  points to it in either the initial full build or final restored build. The initial build's
  61 distinct warnings from unchanged app/test files are retained in local proof.

Earlier focused runs found test-harness mistakes: 16 passed/12 failed before normalizing
Foundation URL paths; 26 passed/2 failed before matching the host's `invalid_response`
schema code; 27 passed/1 failed before keeping private-destination assertions at their
owning image-transport layer. These were corrected in the harness at `8ba8959`; no engine
or production host policy was changed to make those tests pass.

The test probes also clarified two boundaries for review. Unknown-rating discovery follows
[ADR-0022 Amendment 6](../../adr/0022-no-adult-source-in-the-release-build.md#amendment-6--a-mixed-source-is-visible-the-gate-hides-adult-titles-not-the-source-2026-09-28),
which owns that policy; this slice preserves the host behavior and leaves missing ratings unknown.
No additional owner decision is pending for filtering. Domain URL validation
checks schemes, user-info, and origin declarations; DNS/public-peer checks happen in the
image transport, not while returning page URLs from a Source.

## Mutations and restored gate

The reusable configuration is [`cubari-engine-mutations.json`](cubari-engine-mutations.json).
It targets link kinds/encoding, Featured paging, identity/group preservation, proxy paths,
page order/refusal, rating, reader URLs, HTTP semantics, covers, export wiring, exact hash
pins, adult class, open origins, and Host API minimum. Behavioral mutations select their
specific test rather than the hash-pin test. `--check` accepts all 21 edits.

All **21 mutants were killed**, with **0 survivors and 0 errors**. The first batch had a
14-test green baseline; the additional delimiter-collision probe had a 1-test green baseline.
Each xcresult test tree has nonzero counts and no synthetic System Failures suite. The
independent audit also checked the intended selector and an actual `XCTAssert`, `XCTUnwrap`,
or `XCTFail` message in the summary and saved detailed assertion/source locations.
The delimiter mutant specifically reduces six distinct IDs to five. No behavioral kill
depends on running the hash-pin test.

The runner was invoked with `--keep-logs`, `--destination
'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5'`, and `--derived-data
'<worktree>/.cubari-derived-data'`. It leaves parallel testing enabled by default;
the direct focused/full commands explicitly passed `-parallel-testing-enabled YES`.

| id | description | result | killed by |
|---|---|---|---|
| C1 | allow an unsupported nhentai reader kind | KILLED | `CubariEngineTests/testOrdinaryTextUnsupportedKindsAndLookalikeHostsAreEmptyExhaustedWithoutHTTP()` |
| C2 | raw URL encoding loses its host kind prefix | KILLED | `CubariEngineTests/testRawAndGistLinksBecomeURLSafeBase64WithoutRequestingGitHub()` |
| C3 | Featured advances past a requested page boundary | KILLED | `CubariEngineTests/testFeaturedUsesOnlyConfigurationAndPagesWithoutGapsOrDuplicates()` |
| C4 | Featured does not mark the last page exhausted | KILLED | `CubariEngineTests/testFeaturedCursorIsExplicitAndBoundToItsFeed()` |
| C5 | chapter identity discards group key | KILLED | `CubariEngineTests/testDistinctChapterKeysAndGroupsHaveCollisionSafeIDsAndCredits()` |
| C6 | chapter numbers lose leading zeros and nonnumeric keys | KILLED | `CubariEngineTests/testDistinctChapterKeysAndGroupsHaveCollisionSafeIDsAndCredits()` |
| C7 | proxy paths permit disallowed API kinds | KILLED | `CubariEngineTests/testProxyCannotEscapeOriginPathOrKindAllowlist()` |
| C8 | proxy paths allow a trailing query or path suffix | KILLED | `CubariEngineTests/testProxyCannotEscapeOriginPathOrKindAllowlist()` |
| C9 | page array order is reversed | KILLED | `CubariEngineTests/testDistinctChapterKeysAndGroupsHaveCollisionSafeIDsAndCredits()` |
| C10 | malformed page entries are replaced instead of refused | KILLED | `CubariEngineTests/testMalformedPageEntryRefusesWholeChapter()` |
| C11 | unknown gist rating is fabricated as safe | KILLED | `CubariEngineTests/testUnknownRatingStaysUnknownWhenAdultFilterIsOff()` |
| C12 | webURL points at an API rather than the reader | KILLED | `CubariEngineTests/testWebURLIsActualReaderURLAndPerformsNoRequest()` |
| C13 | detail drops the API author | KILLED | `CubariEngineTests/testCapturedDetailAndChaptersEachUseOneSeriesRequest()` |
| C14 | HTTP errors lose their status detail | KILLED | `CubariEngineTests/testHTTPStatusesAndRateLimitRemainFailures()` |
| C15 | public off-declaration covers are discarded by the engine | KILLED | `CubariEngineTests/testCapturedGistSearchStampsIdentityAndAcceptsUndeclaredCover()` |
| C16 | configured engine export is not registered | KILLED | `CubariEngineTests/testEngineRegistersConfiguredExport()` |
| C17 | bundle hash pin disagrees with the exact engine bytes | KILLED | `CubariEngineTests/testIndexPinsExactEngineAndDeclaresOnlyApprovedPolicy()` |
| C18 | source understates the approved mixed adult class | KILLED | `CubariEngineTests/testIndexPinsExactEngineAndDeclaresOnlyApprovedPolicy()` |
| C19 | source omits open asset origin permission | KILLED | `CubariEngineTests/testIndexPinsExactEngineAndDeclaresOnlyApprovedPolicy()` |
| C20 | source raises its required host minimum above the approved 1.4 | KILLED | `CubariEngineTests/testIndexPinsExactEngineAndDeclaresOnlyApprovedPolicy()` |
| C21 | opaque chapter identity joins keys with a collision-prone slash delimiter | KILLED | `CubariEngineTests/testDistinctChapterKeysAndGroupsHaveCollisionSafeIDsAndCredits()` |

## Remaining live and owner checks

The live checks were API JSON captures only. No image was downloaded, no installed-engine
device reading or disclosure flow was exercised, and no live album availability beyond
the captured metadata response is promised. Production Featured curation and owner-approved
publication with exact engine path/hash remain outstanding. No other product choice is
introduced by this slice.


## Compact proof and cleanup

[`cubari-engine-proof.json`](cubari-engine-proof.json) preserves exact validated heads,
framework counts, copies/hash checks and all 21 named assertion failures. The saved full
tree has no unclassified case nodes. Detailed JSON trees, assertion source locations,
warning inventory, preservation comparisons and compressed logs remain locally in
`/tmp/mc-cubari-proof/compact` and `/tmp/mc-cubari-proof/compact-proof.tar.gz`.

Own `.cubari-derived-data`, six raw xcresults, both mutation scratch directories and the
copied ignored `Secrets.xcconfig` were removed. No simulator, worktree or session was deleted.
Cleanup verification found no xcodebuild, xctest or mutation runner running and approximately
20 GiB free. The exclusive simulator/build lease is released with the worker completion report.
