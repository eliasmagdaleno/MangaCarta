# Local matching slice 6, turn 1 verification

Review follow-up: [retained incumbent identity probes](local-matching-slice6-retained-identity-probes.md)
record the later retained-identity gate; [Amendment 7 correction and proof](local-matching-slice6-retained-id-verification.md) resolve that gate. The results below remain the earlier verification record.

Branch: `eliasmagdaleno/lm6-verify`, based on `db21b44` (`origin/main` at dispatch).
Only requested commits `5ecd82b` and `5847f9e` were cherry-picked, becoming `35d035b`
and `bba331b`; corrections are in `9066027` and `5c8cd4c`. Nothing was pushed.
Scope: [design Amendment 6](2026-11-09-local-library-matching-design.md#amendment-6-2026-12-01),
points 3 and 4 only. No views, turn-2/3 behavior, handoffs, or project-file entries changed.

## Evidence and corrections

The imported turn-1 coordinator baseline passed **22 XCTest / 0 Swift Testing**.
Adding the first nine regressions produced **25 passed / 6 failed XCTest**; all failures
were named assertions, not infrastructure failures:

| Test | Evidence and correction |
| --- | --- |
| `testChangeMatchFindsIncumbentAfterRemovingOldIdentity` | The local Work's old MAL id masked an incumbent AniList owner, bypassing Combine. Preflight enumerates owners other than the local Work and returns the actual survivor. |
| `testChangeMatchPreflightProjectsRemovalOfPreviousListing` | The old active remote Listing conflicted with the incumbent's removal record, although undo would retire it first. Preflight projects that exact removal before checking merge rules. |
| `testChangeMatchToIncumbentReplacesIntroducedIDsAndIndexes` | Removed MAL/AniList ids still resolved through stale indexes in memory, unlike after reload. `removeExternalIds` clears only entries owned by the affected canonical Work, then reindexes its surviving ids. The coordinator explicitly authorized this narrow write beyond the old brief's read-only-helper restriction. |
| `testListingOwnershipDisablesIncumbentWhenMergeIsRefused` | Ownership reported already linked when the same merge would fail preflight. It now uses the shared projection and identifies the blocking Work. |
| `testReconfirmAfterCombinePreservesOriginalProgressAttributionAcrossReload` | Reconfirmation replaced `originalLocalWorkID` with the canonical survivor, causing Unmatch to delete incumbent progress and retain local-alias progress. The previous record's original id is preserved. |
| `testSameRemoteListingReconfirmationRestoresLinkAndUnmatchProvenance` | The Listing and introduced-id provenance survived reconfirmation, but Unmatch left the removed id indexed. The same index correction fixes this failure. |

After these corrections, all **31 XCTest / 0 Swift Testing** passed. A further focused
red test, `testChangingMatchIntoIncumbentUnmatchesLatestRecordThroughOriginalAlias`,
failed **0 passed / 1 failed XCTest**: a superseded record under the original Work id
survived Change match's merge. After reload, Unmatch through that alias used the old
record and left the new remote Listing attached. Confirmation now removes that superseded
record when saving under the new survivor. The expanded focused gate passed
**34 XCTest / 0 Swift Testing**, with no skips or failures.

An added assertion on that same-Listing ownership case then caught an unnecessary
label change in the correction: the current active Listing must still report
`.alreadyLinked`, even though confirmation preflights its undo. The assertion ran
red (0 passed / 1 failed XCTest, `linkable` versus `alreadyLinked`); `5c8cd4c` removes
that extra classification branch while retaining projected refusal checks.

`WorkStore.confirmationPreflight` copies the local Work and projects only the undo's
actual predicates: remove an introduced id only if its current value matches; retire
the recorded non-Local Listing only when present and not the last Listing. No store,
alias, index, outbox or match record is mutated during preflight. Confirmation and
Listing ownership use this result; `canConfirmExternalIds(linking:)` delegates to the
same helper with no pending undo. Introduced-id provenance is calculated from the
projected local identity and survivor identity. Every Source/merge/Combine refusal
occurs before undo. Successful writes reuse `removeConfirmedMatch`, also used by Unmatch.

A remote Listing is recorded only when `linkListing` returns `.added`. If the survivor
already held the Listing, `.alreadyLinked` records no `remoteListing`, so Unmatch keeps it.
Relinking the old match's own Listing retires and adds it again, restoring its removal
provenance. Existing ids, local Listings and incumbent progress remain intact.

Production callers were inspected: `LocalMatchSheet` forwards its captured Work id to
`confirm`; `MangaDetailView` resolves its detail Work id and calls `unmatch`;
`AppComposition` injects the registry-backed Source availability predicate, metadata
request, and the production progress coordinator. The alias/canonical-id and reload
tests exercise both id shapes without adding later-turn UI behavior.

## Additive regression tests

The main-branch tests and imported turn-1 tests are unmodified. This verification adds:

- `testChangeMatchFindsIncumbentAfterRemovingOldIdentity`
- `testChangeMatchToIncumbentReplacesIntroducedIDsAndIndexes`
- `testChangeMatchPreflightProjectsRemovalOfPreviousListing`
- `testSameRemoteListingReconfirmationRestoresLinkAndUnmatchProvenance`
- `testReconfirmAfterCombinePreservesOriginalProgressAttributionAcrossReload`
- `testRefusedChangeMatchPreflightPreservesAllPersistedState`
- `testReconfirmAndUnmatchKeepPredatingLocalIdentityAndListing`
- `testChangeMatchWithSplitExternalOwnersRefusesWithoutUndo`
- `testListingOwnershipDisablesIncumbentWhenMergeIsRefused`
- `testChangingMatchIntoIncumbentUnmatchesLatestRecordThroughOriginalAlias`
- `testRefusedSourceAndCombineKeepOldListingAndPersistedProgress`
- `testUnmatchPreservesUnrelatedIndexesAndIDsDifferentFromRecordedRemoval`

Refusal cases compare `works.json`, `local-matches.json` and
`mal-progress-outbox.json` byte for byte after flushing. Reload cases reconstruct
the Work, match and outbox stores. Other cases check both provider indexes,
retired-Listing read-state attribution, unrelated index isolation, predating ids
and Listings, local/alias progress, and incumbent progress retention.

## Validation

- Explicit simulator build: passed; final structured build result `status: succeeded`, 0 errors, 0 warnings, 0 analyzer warnings.
- Changed-file SwiftLint: passed with no output.
- Initial final coordinator gate and post-mutation restored-source gate: each 34 XCTest passed; 0 Swift Testing; 0 skips.
- Full-unit gate: **1,413 XCTest passed, 6 XCTest skipped; 461 Swift Testing definitions passed (492 parameter-expanded executions); 0 failures**. Xcode summary: 1,874 unique tests passed, 6 skipped; device execution count: 1,905 passed, 6 skipped. The source-class/test-node framework split was independently cross-checked against the XCTest-dot versus Swift-Testing-slash identifiers in the run log.
- Final changed-file compiler-warning check: 0 matches in each of `LocalMatchingCoordinator.swift`, `WorkStore.swift`, and `LocalMatchingCoordinatorTests.swift` in the newest build activity log, `671D6E5E-4045-4B30-A72E-5ABF88AD02DF.xcactivitylog`. Changed-file SwiftLint was rerun clean after source restoration.
- Mutation proof: **17 KILLED, 0 SURVIVED, 0 ERROR, 0 equivalent**; [printed table and independently audited assertion names](local-matching-slice6-turn1-mutations.md), reusable [configuration](local-matching-slice6-turn1-mutations.json). All 17 result summaries contained actual named XCTest assertions and no synthetic System Failures. Both production files matched their committed source after restoration.

The first full-unit `test-without-building` attempt, after the standalone app `build`,
executed **zero real tests** and returned 65. Its sole synthetic System Failure was
`MangaCarta (30836) encountered an error`: Xcode could not create the test bundle
instance inside the installed app. This is an infrastructure **ERROR**, not a failing
test or mutation kill. The retry uses `test` to rebuild and re-embed the test bundle.

The final full-unit run also logged a recovered simulator-launch diagnostic; its
result bundle contains the complete passing counts above and no failed tests. After
mutations, one quiet build returned 0 while printing `the following command failed
with exit code 0 but produced no further output`. The restored-source test gate
passed 34/34; a fresh explicit build with a result bundle then reported
`BUILD SUCCEEDED`, 0 errors and 0 warnings. Neither diagnostic was treated as a test
failure or mutation kill.

The six full-unit skips, unchanged from their explicit opt-in gates, were:

- `TagPairSeedingDiagnostic/testDiagnosticPrintTopPairsFromTheRealStore`
- `AppAttestCaptureTests/testCaptureAttestationAndAssertions`
- `WebKitRelaunchSpikeTests/testClearanceSurvivesProcessRelaunchAndStaysIsolated`
- `WebKitRelaunchSpikeTests/testRemoveEverySpikeDataStore`
- `WebKitRelaunchSpikeTests/testSeedClearanceForRelaunch`
- `SimulatorSeedTests/testSeedTheSimulatorInPlace`

CI Swift 6.0 syntax restrictions were observed; no CI run was requested or started.

## Commands

All commands ran from this child worktree. Each direct build/test invocation was
preceded by `df -h .`; available space stayed at least 16 GiB. Build output lives only in this worktree.
The ignored Secrets file was copied without printing its contents, and
`git check-ignore -v Secrets.xcconfig` confirmed `.gitignore:1`.

```sh
git cherry-pick 5ecd82b 5847f9e
git show 34f821f:docs/superpowers/specs/local-matching-slice6-worker-spec.md
cp /Users/eliasmagdaleno/Manga-Reader/Secrets.xcconfig ./Secrets.xcconfig
git check-ignore -v Secrets.xcconfig

swiftlint lint MangaCarta/Services/LocalMatchingCoordinator.swift MangaCarta/Services/WorkStore.swift MangaCartaTests/LocalMatchingCoordinatorTests.swift --quiet

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/baseline.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testChangeMatchFindsIncumbentAfterRemovingOldIdentity -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testChangeMatchToIncumbentReplacesIntroducedIDsAndIndexes -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testChangeMatchPreflightProjectsRemovalOfPreviousListing -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testSameRemoteListingReconfirmationRestoresLinkAndUnmatchProvenance -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testReconfirmAfterCombinePreservesOriginalProgressAttributionAcrossReload -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testRefusedChangeMatchPreflightPreservesAllPersistedState -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testReconfirmAndUnmatchKeepPredatingLocalIdentityAndListing -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testChangeMatchWithSplitExternalOwnersRefusesWithoutUndo -skip-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testListingOwnershipDisablesIncumbentWhenMergeIsRefused

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/red.xcresult" test-without-building -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/focused-green.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/alias-red.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testChangingMatchIntoIncumbentUnmatchesLatestRecordThroughOriginalAlias

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/focused-final.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -quiet build

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/full-unit.xcresult" test-without-building -only-testing:MangaCartaTests

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/full-unit-retry.xcresult" test -only-testing:MangaCartaTests

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/ownership-label-red.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testSameRemoteListingReconfirmationRestoresLinkAndUnmatchProvenance

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/full-unit-final.xcresult" test -only-testing:MangaCartaTests

python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice6-turn1-mutations.json --check --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' --derived-data "$PWD/.derivedData-lm6"

PATH="$PWD/.verification-lm6/bin:$PATH" TMPDIR="$PWD/.verification-lm6/scratch" python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice6-turn1-mutations.json --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' --derived-data "$PWD/.derivedData-lm6" --keep-logs --report docs/superpowers/specs/local-matching-slice6-turn1-mutations.md

PATH="$PWD/.verification-lm6/bin:$PATH" TMPDIR="$PWD/.verification-lm6/scratch-final" python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice6-turn1-mutations.json --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' --derived-data "$PWD/.derivedData-lm6" --keep-logs --report docs/superpowers/specs/local-matching-slice6-turn1-mutations.md

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -quiet build

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/restored-source.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests

xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6" -resultBundlePath "$PWD/.verification-lm6/build-proof.xcresult" build

xcrun xcresulttool get build-results --path .verification-lm6/build-proof.xcresult --compact

gzip -dc .derivedData-lm6/Logs/Build/671D6E5E-4045-4B30-A72E-5ABF88AD02DF.xcactivitylog | strings | rg '(LocalMatchingCoordinator|WorkStore|LocalMatchingCoordinatorTests)\.swift.*warning'
```

The disposable `bin/xcodebuild` wrapper printed `df -k "$PWD"` before every internal
mutation-runner build/test, refused to run below 6 GiB, and forwarded arguments to
the actual Xcode binary with `-parallel-testing-enabled YES`. Its content was:

```sh
#!/bin/zsh
set -eu
df -k "$PWD"
available_kib=$(df -k "$PWD" | awk 'NR == 2 { print $4 }')
if (( available_kib < 6291456 )); then
    print -u2 'LM6 disk guard: less than 6 GiB available; refusing build/test pending coordinator review.'
    exit 79
fi
exec /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild "$@" -parallel-testing-enabled YES
```

Result counts and assertion messages were inspected using
`xcrun xcresulttool get test-results summary --path <bundle> --compact`; the full
tree used `xcrun xcresulttool get test-results tests --path <bundle> --compact`.
The original mutation runner was retained; the separate runner-classification fix
was not cherry-picked. Each reported kill must independently have a real
`LocalMatchingCoordinatorTests/...` assertion in its result summary, with no
synthetic System Failure mixed in.

The first mutation run was deliberately interrupted after six completed kills to
make the ownership-label correction above; the runner restored both target files.
Those partial results are not counted as the final mutation proof, which is rerun
against the final committed source.

## Cleanup

After preserving this report and the mutation assertion table, deleted exactly:

- `/Users/eliasmagdaleno/orca/workspaces/Manga-Reader/lm6-verify/.derivedData-lm6` (378 MiB before cleanup).
- `/Users/eliasmagdaleno/orca/workspaces/Manga-Reader/lm6-verify/.verification-lm6` (1.4 GiB before cleanup): this worker's raw logs, xcresult bundles, build guard, and both interrupted/final mutation scratch directories.

Post-cleanup `df -k .` reported **20,554,224 KiB available** (about 19.60 GiB;
`df -h .` rounded to 20 GiB). No `xcodebuild`, `xctest`, or MangaCarta test-app
process was running; both mutation invocations had ended and restored their files.
No simulator, worktree, session, main-checkout file, handoff, or pushed branch was
deleted or modified. `Secrets.xcconfig` remains ignored and was not committed.
