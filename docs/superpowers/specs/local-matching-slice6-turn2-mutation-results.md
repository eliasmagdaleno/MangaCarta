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

The full 10-mutant run passed on the committed target set. After the final toolbar hit-area and candidate-selection synchronization edits, S9 and S10 were rerun against the final sheet/UI tests: both were killed by their named UI tests. One intervening S9/S10 retry reported ERROR because Simulator returned `Busy` while launching the UI test runner; after confirming no active `xcodebuild` or UI runner remained, the retry completed with 2/2 killed and 0 errors. The final S10 mutant failed at the refusal row's `waitForExistence` assertion (line 73): without automatic scrolling, the offscreen refusal row was not exposed to the accessibility query.
