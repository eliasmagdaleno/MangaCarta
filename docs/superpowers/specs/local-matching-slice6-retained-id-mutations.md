| id | description | result | killed by |
|---|---|---|---|
| R1 | bypass the retained MAL conflict predicate | KILLED | `LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesOwnedCandidateEvenWithCombineOverride()` +1 more |
| R2 | check retained MAL conflict only after undo has already mutated Listing and progress state | KILLED | `LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesOwnedCandidateEvenWithCombineOverride()` +1 more |
| R3 | allow explicit Combine to override retained incumbent MAL identity | KILLED | `LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesOwnedCandidateEvenWithCombineOverride()` |
| R4 | present a retained identity conflict Listing as selectable despite confirmation refusal | KILLED | `LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesOwnedCandidateEvenWithCombineOverride()` +1 more |

4 killed, 0 survived, 0 equivalent, 0 error (of 4).
1 killed, 0 survived, 0 equivalent, 0 error (of 1).

## Independent assertion audit

Reusable [configuration](local-matching-slice6-retained-id-mutations.json); correction and full commands in the
[verification report](local-matching-slice6-retained-id-verification.md). **5 KILLED, 0 SURVIVED, 0 ERROR, 0 equivalent.**
R1–R4 ran together; R5 was added afterward and ran with its own green baseline. Both baselines and every mutation
used the current `scripts/mutate.py` from merged main, explicit destination/derived data and `--keep-logs`.

Each xcresult summary and test detail was independently inspected before accepting the kill. All failures below are
real XCTest assertions; no mutation bundle contains a synthetic System Failure or runtime warning. The two retained-id
tests are `LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesUnownedCandidateWithoutChangingState()` and
`LocalMatchingCoordinatorTests/testRetainedIncumbentMALRefusesOwnedCandidateEvenWithCombineOverride()`.

| Mutation | Actual named assertion proof |
| --- | --- |
| R1 | Both retained-id tests failed. Owned case line 68 returned `combineRequired` and then `confirmed` instead of the exact refusal; line 71 also detected persisted state changes. |
| R2 | Both retained-id tests failed. Owned case line 71: persisted data `[796 bytes, 296 bytes, 450 bytes]` differed from `[767 bytes, 296 bytes, 805 bytes]`, even though the returned refusal remained correct. This proves refusal must precede undo. |
| R3 | Owned retained-id test line 68 returned `confirmed` instead of the exact refusal when `combine: true`; line 71 detected persisted changes. |
| R4 | Both retained-id tests line 62: `XCTAssertNotEqual failed: ("linkable") is equal to ("linkable")`. Confirmation still refused; the test independently catches ownership disagreement. |
| R5 | `LocalMatchingCoordinatorTests/testChangeMatchToIncumbentReplacesIntroducedIDsAndIndexes()` line 125 returned the retained-id failure instead of `confirmed`; line 127 kept MAL/AniList `602/702` instead of `603/703`. This guards the legitimate introduced-id exception. |

The prior [17 turn-1 mutation results](local-matching-slice6-turn1-mutations.md) remain historical proof from the earlier
correction; they were not rerun here. Their complete configuration was checked with current `mutate.py --check` and
all 17 exact edits still match once. All previous regression tests passed in the new full-unit gate.
