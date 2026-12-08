# Slice 6 turn 1: retained MAL identity refusal

Owner direction and rationale live in [Amendment 7](2026-11-09-local-library-matching-design.md#amendment-7-2026-12-06).
This closes the [retained-identity probe](local-matching-slice6-retained-identity-probes.md) gate. No turn-2/3 behavior is included.

Branch `eliasmagdaleno/lm6-verify` merged current `origin/main` (`3c4d230`, including runner classification fix `ba78c7f`)
with merge commit `31befe3`; no rebase, push or PR. Correction, amendment, tests and reusable mutation configuration
are committed in `adf6935`.

## Correction

After Combine into incumbent MAL A, Amendment 2 correctly retains A during undo because the match did not introduce
it. The former preflight checked Listing merge rules but permitted requested B. First-wins `ExternalIDs.absorb` kept
A, while confirmation saved a record naming B and reported success. Owned B could also produce an irrelevant Combine
prompt. The earlier probes captured both persisted mismatches.

`WorkStore.confirmationPreflight` now marks a MAL conflict only when the projected local Work still has a non-nil MAL
id different from the requested non-nil MAL id. Its shared `canConfirm` predicate rejects that conflict. The coordinator
returns the specific failure before Combine, undo, link, record, metadata notification/request or progress writes.
`ListingOwnership.conflictingRetainedMALID` reports the same refusal without falsely claiming an unowned Listing is
owned elsewhere. The enum has no production row consumer yet; the later Reading source implementation must handle
this disabled state. No generic provider-id replacement policy or unrelated WorkStore cleanup was added.

The existing Match sheet renders this failure through `LocalMatchViewModel.completionMessage` while retaining the
candidate list. No view implementation change was needed. Proposed wording for owner review:

> This title already uses a different MyAnimeList entry. Its current match has been kept.

The [captured Match sheet](local-matching-slice6-retained-id-refusal.png) shows the complete refusal text with MAL B
still selected. The UI test also cancels the sheet and verifies the detail still names the previous match.

## Red and green proof

On unchanged production code at `31befe3`, the new acceptance gate returned 65: **1 XCTest passed, 3 failed; 0 Swift
Testing**. All three failures were actual named assertions, with no synthetic System Failure in the result bundle:

- `LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesUnownedCandidateWithoutChangingState`: ownership was
  `linkable`, `canConfirmExternalIds` was true, confirmation succeeded instead of refusing, and the persisted match,
  old/new Listings, progress and notification counts changed.
- `LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesOwnedCandidateEvenWithCombineOverride`: the first
  request returned Combine required instead of refusal; `combine: true` succeeded and altered the same persisted state.
- `LocalMatchingUITests/testConflictingRetainedMALShowsRefusalAndKeepsCurrentMatch`: the expected refusal text did not
  exist at line 32 after selecting B. Initial Combine and Change match navigation had succeeded.

`LocalMatchViewModelTests/testRetainedMALRefusalRemainsVisibleWithCandidatesAndNoCombineWarning` passed in that baseline,
showing the existing error-display path already retained candidates and avoided a Combine warning.

The corrected focused gate passed **46 XCTest / 0 Swift Testing** (36 coordinator, 9 view-model, 1 UI), no skips.
Both semantic refusal tests attempt `combine: false` and `true`; compare `works.json`, `local-matches.json` and
`mal-progress-outbox.json` byte for byte; reload all three stores; and verify original alias, A/B indexes, local/old/new
Listing ownership, unchanged old record, local and incumbent progress attribution, another account's progress, and no
new metadata callbacks. Existing introduced-id Change match, same-id reconfirmation, split-owner, unavailable Source,
failed preflight, Combine-consent and Unmatch regressions remain green.

Full `MangaCartaTests`: **1,416 XCTest passed, 6 skipped; 461 Swift Testing definitions passed, 492 parameter-expanded
executions; 0 failed**. Unique test summary: 1,877 passed, 6 skipped; device executions: 1,908 passed, 6 skipped. Framework
counts were cross-checked between structured Test Case nodes and XCTest-dot versus Swift-Testing-slash/global run-log
identifiers. The six unchanged opt-in skips are:

- `SimulatorSeedTests/testSeedTheSimulatorInPlace`
- `AppAttestCaptureTests/testCaptureAttestationAndAssertions`
- `TagPairSeedingDiagnostic/testDiagnosticPrintTopPairsFromTheRealStore`
- `WebKitRelaunchSpikeTests/testClearanceSurvivesProcessRelaunchAndStaysIsolated`
- `WebKitRelaunchSpikeTests/testRemoveEverySpikeDataStore`
- `WebKitRelaunchSpikeTests/testSeedClearanceForRelaunch`

The red and full logs contained recovered simulator-launch diagnostics; their structured results contain the actual
counts above, no synthetic System Failure and no runtime warnings. They were not counted as behavioral failures.
Changed-file SwiftLint passed after extracting the refusal-message selection from the existing complexity-limited
confirmation method. The five changed Swift files produced no compiler warnings in the focused or full logs; existing
unrelated actor-isolation/test warnings and AppIntents metadata notices were already present in the red build.
Only Swift 6.0-compatible syntax was introduced; the machine's newer compiler does not itself prove CI compatibility.

## Commands

All commands ran in this child worktree. The existing ignored `Secrets.xcconfig` was checked with `git check-ignore -v`
and never printed or committed. `df -h .` preceded every build; available space stayed above 6 GiB. Mutation builds use
a disposable `xcodebuild` PATH wrapper that prints `df`, exits below 6 GiB (separately below 4 GiB), and appends
`-parallel-testing-enabled YES` before executing the real Xcode binary. Only this lease holder built.

```sh
git fetch origin
git merge --no-edit origin/main
swiftlint lint MangaCarta/Services/WorkStore.swift MangaCarta/Services/LocalMatchingCoordinator.swift MangaCartaTests/LocalMatchingCoordinatorTests.swift MangaCartaTests/LocalMatchViewModelTests.swift MangaCartaUITests/LocalMatchingUITests.swift --quiet

df -h .
xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6-am7" -resultBundlePath "$PWD/.verification-lm6-am7/red.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesUnownedCandidateWithoutChangingState -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesOwnedCandidateEvenWithCombineOverride -only-testing:MangaCartaTests/LocalMatchViewModelTests/testRetainedMALRefusalRemainsVisibleWithCandidatesAndNoCombineWarning -only-testing:MangaCartaUITests/LocalMatchingUITests/testConflictingRetainedMALShowsRefusalAndKeepsCurrentMatch > .verification-lm6-am7/red.log 2>&1

df -h .
xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6-am7" -resultBundlePath "$PWD/.verification-lm6-am7/focused.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests -only-testing:MangaCartaTests/LocalMatchViewModelTests -only-testing:MangaCartaUITests/LocalMatchingUITests/testConflictingRetainedMALShowsRefusalAndKeepsCurrentMatch > .verification-lm6-am7/focused.log 2>&1

df -h .
xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6-am7" -resultBundlePath "$PWD/.verification-lm6-am7/full.xcresult" test -only-testing:MangaCartaTests > .verification-lm6-am7/full.log 2>&1

python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice6-retained-id-mutations.json --check
python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice6-turn1-mutations.json --check
PATH="$PWD/.verification-lm6-am7/bin:$PATH" python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice6-retained-id-mutations.json --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' --derived-data "$PWD/.derivedData-lm6-am7" --keep-logs --report docs/superpowers/specs/local-matching-slice6-retained-id-mutations.md > .verification-lm6-am7/mutations.log 2>&1
```

Structured proof was inspected using `xcrun xcresulttool get test-results summary`, `tests` and `test-details` with
`--path <bundle> --compact` and the exact named `--test-id`. The screenshot was exported with `xcrun xcresulttool export
attachments --path .verification-lm6-am7/focused.xcresult --test-id 'LocalMatchingUITests/testConflictingRetainedMALShowsRefusalAndKeepsCurrentMatch()' --output-path .verification-lm6-am7/ui-attachments`.

The disposable mutation-build wrapper was:

```sh
#!/bin/sh
available_kib=$(df -k "$PWD" | awk 'NR==2 {print $4}')
df -h "$PWD"
if [ "$available_kib" -lt 4194304 ]; then
    echo 'STOP: below 4 GiB; report to coordinator.' >&2
    exit 94
fi
if [ "$available_kib" -lt 6291456 ]; then
    echo 'STOP: below 6 GiB; coordinator permission required.' >&2
    exit 93
fi
exec /Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild "$@" -parallel-testing-enabled YES
```

It lived at `.verification-lm6-am7/bin/xcodebuild` and was made executable with `chmod +x`.

## Mutation proof

The [printed mutation table and assertion audit](local-matching-slice6-retained-id-mutations.md) record **5 KILLED,
0 SURVIVED, 0 ERROR, 0 equivalent**. R1–R4 ran together with a green two-test baseline. R5 was then added to the reusable
configuration and ran separately with its own green introduced-id Change match baseline. Each failure was inspected
for an actual named assertion and no infrastructure failure. The timing mutant returned the right refusal but changed
persisted Listing/progress state; the Combine-override mutant returned success; the introduced-id mutant wrongly
refused a legitimate change. These are independent behavioral predicates, not compilation-only kills.

```sh
python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice6-retained-id-mutations.json --check
PATH="$PWD/.verification-lm6-am7/bin:$PATH" python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice6-retained-id-mutations.json --only R5 --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' --derived-data "$PWD/.derivedData-lm6-am7" --keep-logs --report .verification-lm6-am7/mutation-r5.md > .verification-lm6-am7/mutation-r5.log 2>&1

df -h .
xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6-am7" -resultBundlePath "$PWD/.verification-lm6-am7/restored.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests -only-testing:MangaCartaTests/LocalMatchViewModelTests -only-testing:MangaCartaUITests/LocalMatchingUITests > .verification-lm6-am7/restored.log 2>&1
```

## Final restored gate and build

After all five mutations, both production files matched their committed source byte for byte. The restored gate
passed **48 XCTest / 0 Swift Testing, 0 skipped, 0 failed**: 36 coordinator, 9 view-model and all 3 local-matching UI
tests, including the existing irreversible-Combine and accessible Unmatch flows. The final standalone build succeeded
with **0 errors, 0 warnings, 0 analyzer warnings** in structured build results. Changed-file SwiftLint and
`git diff --check` passed again. No production changes followed the passing full-unit run.

[Compact structured proof](local-matching-slice6-retained-id-proof.json) preserves the red, focused, full and restored
summaries, source hashes, build result, and one actual named assertion with source location per mutation.

```sh
df -h .
xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6-am7" -resultBundlePath "$PWD/.verification-lm6-am7/build.xcresult" build > .verification-lm6-am7/build.log 2>&1
xcrun xcresulttool get build-results --path .verification-lm6-am7/build.xcresult --compact
swiftlint lint MangaCarta/Services/WorkStore.swift MangaCarta/Services/LocalMatchingCoordinator.swift MangaCartaTests/LocalMatchingCoordinatorTests.swift MangaCartaTests/LocalMatchViewModelTests.swift MangaCartaUITests/LocalMatchingUITests.swift --quiet
git diff --check
```

## Cleanup and lease release

After preserving this report, the printed mutation table/audit, compact structured proof and refusal screenshot,
verified there were no running `xcodebuild`, `xctest`, mutation or UI-test runner processes. Removed only these own
output directories, using an explicit checked path list (directories only, no symlinks):

- `/Users/eliasmagdaleno/orca/workspaces/Manga-Reader/lm6-verify/.derivedData-lm6-am7` — 347 MiB.
- `/Users/eliasmagdaleno/orca/workspaces/Manga-Reader/lm6-verify/.verification-lm6-am7` — 119 MiB, including own raw logs and xcresults.
- `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-15y6e8xc` — 194 MiB, R1–R4 scratch.
- `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-_cxgujm8` — 49 MiB, R5 scratch.

Post-cleanup `df -k .`: **16,826,028 KiB available** (`df -h .`: **16 GiB**). No running tests; no simulator, worktree,
session, handoff, main checkout or pushed branch was deleted or changed. The exclusive lease is released with the
worker completion report. Coordinator review of the turn-1 fix and proposed refusal wording remains; turns 2/3 are
separate assignments.
