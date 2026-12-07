# Local matching slice 6 final verification

Read on opens the exact confirmed, still-held remote Listing from a Local title. The row derives from the observed Work, match store and injected Source registry; rejected/unmatched/no-record/no-key/removed/unregistered/Local keys cannot authorize it. The destination rechecks availability and uses `Manga.relisted(as:)`, preserving displayed metadata while changing both Listing identity fields. Showing the row does not fetch or mutate identity; tapping uses the normal detail fetch. There is no persistence schema change.

The narrow opening policy follows Amendment 6 point 2: Local pages stay Local and an explicit Read-on honors its passed Listing. Ordinary remote pages still honor the same stored per-Work pin. The production UI test first uses an explicit same-MAL copy through the real sheet/coordinator/store/registry, then proves the chosen Source plus mangaId through returned chapter content, Local stamp/default on return, ordinary remote pin behavior, removal, relaunch and Unmatch. The coordinator test reloads persisted Work/match files (including canonical alias resolution), asserts the exact key and actual Source detail/chapter requests, and verifies unchanged persisted bytes merely from showing/opening. Fixture reuse is opt-in with a unique per-test storage ID; default fixture reset is retained and reuse does not reseed over stored state.

Implementation commits are `29d4fc1`, `7528ea2`, merge `ced2844`, and fixture/selection verification fixes `70b71c5`, `8f122c4`, `e919f03`, `8472d93`, `845c20f`. The exact final tested code head is **`845c20f05bc2766d9c074548b43c00423cbf20f0`**; the evidence commit changes documents/artifacts only. Current origin/main was merged without rebasing before native validation. Production coordinator and WorkStore logic were not changed by turn 3.

## Fresh native gates

All native commands used scheme MangaCarta, destination `platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5`, parallel testing YES, and this worktree's `DerivedData/lm6-final`. Fresh disk checks preceded builds and stayed above the 6 GiB pause threshold.

| Gate | Native outcome |
|---|---|
| Restored coordinator/VM/store focused gate | 63 passed, 0 failed, 0 skipped |
| Full MangaCartaTests target | 1,919 passed definitions, 6 skipped, 0 failed; 1,925 total definitions |
| XCTest portion of full unit target | 1,457 passed, 6 skipped |
| Swift Testing portion | 462 passed definitions; 10 parameterized definitions expand to 41 argument executions; 493 passed executions total |
| Full unit executions across frameworks | 1,950 passed executions, 6 skipped |
| All LocalMatchingUITests | 9 passed, 0 failed, 0 skipped |
| Mutation baseline | 11 passed, 0 failed, 0 skipped |
| Final standalone build | Succeeded |
| Changed-file strict SwiftLint, diff check, both mutation configs `--check` | Passed |

Framework classification uses native test identities cross-referenced to declaring source types and XCTestCase inheritance / Testing import. The native Arguments children supply parameter expansion. Every definition is classified, with no unknown owners. A separate identity-based raw-log cross-check finds exactly 1,457 XCTest and 493 Swift executions plus six skips, agreeing with native device counts; it removes only three timestamped diagnostics that interleaved one stdout identity. It does not infer frameworks from punctuation or count `@Test` annotations. The full native summary/tree, per-case framework mapping, log cross-check and compressed unchanged log are preserved in [compact proof](local-matching-slice6-final-proof.json) and its SHA256 manifest.

The initial merged build failed before running tests because the fixture referenced nonexistent composition defaults (zero tests; not a pass). Earlier UI gates are retained as red: 6 passed/3 failed (incorrect Local return-content expectation), 0 passed/2 failed (fixture Local identity normalization), 1 passed/1 failed (fixture advertised unsupported Home capabilities), and 0 passed/1 failed (ambiguous removal confirmation query). Each failed suite's native summary/tree/assertion details remains in the manifest. Later fixture fixes made the individual pin/removal test and the final full suite pass; no test was skipped or excluded to obtain green. The initial focused retry passed 63 tests. These failures were test harness/fixture issues; service-capacity interruptions are not reported as test failures.

Compiler diagnostics are recorded separately: 61 distinct warnings in unchanged source paths, zero diagnostics in the five changed Swift files, and zero new compiler warnings attributable to this change. Local compiler validation does not establish CI's Xcode 16.4 / Swift 6.0 result; implementation uses compatible syntax and avoids newer isolated-conformance/concurrency features. Live content Sources and physical-device behavior were not exercised.

## Actual mutation proof

All ten turn 2 mutants were rerun alongside all eight turn 3 mutants on the final code. Each has a nonzero native case count, a named intended test failure, actual assertion text and source location, baseline/mutated source SHA256, and tested source head in the [proof JSON](local-matching-slice6-final-proof.json). Zero System Failures, build-error kills, survivors or runner errors were accepted. R4/R5 include actual fetched detail and chapter assertions, while R6/R7 fail through the production navigation UI with a competing registered pin.

| Mutation | Result | Native named failure | Assertion source |
|---|---|---|---|
| S1 — offer search results with a different MAL id | KILLED | `LocalMatchViewModelTests/testReadingSourcesFilterMALAndLeaveEveryCopyUnselected()` | `MangaCartaTests/LocalMatchViewModelTests.swift:196` |
| S2 — make an explicitly selected copy impossible to confirm | KILLED | `LocalMatchViewModelTests/testChosenListingSurvivesCombineWarningAndApproval()` | `MangaCartaTests/LocalMatchViewModelTests.swift:368` |
| S3 — let the initial Skip confirmation pass a selected remote Listing | KILLED | `LocalMatchViewModelTests/testSkipConfirmsIdsOnlyEvenAfterCopyWasSelected()` | `MangaCartaTests/LocalMatchViewModelTests.swift:389` |
| S4 — drop the selected Listing when approving Combine | KILLED | `LocalMatchViewModelTests/testChosenListingSurvivesCombineWarningAndApproval()` | `MangaCartaTests/LocalMatchViewModelTests.swift:371` |
| S5 — enable a Listing owned by another Work | KILLED | `LocalMatchViewModelTests/testOwnershipRowsStayVisibleDisabledWithSpecificReasons()` | `MangaCartaTests/LocalMatchViewModelTests.swift:236` |
| S6 — allow direct selection of disabled ownership rows | KILLED | `LocalMatchViewModelTests/testOwnershipRowsStayVisibleDisabledWithSpecificReasons()` | `MangaCartaTests/LocalMatchViewModelTests.swift:239` |
| S7 — apply late source search results after Skip or candidate change | KILLED | `LocalMatchViewModelTests/testSkipDuringPendingSearchIgnoresLateCompletion()` | `MangaCartaTests/LocalMatchViewModelTests.swift:306` |
| S8 — make Combine reuse a visually selected Listing after Skip | KILLED | `LocalMatchViewModelTests/testSkipThenCombineKeepsRemoteListingNil()` | `MangaCartaTests/LocalMatchViewModelTests.swift:414` |
| S9 — drop the selected Listing in sheet-to-coordinator wiring | KILLED | `LocalMatchingUITests/testReadingSourceSelectsSameMALCopyExplicitly()` | `MangaCartaUITests/LocalMatchingUITests.swift:187` |
| S10 — leave retained MAL refusal status offscreen after confirmation | KILLED | `LocalMatchingUITests/testRetainedMALRefusalScrollsIntoViewAutomatically()` | `MangaCartaUITests/LocalMatchingUITests.swift:73` |
| R1 — allow rejected or unmatched records to authorize a reading copy | KILLED | `LocalMatchingCoordinatorTests/testReadOnRequiresConfirmedRecordRemoteKeyAndCurrentWork()` | `MangaCartaTests/LocalMatchingCoordinatorTests.swift:88` |
| R2 — open a removed copy named only by a stale match record | KILLED | `LocalMatchingCoordinatorTests/testReadOnRouteReloadsExactHeldCopyAndInvalidatesWithoutWrites()` | `MangaCartaTests/LocalMatchingCoordinatorTests.swift:68` |
| R3 — route an unavailable Source through an unrelated registered Source | KILLED | `LocalMatchingCoordinatorTests/testReadOnRouteReloadsExactHeldCopyAndInvalidatesWithoutWrites()` | `MangaCartaTests/LocalMatchingCoordinatorTests.swift:63` |
| R4 — retain the local sourceId while opening the chosen remote mangaId | KILLED | `LocalMatchingCoordinatorTests/testReadOnRouteReloadsExactHeldCopyAndInvalidatesWithoutWrites()` | `MangaCartaTests/LocalMatchingCoordinatorTests.swift:48` |
| R5 — retain the local mangaId while opening the chosen remote sourceId | KILLED | `LocalMatchingCoordinatorTests/testReadOnRouteReloadsExactHeldCopyAndInvalidatesWithoutWrites()` | `MangaCartaTests/LocalMatchingCoordinatorTests.swift:48` |
| R6 — let a shared Work pin redirect the original Local page | KILLED | `LocalMatchingUITests/testReadOnHonorsExactCopyWithCompetingPinAndRemovalUpdatesLocalPage()` | `MangaCartaUITests/LocalMatchingUITests.swift:305` |
| R7 — let a shared Work pin redirect the explicit Read-on destination | KILLED | `LocalMatchingUITests/testReadOnHonorsExactCopyWithCompetingPinAndRemovalUpdatesLocalPage()` | `MangaCartaUITests/LocalMatchingUITests.swift:296` |
| R8 — offer a Local Listing as the confirmed remote reading copy | KILLED | `LocalMatchingCoordinatorTests/testReadOnRequiresConfirmedRecordRemoteKeyAndCurrentWork()` | `MangaCartaTests/LocalMatchingCoordinatorTests.swift:97` |

## Reviewed UI artifacts

- [Reading source at AX5](local-matching-slice6-final-evidence/reading-source-ax5.png) and [tree](local-matching-slice6-final-evidence/reading-source-ax5-tree.txt): actual final Reading source screen, largest accessibility content size, labeled Cancel and safe-area Use/Skip actions.
- [Reading source at normal text](local-matching-slice6-final-evidence/reading-source-normal.png) and [tree](local-matching-slice6-final-evidence/reading-source-normal-tree.txt).
- [Exact remote copy](local-matching-slice6-final-evidence/read-on-exact-copy.png) and [tree](local-matching-slice6-final-evidence/read-on-exact-copy-tree.txt): Fixture Source picker and chapter content encoding the exact chosen Source plus mangaId.
- [Returned Local page](local-matching-slice6-final-evidence/returned-local-default.png) and [tree](local-matching-slice6-final-evidence/returned-local-default-tree.txt): plain Local stamp and Read-on row, with no source picker. The Local chapter is near the tab bar; its full name is in the tree and is asserted by the passing test.
- [Unique refusal visible at large text](local-matching-slice6-final-evidence/refusal-visible-xl.png): automatic scroll path, without a corrective swipe after Skip.

Each image was opened and checked against its claimed screen. [Attachment provenance](local-matching-slice6-final-evidence/attachments.json) records the exact native test, original attachment metadata, source head and SHA256. Existing accessibility audit types remain `.all` minus contrast/textClipped, with the prior Combine system alert's dynamicType exception retained. The normal and AX5 Reading source audits and existing refusal/audit paths pass; the Read-on link's stable label and at-least-44-point hit height are asserted in UI.

The old turn 2 image called `reading-source-large-text.png` actually showed Candidates; it is now [candidates-large-text.png](local-matching-slice6-turn2-evidence/candidates-large-text.png), and the [historical report](local-matching-slice6-turn2-evidence.md) states that limit. Historical turn 2 totals (1,889/6, five UI passes and ten kills) remain historical reports: their deleted original native data is not reconstructed by this rerun. The prior reviewed [17 turn 1 mutation kills](local-matching-slice6-turn1-mutations.md) plus [five retained-ID mutation kills](local-matching-slice6-retained-id-mutations.md) remain valid and were not rerun solely for evidence repair; the full unit regression target above passed.

Cleanup verified removal of this worker’s raw result bundles, mutation scratch, derived data and copied secret after compact proof verification. The final check found 15 GiB free and no xcodebuild, xctest, mutation or UI test runner process; the [cleanup record](local-matching-slice6-final-evidence/native/cleanup.json.gz) is included in the proof manifest. The exclusive lease is released in the worker completion after committing this evidence. No push or PR has been opened; coordinator review of the final diff/evidence is required before the single final LM6 PR.
