| id | description | result | killed by |
|---|---|---|---|
| T1 | allow unsigned refresh after a key is bound | KILLED | `RepositoryTrustTests/testBoundRepositoryRefusesFormat1OnRefreshChangeURLAndReAdd()` |
| T2 | allow unsigned Change URL after a key is bound | KILLED | `RepositoryTrustTests/testBoundRepositoryRefusesFormat1OnRefreshChangeURLAndReAdd()` |
| T3 | allow unsigned re-add after a key is bound | KILLED | `RepositoryTrustTests/testBoundRepositoryRefusesFormat1OnRefreshChangeURLAndReAdd()` |
| T4 | clear the trusted key on removal | KILLED | `RepositoryTrustTests/testRemovedRepositoryKeepsItsBoundKey()` |
| T5 | treat the same address as a new address | KILLED | `RepositoryTrustTests/testChangeURLToSameAddressIsNotATrustPrompt()` |
| T6 | skip key already in use | KILLED | `RepositoryTrustTests/testKeyBoundToAnotherRepositoryIsRefused()` +2 more |
| T7 | refuse an equal signed sequence | KILLED | `RepositoryTrustTests/testOlderSequenceIsRefusedAndEqualIsAccepted()` |
| T8 | reset the sequence on rotation | KILLED | `RepositoryKeyRotationTests/testOneStepRotationMovesPinAndNoticeInOneCommit()` |
| T9 | accept a rotation leading to a different key | KILLED | `RepositoryIndexSignatureTests/testEveryRotationRuleNamesItsPath()` |
| T10 | save the new pin without the rotation notice | KILLED | `RepositoryKeyRotationTests/testOneStepRotationMovesPinAndNoticeInOneCommit()` |
| T11 | default trust handler accepts | KILLED | `RepositoryTrustTests/testDefaultTrustHandlerDeclines()` |
| T12 | skip record re-read after sheet acceptance | KILLED | `RepositoryTrustTests/testRecordChangedWhileSheetIsOpenAbandonsTheTrust()` |
| T13 | accept an older sequence during rotation | KILLED | `RepositoryKeyRotationTests/testUnsignedConflictingBackwardAndTwoHopRotationsAreRefused()` |
| T14 | allow refresh to ask about an unannounced key swap | KILLED | `RepositoryTrustTests/testDifferentKeyAtBoundURLIsRefusedWithoutAsking()` |
| T15 | ignore a trust decline | KILLED | `RepositoryTrustTests/testDeclinePersistsNothing()` |
| T16 | acknowledgement does not persist | KILLED | `RepositoryKeyRotationTests/testRotationNoticeSurvivesRelaunchUntilAcknowledged()` |

16 killed, 0 survived, 0 equivalent, 0 error (of 16).
