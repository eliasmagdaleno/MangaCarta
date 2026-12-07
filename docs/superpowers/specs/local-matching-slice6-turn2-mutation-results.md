| id | description | result | killed by |
|---|---|---|---|
| S1 | offer search results with a different MAL id | KILLED | `LocalMatchViewModelTests/testReadingSourcesFilterMALAndLeaveEveryCopyUnselected()` |
| S2 | make an explicitly selected copy impossible to confirm | KILLED | `LocalMatchViewModelTests/testChosenListingSurvivesCombineWarningAndApproval()` |
| S3 | let the initial Skip confirmation pass a selected remote Listing | KILLED | `LocalMatchViewModelTests/testSkipConfirmsIdsOnlyEvenAfterCopyWasSelected()` |
| S4 | drop the selected Listing when approving Combine | KILLED | `LocalMatchViewModelTests/testChosenListingSurvivesCombineWarningAndApproval()` |
| S5 | enable a Listing owned by another Work | KILLED | `LocalMatchViewModelTests/testOwnershipRowsStayVisibleDisabledWithSpecificReasons()` |
| S6 | allow direct selection of disabled ownership rows | KILLED | `LocalMatchViewModelTests/testOwnershipRowsStayVisibleDisabledWithSpecificReasons()` |
| S7 | apply late source search results after Skip or candidate change | KILLED | `LocalMatchViewModelTests/testSkipDuringPendingSearchIgnoresLateCompletion()` |
| S8 | make Combine reuse a visually selected Listing after Skip | KILLED | `LocalMatchViewModelTests/testSkipThenCombineKeepsRemoteListingNil()` |
| S9 | drop the selected Listing in sheet-to-coordinator wiring | KILLED | `LocalMatchingUITests/testReadingSourceSelectsSameMALCopyExplicitly()` |
| S10 | leave retained MAL refusal status offscreen after confirmation | KILLED | `LocalMatchingUITests/testRetainedMALRefusalScrollsIntoViewAutomatically()` |

10 killed, 0 survived, 0 equivalent, 0 error (of 10).

The full 10-mutant run and final S9/S10 rerun were reported green in the original run output. Those native summaries, test trees, and per-mutant failure logs were removed during validation cleanup without preservation; the retained evidence therefore supports the reported mutation outcomes and selectors, but does not preserve native assertion failure records. The source-level guard mapping is: S8, `MangaCartaTests/LocalMatchViewModelTests.swift:412-414` checks two confirmation values and asserts both remote Listings are nil; S9, `MangaCartaUITests/LocalMatchingUITests.swift:184-185` checks the confirmed title and `Reading source: Fixture Source`; S10, `MangaCartaUITests/LocalMatchingUITests.swift:72-78` checks the unique refusal status, its exact label, and automatic hittability without swiping. These are current source locations and assertion mappings, not claims about surviving native failure attachments. One intervening S9/S10 retry reported ERROR because Simulator returned `Busy` while launching the UI test runner; the contemporaneous report says the retry completed with 2/2 killed and 0 errors, but its native proof was not retained.

The remaining UI artifacts are in [the evidence directory](local-matching-slice6-turn2-evidence/); it contains screenshots and the accessibility tree, not xcresult summaries or full test trees. Coordinator confirmed validation cleanup, 15 GiB free, no active build/test processes, and removal of the validation directory. No tests, builds, or simulator commands were run for this correction.
