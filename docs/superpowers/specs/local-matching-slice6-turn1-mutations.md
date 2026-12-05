| id | description | result | killed by |
|---|---|---|---|
| C1 | accept an unavailable reading source before undoing the existing match | KILLED | `LocalMatchingCoordinatorTests/testFailedMatchDoesNotPersistPartialIdentity()` +2 more |
| C2 | refuse a linkable confirmation despite a successful projected preflight | KILLED | `LocalMatchingCoordinatorTests/testConfirmAcceptsLinkableListing()` |
| C3 | retain the old remote Listing when changing or removing a match | KILLED | `LocalMatchingCoordinatorTests/testChangeMatchPreflightProjectsRemovalOfPreviousListing()` +3 more |
| C4 | drop read-state attribution for a removed remote Listing | KILLED | `LocalMatchingCoordinatorTests/testChangeMatchRemovesPreviousRemoteListing()` |
| C5 | remove all confirmed MAL ids instead of only introduced ids | KILLED | `LocalMatchingCoordinatorTests/testUnmatchPreservesIncumbentExternalIDAndProgress()` |
| C6 | remove incumbent progress instead of the original local Work's progress | KILLED | `LocalMatchingCoordinatorTests/testReconfirmAfterCombinePreservesOriginalProgressAttributionAcrossReload()` |
| C7 | record a preexisting remote Listing as introduced by this confirmation | KILLED | `LocalMatchingCoordinatorTests/testReconfirmAndUnmatchKeepPredatingLocalIdentityAndListing()` |
| W1 | accept provider ids owned by two different Works | KILLED | `LocalMatchingCoordinatorTests/testChangeMatchWithSplitExternalOwnersRefusesWithoutUndo()` |
| W2 | judge merge refusals before projecting removal of the old remote Listing | KILLED | `LocalMatchingCoordinatorTests/testChangeMatchPreflightProjectsRemovalOfPreviousListing()` |
| W3 | leave stale external-ID indexes behind when removing match-introduced ids | KILLED | `LocalMatchingCoordinatorTests/testChangeMatchToIncumbentReplacesIntroducedIDsAndIndexes()` |
| C8 | combine with an incumbent without obtaining explicit consent | KILLED | `LocalMatchingCoordinatorTests/testChangeMatchFindsIncumbentAfterRemovingOldIdentity()` |
| C9 | lose original local progress attribution when reconfirming after Combine | KILLED | `LocalMatchingCoordinatorTests/testReconfirmAfterCombinePreservesOriginalProgressAttributionAcrossReload()` |
| C10 | ignore the merge refusal when presenting an incumbent Listing as selectable | KILLED | `LocalMatchingCoordinatorTests/testListingOwnershipDisablesIncumbentWhenMergeIsRefused()` |
| W4 | count an old match-introduced MAL id as predating its reconfirmation | KILLED | `LocalMatchingCoordinatorTests/testChangeMatchToSameIdKeepsIntroducedIdsForUnmatch()` |
| W5 | count an old match-introduced AniList id as predating its reconfirmation | KILLED | `LocalMatchingCoordinatorTests/testSameRemoteListingReconfirmationRestoresLinkAndUnmatchProvenance()` |
| C11 | retain an obsolete alias-keyed match record after Change match combines Works | KILLED | `LocalMatchingCoordinatorTests/testChangingMatchIntoIncumbentUnmatchesLatestRecordThroughOriginalAlias()` |
| W6 | clear unrelated Works' external-ID indexes while removing one match | KILLED | `LocalMatchingCoordinatorTests/testUnmatchPreservesUnrelatedIndexesAndIDsDifferentFromRecordedRemoval()` |

17 killed, 0 survived, 0 equivalent, 0 error (of 17).

## Result-bundle assertion audit

All 17 mutation bundles contained named XCTest assertion failures and no synthetic System Failures; the baseline passed all 34 coordinator tests. The table above is the unmodified table printed by scripts/mutate.py; below are every failing test name and a compact assertion sample extracted independently from each xcresult summary.

| id | actual failing tests | first assertion sample |
|---|---|---|
| C1 | `LocalMatchingCoordinatorTests/testFailedMatchDoesNotPersistPartialIdentity()`; `LocalMatchingCoordinatorTests/testRefusedChangeMatchChangesNothing()`; `LocalMatchingCoordinatorTests/testRefusedSourceAndCombineKeepOldListingAndPersistedProgress()` | failed - must not notify |
| C2 | `LocalMatchingCoordinatorTests/testConfirmAcceptsLinkableListing()` | XCTAssertEqual failed: ("failed("Couldn’t link that reading source. Try again.")") is not equal to ("confirmed(MangaCarta.WorkID(raw: CF814CC9-A227-4E |
| C3 | `LocalMatchingCoordinatorTests/testChangeMatchPreflightProjectsRemovalOfPreviousListing()`; `LocalMatchingCoordinatorTests/testChangeMatchRemovesPreviousRemoteListing()`; `LocalMatchingCoordinatorTests/testChangingMatchIntoIncumbentUnmatchesLatestRecordThroughOriginalAlias()`; `LocalMatchingCoordinatorTests/testSameRemoteListingReconfirmationRestoresLinkAndUnmatchProvenance()` | XCTAssertEqual failed: ("confirmed(MangaCarta.WorkID(raw: FA0A0FDD-1156-48D2-BB80-8CC51280A0FE))") is not equal to ("confirmed(MangaCarta.WorkID(raw:  |
| C4 | `LocalMatchingCoordinatorTests/testChangeMatchRemovesPreviousRemoteListing()` | XCTAssertTrue failed |
| C5 | `LocalMatchingCoordinatorTests/testUnmatchPreservesIncumbentExternalIDAndProgress()` | XCTAssertEqual failed: ("nil") is not equal to ("Optional(5)") |
| C6 | `LocalMatchingCoordinatorTests/testReconfirmAfterCombinePreservesOriginalProgressAttributionAcrossReload()` | XCTAssertEqual failed: ("1") is not equal to ("0") |
| C7 | `LocalMatchingCoordinatorTests/testReconfirmAndUnmatchKeepPredatingLocalIdentityAndListing()` | XCTAssertNil failed: "ListingKey(sourceId: "remote", mangaId: "remote")" |
| W1 | `LocalMatchingCoordinatorTests/testChangeMatchWithSplitExternalOwnersRefusesWithoutUndo()` | failed - expected split-owner refusal |
| W2 | `LocalMatchingCoordinatorTests/testChangeMatchPreflightProjectsRemovalOfPreviousListing()` | XCTAssertEqual failed: ("failed("Couldn’t link that reading source. Try again.")") is not equal to ("confirmed(MangaCarta.WorkID(raw: F141DF5B-3735-49 |
| W3 | `LocalMatchingCoordinatorTests/testChangeMatchToIncumbentReplacesIntroducedIDsAndIndexes()` | XCTAssertNil failed: "WorkID(raw: 9B72D0A3-E229-4AE6-8674-E6900A98B19E)" |
| C8 | `LocalMatchingCoordinatorTests/testChangeMatchFindsIncumbentAfterRemovingOldIdentity()` | failed - expected Combine before changing identity |
| C9 | `LocalMatchingCoordinatorTests/testReconfirmAfterCombinePreservesOriginalProgressAttributionAcrossReload()` | XCTAssertEqual failed: ("Optional(MangaCarta.WorkID(raw: 041884E5-42FC-44D2-9676-1B4800060FB6))") is not equal to ("Optional(MangaCarta.WorkID(raw: 35 |
| C10 | `LocalMatchingCoordinatorTests/testListingOwnershipDisablesIncumbentWhenMergeIsRefused()` | XCTAssertEqual failed: ("alreadyLinked") is not equal to ("ownedByOtherWork(title: "incumbent")") |
| W4 | `LocalMatchingCoordinatorTests/testChangeMatchToSameIdKeepsIntroducedIdsForUnmatch()` | XCTAssertEqual failed: ("nil") is not equal to ("Optional(501)") |
| W5 | `LocalMatchingCoordinatorTests/testSameRemoteListingReconfirmationRestoresLinkAndUnmatchProvenance()` | XCTAssertEqual failed: ("nil") is not equal to ("Optional(706)") |
| C11 | `LocalMatchingCoordinatorTests/testChangingMatchIntoIncumbentUnmatchesLatestRecordThroughOriginalAlias()` | XCTAssertNil failed: "WorkID(raw: 5BAB2DF7-9652-43BA-8F21-261FE5E5ECDF)" |
| W6 | `LocalMatchingCoordinatorTests/testUnmatchPreservesUnrelatedIndexesAndIDsDifferentFromRecordedRemoval()` | XCTAssertEqual failed: ("nil") is not equal to ("Optional(MangaCarta.WorkID(raw: F3C7AA4A-9EBB-4693-8E74-A5566C0621CD))") |
