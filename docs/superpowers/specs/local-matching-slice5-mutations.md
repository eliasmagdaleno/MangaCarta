| id | description | result | killed by |
|---|---|---|---|
| H1 | remove the local provenance gate from completion emission | KILLED | `MALProgressCoordinatorTests/testUnnumberedLocalOneLeavesReadyAndDeferredOutboxesEmpty()` |
| H2 | let unnumbered local labels contribute read ordinals | KILLED | `WorkSourcesCoordinatorMigrateTests/testCombinedListingsShareDistinctNumericOrdinalsBothWays()` +1 more |
| H3 | remove the target chapter provenance gate from isRead | KILLED | `WorkSourcesCoordinatorMigrateTests/testCombinedListingsShareDistinctNumericOrdinalsBothWays()` +2 more |
| H4 | remove the target chapter provenance gate from entry lookup | KILLED | `WorkSourcesCoordinatorMigrateTests/testUnnumberedLocalChapterDoesNotBorrowOrClearRemoteOrdinal()` |
| H5 | remove the target chapter provenance gate from markUnread ordinal clearing | KILLED | `WorkSourcesCoordinatorMigrateTests/testUnnumberedLocalChapterDoesNotBorrowOrClearRemoteOrdinal()` |
| H6 | invert the local-source identity check | KILLED | `WorkSourcesCoordinatorMigrateTests/testCombinedListingsShareDistinctNumericOrdinalsBothWays()` +2 more |
| L1 | invert the authoritative chapter predicate | KILLED | `LocalImportSlice2Tests/snapshotIsReadyAtConstruction()` +5 more |
| L2 | drop the single-chapter requirement | KILLED | `LocalImportSlice2Tests/multiChapterNumberMatchingFirstIndexIsUnnumbered()` |
| L3 | drop the displayed-label-equals-ComicInfo-Number requirement | KILLED | `LocalImportSlice2Tests/nonSeriesNumberDifferentFromIndexIsUnnumbered()` +1 more |
| L4 | skip the snapshot refresh after CBZ import | KILLED | `LocalImportSlice2Tests/snapshotRefreshesAfterImportAndDelete()` |
| L5 | skip the snapshot refresh after delete | KILLED | `LocalImportSlice2Tests/snapshotRefreshesAfterImportAndDelete()` |
| L6 | skip the construction-time snapshot fill | KILLED | `LocalImportSlice2Tests/snapshotIsReadyAtConstruction()` |

12 killed, 0 survived, 0 equivalent, 0 error (of 12).
