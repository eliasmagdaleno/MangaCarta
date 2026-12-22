| id | description | result | killed by |
|---|---|---|---|
| K1 | 18 must be adult | KILLED | `ServerSourceTests/komgaNativeAgeRating(age:)` |
| K2 | unreadable must fail closed | KILLED | `KomgaRatingTests/oversizedAndFailures()` +1 more |
| K3 | switch on must skip native lookups | KILLED | `KomgaListingTests/homeSwitchOffClearsUncheckedResultsAndNoticeOnReload()` +1 more |

| K4 | feed identity required | KILLED | `KomgaListingTests/identityMustMatchOneFeedAuthor()` +1 more |

| K5 | native failures must not sign out | KILLED | `ServerTransportTests/nativeRatingFailuresNeverRequireSignIn()` |
| R1 | category reappearance must preserve loaded pages | KILLED | `DiscoveryReviewTests/categoryReappearancePreservesPagesAndPolicyChangeDropsSeeds()` |

| R2 | same-policy Home refresh must retain rails | KILLED | `DiscoveryReviewTests/homeRefreshKeepsExistingRailsEvenWhenItFails()` |

| R2b | Home policy change must clear unchecked rails | KILLED | `KomgaListingTests/homeSwitchOffClearsUncheckedResultsAndNoticeOnReload()` |
| R5 | native rating batch ceiling is four | KILLED | `KomgaListingTests/cancellingRatingBatchCancelsEveryOutstandingLookup()` +1 more |
| R5b | native ratings complete out of order but feed order survives | KILLED | `KomgaListingTests/filteredOffsetsCountFeedEntriesAndDuplicateSeriesLookUpOnce()` +2 more |
| R6 | missing native address is unreadable | KILLED | `KomgaListingTests/komgaSeriesWithoutNativeAddressIsHidden()` |

11 killed, 0 survived, 0 equivalent, 0 error (of 11).

K3 and K4 were refreshed for the batch prefetch implementation and rerun; R1 and R2 were rerun after strengthening the multi-page and all-rail assertions. Each row records its latest execution.
