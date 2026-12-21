# Format 2 slice 4, part B verification

Run on 2026-12-21 on iPhone 17 Pro, iOS 26.5, with parallel testing enabled and isolated derived data.

## Changes and focused tests

- `8a29a25`: adult-elevation regression and registrar fix. The regression failed before the fix (two nil assertions), then passed.
- `a98ff14`: four publication-window tests, Xcode registration through xcp, and mutation manifest.
- `4c5f781`: corrected a mutation that initially failed to compile.

All four publication-window tests passed at once; no publication-path production change was needed. They serve real signed bytes through the production HTTP transport/verifier, installer, registrar and update coordinator. Failed windows retain version 1, its callable Source and script; the next good scheduled fetch applies callable version 2. Immutable versioned paths succeed while the mutable path contains later bytes. The focused run executed all four plus the adult-elevation regression: 5 tests, 0 failures.

## Mutation run

The manifest passed `scripts/mutate.py --check`. Original run, verbatim:

| id | description | result | killed by |
|---|---|---|---|
| S515-1 | Retain status after full uninstall | KILLED | `AutomaticSourceUpdateTests/testStatusClearsOnFullUninstallRemovalAndWithdrawal()` |
| S515-2 | Stop synchronization at a mismatched declaration | KILLED | `AutomaticSourceUpdateTests/testMismatchedDeclarationFailsClosedWithoutBlockingOtherSources()` |
| S515-3 | Consume cooldown after cancellation | KILLED | `AutomaticSourceUpdateTests/testCancelledFetchDoesNotConsumeAutomaticCooldown()` |
| S515-4 | Drop validated instance during publication gap | ERROR: build failed: Etoki/Services/ExtensionSourceRegistrar.swift:83: cannot find 'stored' in scope |  |
| S515-5 | Ignore reader adult elevation during publication mismatch | KILLED | `AutomaticSourceUpdateTests/testMismatchDoesNotIgnoreReaderAdultElevation()` |
| PW-1 | Treat digest mismatch as success | KILLED | `RepositoryPublicationWindowTests/testNewIndexWithOldScriptFailsClosedThenRecovers()` +1 more |
| PW-2 | Drop old listing on failed refresh | KILLED | `RepositoryPublicationWindowTests/testNewIndexWithOldSignatureFailsClosedThenRecovers()` |

6 killed, 0 survived, 0 equivalent, 1 error (of 7).

The original S515-4 mutation referenced a guard binding outside its scope. It was corrected to reject the existing declaration, committed, checked, and run again with `--only S515-4`:

| id | description | result | killed by |
|---|---|---|---|
| S515-4 | Drop validated instance during publication gap | KILLED | `AutomaticSourceUpdateTests/testDeclarationUpdateKeepsActiveSourceInEveryPublication()` |

1 killed, 0 survived, 0 equivalent, 0 error (of 1).

Thus each of the seven mutations has a KILLED result; the original ERROR above remains reported. The three UI mutations are reserved for part C.

## Full unit suite and lint

The full EtokiTests suite ran once: **2,442 tests: 2,435 passed, 6 skipped, 1 failed**. Device-level counts include parameter runs: 2,559 passed, 6 skipped, 1 failed.

The sole failure was the known MALHubResolutionTests/testDeadlineCutsOffSlowSearchWithoutChallenge(): Date().timeIntervalSince(start) < 2 observed **2.6982680559158325 seconds**. No full-suite rerun was performed. Xcode also logged a simulator application-launch diagnostic during the run; the completed result bundle reports only the timing-test failure.

Final SwiftLint: **153 warnings**, no errors (the gate is at most 153).

Artifacts outside the repository:
- Full suite result: /private/tmp/partb-full-unit.xcresult
- Full suite log: /private/tmp/partb-full-unit.log
- Summary: /private/tmp/partb-suite-summary.json
- Initial regression failure: /private/tmp/partb-red.log
- Focused green: /private/tmp/partb-focused.log
- Mutation reports: /private/tmp/partb-mutations.md and /private/tmp/partb-mutation-correction.md
- Final lint: /private/tmp/partb-lint-final.log

No UI work, push, PR, issue changes or external publication. Battery stayed above the thresholds (charging on AC); free disk stayed above 6 GiB. Temporary derived data and the ignored Secrets.xcconfig copy were removed after verification. Part C still owns the UI suite and its three mutations.
