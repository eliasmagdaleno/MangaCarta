# Repository format 2, slice 2 — local proof

Date: 2026-12-14. Tested code revision: `23be7521113f902efb8ca975eb1d0f7965b5e82f`.
Requirements: [plan, Slice 2 and §5.2](../plans/2026-12-09-repository-format-2.md).

## Environment and commands

Xcode 27.2 (27B52), iPhone 17 Pro simulator, iOS 26.5, device
`ADDAB2F8-38C7-4D44-97EA-4E98281CF691`. Every build/test used
`-destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5'`,
`-derivedDataPath ./DerivedData`, `caffeinate -is`, and default enabled parallel testing.
Disk and battery were checked before runs; the mutation runner's internal builds also used
a local guard checking at least 6 GiB free and at least 20% battery when not on AC.

Focused unit types: `RepositoryTrustTests`, `RepositoryKeyRotationTests`,
`RepositorySettingsViewModelTests`, `LiveUITestRepositoryInstallTests`,
`ExtensionInstallerTests`, `RepositoryIndexSignatureTests`, and
`RepositoryFormat1CompatibilityTests`.

```sh
xcodebuild -scheme MangaCarta \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -derivedDataPath ./DerivedData test -only-testing:MangaCartaTests

xcodebuild -scheme MangaCarta \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -derivedDataPath ./DerivedData test -only-testing:MangaCartaUITests/RepositorySettingsUITests

python3 -I scripts/mutate.py \
  docs/superpowers/specs/repository-format-2-slice-2-mutations.json \
  --keep-logs --derived-data ./DerivedData \
  --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  --report docs/superpowers/specs/repository-format-2-slice-2-mutations.md
```

The displayed commands omit the outer `caffeinate -is` and the temporary guard's PATH prefix.

## Results

| Run | Passed | Skipped | Failed |
|---|---:|---:|---:|
| Focused unit types, before final regression | 110 | 0 | 0 |
| Full `MangaCartaTests`, final code | 2,159 | 6 | 0 |
| `RepositorySettingsUITests` | 7 | 0 | 1 |
| Isolated rerun of the failed Referer UI test | 0 | 0 | 1 |

The unresolved UI failure is
`RepositorySettingsUITests.testLongCombinedRefererDisclosureAtAX5CanBeReadDeclinedAndAccepted`,
at its existing `performAccessibilityAudit(for: .dynamicType)` call. Both runs report:
“Failed to get screenshot: Failed to create screenshot. Rendering screen failed.”
The initial class run and its isolated rerun both exited 65. This is retained as a red local
proof result; no claim is made that it passes on the base revision.

The new `testSignedRepositoryTrustSheetAtLargestTextSize` passed. It opens the real trust
sheet through the signed debug fixture, checks the full fingerprint accessibility label,
scrolls to Copy and Trust at AX5, checks their minimum 44-point heights, and accepts the key.
The sheet uses the Ink & Seal colors, semantic type styles, a serif title and a monospaced
fingerprint. Name, typed URL, fingerprint, full-fingerprint copy, the no-review explanation,
Trust and Cancel all live in a scroll view. Closing the sheet answers false. The repository
row displays persisted previous/current fingerprints and acceptance date until dismissal.

`swiftlint lint --quiet` produced no `error:` lines. `git diff --check` passed.

## TDD and review

Observed failing runs for the decision table, installer trust behavior, rotation persistence,
the trust handle, and the signed largest-text UI fixture before their implementations passed.
Author self-review found a retained-identity edge case: remove, add as new, move, then reconnect
could bind one key to two active identities. The regression first failed with two active
repositories, then passed after the other-active-key check was applied to reconnects too.
The full unit suite above ran after that fix. No helper reviewers were used, as dispatched.

No functional deviation from the slice's trust rules. The existing debug Settings fixture and
UI class were extended to verify the required layout, including a launch-flag connection in
`MangaCartaApp.swift`. No published repository index or engines-repository file was changed.

## Mutation proof and restoration

[Manifest](repository-format-2-slice-2-mutations.json) ·
[Full result table](repository-format-2-slice-2-mutations.md)

Baseline green; **16 killed, 0 survived, 0 equivalent, 0 error**. All 16 run logs were inspected
for named XCTest failures: expectation failures, equality failures, an unwrap failure, or the
unexpected older-sequence refusal in T7. No kill was a build failure or a SystemFailures result.
T6 failed all three duplicate-key tests, including the concurrent-sheet claim and retained-ID
reconnect regression.

After the runner restored the files, application/test/project sources matched the tested
commit byte-for-byte, and `mutate-journal.json` was absent. The raw DerivedData, mutation logs,
and local checkpoint are disposable after this compact record and the result table are saved.
