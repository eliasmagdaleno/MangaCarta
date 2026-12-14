| id | description | result | killed by |
|---|---|---|---|
| F1 | verify re-encoded JSON instead of the received bytes | KILLED | `RepositoryIndexSignatureTests/testSignedIndexVerifiesOverExactServedBytes()` |
| F2 | every signature verifies | KILLED | `RepositoryIndexSignatureTests/testOneChangedByteAnywhereIsRefused()` +1 more |
| F3 | read the sequence before verifying | KILLED | `RepositoryIndexSignatureTests/testBadSignatureReportsSignatureNotParserError()` |
| F4 | accept non-canonical base64 | KILLED | `RepositoryIndexSignatureTests/testMalformedSignaturesAreRefused()` +1 more |
| F5 | drop the small-order key check | KILLED | `RepositoryIndexSignatureTests/testSmallOrderPublicKeysAreRefused()` |
| F6 | compare small-order keys without clearing the sign bit | KILLED | `RepositoryIndexSignatureTests/testSmallOrderPublicKeysAreRefused()` |
| F7 | append .sig after the query | KILLED | `RepositoryIndexSignatureTests/testSignatureURLKeepsQueryAndDropsFragment()` |
| F8 | drop the query from the signature address | KILLED | `RepositoryIndexSignatureTests/testSignatureURLKeepsQueryAndDropsFragment()` |
| F9 | keep the fragment in the signature address | KILLED | `RepositoryIndexSignatureTests/testSignatureURLKeepsQueryAndDropsFragment()` |
| F10 | sign a directory address | KILLED | `RepositoryIndexSignatureTests/testSignatureURLRefusesDirectoryPath()` |
| F11 | accept a redirected signature | KILLED | `RepositoryIndexSignatureTests/testMissingOrRedirectedSignatureRefusesTheIndex()` |
| F12 | remove the streamed byte cap | KILLED | `URLSessionRepositoryTransportTests/testABodyPastTheScriptLimitIsCutOff()` |
| F13 | cap the stream at the script limit itself, losing the real size | KILLED | `URLSessionRepositoryTransportTests/testScriptAtLimitIsAcceptedAndOneByteOverIsRefused()` |
| F14 | swap the two keys in the rotation payload | KILLED | `RepositoryIndexSignatureTests/testRotationPayloadMatchesSharedVector()` |
| F15 | write control characters with uppercase hex | KILLED | `RepositoryIndexSignatureTests/testRotationPayloadEscapesEveryControlCharacter()` |
| F16 | accept a statement that leads to another key | KILLED | `RepositoryIndexSignatureTests/testEveryRotationRuleNamesItsPath()` |
| F17 | accept a statement without a valid signature | KILLED | `RepositoryIndexSignatureTests/testEveryRotationRuleNamesItsPath()` |
| F18 | verify the statement with the new key | KILLED | `RepositoryIndexSignatureTests/testValidRotationStatementsAreCarriedByTheIndex()` |
| F19 | accept two statements for one old key | KILLED | `RepositoryIndexSignatureTests/testEveryRotationRuleNamesItsPath()` |
| F20 | allow nine statements | KILLED | `RepositoryIndexSignatureTests/testEveryRotationRuleNamesItsPath()` |
| F21 | accept an untrimmed reason | KILLED | `RepositoryIndexSignatureTests/testEveryRotationRuleNamesItsPath()` |
| F22 | allow a 201-scalar reason | KILLED | `RepositoryIndexSignatureTests/testEveryRotationRuleNamesItsPath()` |
| F23 | treat sequence as optional | KILLED | `RepositoryIndexSignatureTests/testEveryFormat2RootKeyRuleNamesItsPath()` |
| F24 | let the unsigned parser accept format 2 | KILLED | `RepositoryIndexValidatorTests/testFormatIsAnIntegerVersionAxisAndOnlyFormatOneIsSupported()` |
| F25 | accept the signed root keys in format 1 | KILLED | `RepositoryFormat1CompatibilityTests/testFormat1RefusalsAreUnchanged()` |
| F26 | turn format 2 on by default | KILLED | `RepositoryFormat1CompatibilityTests/testDefaultTransportStillRefusesFormat2()` |
| F27 | ask for a signature for format 1 too | KILLED | `RepositoryFormat1CompatibilityTests/testFormat1MakesOneRequestAndHasNoSigning()` |
| F28 | drop the index size limit | KILLED | `RepositoryIndexSignatureTests/testOversizedSignatureAndIndexBodiesAreRefused()` |

28 killed, 0 survived, 0 equivalent, 0 errors (of 28).

F1 first encountered an Xcode test runner infrastructure failure; the required single rerun passed and killed the mutation. Initial log: `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-nd513ppy/02-F1.log`; rerun log: `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-f90u0m9i/02-F1.log`.
