# Slice 6, turn 2 mutation plan

The configuration is `local-matching-slice6-turn2-mutations.json`. Static matching is prepared; execution and result-bundle assertion auditing are pending the exclusive simulator lease. The mutation runner's `--check` currently refuses because its Swift target file is modified in this worktree, so no mutation run has started.

| ID | Regression | Expected named assertion |
|---|---|---|
| S1 | A result with a different MAL id is offered | `testReadingSourcesFilterMALAndLeaveEveryCopyUnselected`: exactly two rows remain, with same-id and idless values; the different-id result is absent. |
| S2 | Explicitly selected Listing is not retained for confirmation | `testChosenListingSurvivesCombineWarningAndApproval`: both pre-Combine and Combine confirmations receive the selected Listing. |
| S3 | The initial Skip confirmation passes a selected Listing | `testSkipConfirmsIdsOnlyEvenAfterCopyWasSelected`: the initial confirmation receives nil. |
| S4 | Combine drops the selected Listing | `testChosenListingSurvivesCombineWarningAndApproval`: confirmation values preserve the selected Listing across the warning. |
| S5 | A Listing owned by another Work is enabled | `testOwnershipRowsStayVisibleDisabledWithSpecificReasons`: ownership reasons remain visible and every row is disabled. |
| S6 | The view model accepts direct selection of a disabled Listing | `testOwnershipRowsStayVisibleDisabledWithSpecificReasons`: attempts to select owned, linked, and retained-conflict rows leave selection nil and make no confirmation. |
| S7 | A late search completion repopulates rows after Skip or candidate change | `testSkipDuringPendingSearchIgnoresLateCompletion`: the continuation completes after Skip and source rows remain empty. |
| S8 | Combine reuses a visually selected Listing after Skip | `testSkipThenCombineKeepsRemoteListingNil`: initial Skip receives nil and the approved Combine call also receives nil. |
| S9 | The sheet drops the selected Listing before coordinator confirmation | `LocalMatchingUITests/testReadingSourceSelectsSameMALCopyExplicitly`: after explicit copy selection and confirmation, detail metadata shows `Reading source: Fixture Source`. |

The new UI test verifies source-step labels, no preselection, accessibility audit, explicit selection, the successful confirmation screen, and the linked Source shown in detail metadata. Turn 3's Read-on integration test still needs to cover navigation and relaunch restoration.
