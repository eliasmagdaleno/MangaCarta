| id | description | result | killed by |
|---|---|---|---|
| LM4-01 | Ambiguous candidates are preselected after results arrive | KILLED | `LocalMatchViewModelTests/testAmbiguousCandidateIsNeverPreselectedAndSelectionClearsOnSearch()` |
| LM4-02 | Cancel on the combine warning confirms the combine instead of leaving it untouched | KILLED | `LocalMatchViewModelTests/testCombineWarningCancelDoesNotWriteAndCombinePassesTrue()` |
| LM4-03 | Combine confirmation is sent without combine true | KILLED | `LocalMatchViewModelTests/testCombineWarningCancelDoesNotWriteAndCombinePassesTrue()` |
| LM4-04 | The Combine warning is replaced rather than passed through from the coordinator | KILLED | `LocalMatchViewModelTests/testCombineWarningCancelDoesNotWriteAndCombinePassesTrue()` |
| LM4-05 | Unmatch writes immediately without waiting for the reader to confirm | KILLED | `LocalMatchingUITests/testMatchSheetIsAccessibleAndUnmatchIsExplicit()` |
| LM4-06 | Composed confirmation pins a linked remote Listing when requesting metadata | KILLED | `MangaDetailRetargetTests/testLocalMatchConfirmationDoesNotPinTheRemoteListing()` |
| LM4-07 | Unavailable Sources are accepted as available | KILLED | `AppCompositionTests/testComposedLocalMatcherRejectsUnavailableSourceAndRequestsQueue()` |
| LM4-08 | Confirmation no longer wakes the metadata upgrade queue | KILLED | `AppCompositionTests/testComposedLocalMatcherRejectsUnavailableSourceAndRequestsQueue()` |
| LM4-09 | An empty resolver result is displayed as matchable results | KILLED | `LocalMatchViewModelTests/testNoResultAndSearchErrorDoNotConfirm()` |
| LM4-10 | A network error writes a match before returning the failed state | KILLED | `LocalMatchViewModelTests/testNoResultAndSearchErrorDoNotConfirm()` |
| LM4-11 | Provider title uses the local spelling that decided the match | KILLED | `LocalMatchViewModelTests/testLocalEvidenceReachesResolverAndDecidingSpellingAndScoreAreRecorded()` |
| LM4-12 | Search again appends all Work evidence instead of using only editor spellings | KILLED | `LocalMatchViewModelTests/testSearchAgainUsesOnlyEditedSpellingsOnWorkCopy()` |
| LM4-13 | Done no longer prevents confirming the same candidate again | KILLED | `LocalMatchViewModelTests/testSuccessfulConfirmationShowsDoneAndCannotConfirmTwice()` |

13 killed, 0 survived, 0 equivalent, 0 error (of 13).
