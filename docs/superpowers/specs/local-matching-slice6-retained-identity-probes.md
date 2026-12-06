# Slice 6 turn 1: retained incumbent identity probes

Resolution: [Amendment 7 correction and proof](local-matching-slice6-retained-id-verification.md). The investigation below is the historical red baseline before the owner decision.

Review follow-up against `91e2dc5` on `eliasmagdaleno/lm6-verify`, 2026-12-04.
**Both focused probes reproduce a persisted identity mismatch. Turn 1 still has an
owner product gate.** No production code or design decision was changed.

## Observed results

Both probes first Combine a local Work into an incumbent whose MAL id A predates
confirmation. The confirmed record's `introducedMalID` is nil, so Amendment 2's
undo correctly retains A. Neither probe supplies a remote Listing.

| Probe | Request and returned result | Persisted state after reloading stores |
| --- | --- | --- |
| `testProbeChangeMatchAfterCombineToUnownedIDKeepsWorkAndRecordConsistent` | Current incumbent A=801; request unowned B=802; returns `.confirmed(incumbentA)` | Work MAL=801; confirmed record MAL=802; local alias still resolves to A; no Work owns B=802. |
| `testProbeChangeMatchAfterCombineToOwnedIDKeepsWorkAndRecordConsistent` | Current incumbent A=803; B=804 belongs to another Work; first returns `.combineRequired(incumbentB)` without changing the record; approval with `combine: true` returns `.confirmed(incumbentA)` | Work A still has MAL=803; its confirmed record says MAL=804; B's Work remains separate and owns MAL=804; local alias still resolves to A. |

All observational checks above passed. Each probe then asserts only the consistency
invariant that a successful confirmation's persisted Work MAL id agrees with its
confirmed record MAL id. Those two assertions failed:

- `LocalMatchingCoordinatorTests/testProbeChangeMatchAfterCombineToUnownedIDKeepsWorkAndRecordConsistent()`:
  `XCTAssertEqual failed: ("Optional(801)") is not equal to ("Optional(802)")`.
- `LocalMatchingCoordinatorTests/testProbeChangeMatchAfterCombineToOwnedIDKeepsWorkAndRecordConsistent()`:
  `XCTAssertEqual failed: ("Optional(803)") is not equal to ("Optional(804)")`.

`xcresulttool` summary: **0 XCTest passed, 2 XCTest failed, 0 skipped; 0 Swift Testing**.
The command returned 65. The result bundle contains exactly these two named
assertion failures, no synthetic System Failures and no runtime warnings. SwiftLint
on the changed test file passed with no output. No full-suite or mutation run was
performed under this probe-only lease.

## Mechanism and unresolved decision

`confirmationPreflight` preserves the incumbent's A in its projected local Work,
because A was not introduced by the old match. It still allows B: `canMerge` checks
Listing-removal conflicts, not incompatible MAL values. For the owned-B case it
predicts B's Work as the survivor and obtains Combine approval.

`confirmExternalIds` then calls `absorb`, whose first-wins union keeps A. With no
other new id or title, the union changes nothing, so `absorb` returns before
reindexing or merging. Confirmation nevertheless saves the requested B in the
record and reports success for A's Work. The mismatch persists across reload.

The conflicting requirements live in the [design](2026-11-09-local-library-matching-design.md):

- [Amendment 2](2026-11-09-local-library-matching-design.md#amendment-2-2026-11-27)
  says Unmatch removes only ids introduced by confirmation, and an incumbent keeps
  every id it already held so its metadata and sync remain available.
- [Amendment 6 point 4](2026-11-09-local-library-matching-design.md#amendment-6-2026-12-01)
  identifies keeping the old id while the record names a different new id as the
  Change match bug, and requires undo using Amendment 2's rules before writing the
  new confirmation.

When A predates confirmation, that undo cannot remove A. The design does not settle
what Change match to B should do in this case. **The owner must decide whether
preserving incumbent identity prevents this change, or whether this action may
replace that identity, including its effect when B already has a different owner.**
No refusal, replacement, redirect, or merge behavior has been implemented or chosen
by these probes. The intentionally red probe assertions must be reconciled with the
owner's recorded decision before turn 1 is approved.

## Exact commands

Run from the child worktree; the existing ignored Secrets file was retained.
`df -h .` showed 19 GiB before the build, above all disk thresholds.

```sh
git check-ignore -v Secrets.xcconfig
swiftlint lint MangaCartaTests/LocalMatchingCoordinatorTests.swift --quiet
df -h .
xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -parallel-testing-enabled YES -derivedDataPath "$PWD/.derivedData-lm6-retained-id" -resultBundlePath "$PWD/.verification-lm6-retained-id/probes.xcresult" test -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testProbeChangeMatchAfterCombineToUnownedIDKeepsWorkAndRecordConsistent -only-testing:MangaCartaTests/LocalMatchingCoordinatorTests/testProbeChangeMatchAfterCombineToOwnedIDKeepsWorkAndRecordConsistent > .verification-lm6-retained-id/probes.log 2>&1
xcrun xcresulttool get test-results summary --path .verification-lm6-retained-id/probes.xcresult --compact
xcrun xcresulttool get test-results tests --path .verification-lm6-retained-id/probes.xcresult --compact
```

## Cleanup

After preserving the observed states, exact commands and both assertion messages
above, removed only this probe's output directories:

- `/Users/eliasmagdaleno/orca/workspaces/Manga-Reader/lm6-verify/.derivedData-lm6-retained-id` (363 MiB).
- `/Users/eliasmagdaleno/orca/workspaces/Manga-Reader/lm6-verify/.verification-lm6-retained-id` (51 MiB), including the raw log and xcresult bundle.

Post-cleanup `df -k .` reported **20,437,424 KiB available** (`df -h .`: 19 GiB).
No `xcodebuild`, `xctest`, or MangaCarta test-app process was running. No simulator,
worktree, session, handoff, production file or pushed branch was modified or deleted;
the exclusive probe lease is released with this report.
