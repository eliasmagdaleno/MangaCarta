| id | description | result | killed by |
|---|---|---|---|
| MK01 | Popular parses the wrong section instead of finite Hot Manga | KILLED | `MangaKatanaEngineTests/testPopularIsFiniteHotMangaInSiteOrder()` |
| MK02 | Reverse inline reader page order | KILLED | `MangaKatanaEngineTests/testRealPagesPreserveInlineArrayOrderAndHaveNoHeaders()` |
| MK03 | Cursor retains the previous row offset | KILLED | `MangaKatanaEngineTests/testRequestedLimitPagingAcrossShortSitePagesHasNoGaps()` |
| MK04 | Ignore cursor row offset when slicing a site page | KILLED | `MangaKatanaEngineTests/testRequestedLimitPagingAcrossShortSitePagesHasNoGaps()` |
| MK05 | Short site page incorrectly exhausts the feed | KILLED | `MangaKatanaEngineTests/testRequestedLimitPagingAcrossShortSitePagesHasNoGaps()` |
| MK06 | Cursor checksum is unchecked | KILLED | `MangaKatanaEngineTests/testCursorIsBoundToQueryOperationAndChecksum()` |
| MK07 | Cursor no longer binds to exact search query | KILLED | `MangaKatanaEngineTests/testCursorIsBoundToQueryOperationAndChecksum()` |
| MK08 | Latest uses a Listing ID as its chapter identity | KILLED | `MangaKatanaEngineTests/testLatestAndNewTitlesUseDistinctRealFeedsAndChapterIDs()` |
| MK09 | Latest requests the new-title endpoint | KILLED | `MangaKatanaEngineTests/testLatestAndNewTitlesUseDistinctRealFeedsAndChapterIDs()` |
| MK10 | Later-page 404 is treated as HTTP failure | KILLED | `MangaKatanaEngineTests/testCapturedEmptySearchAndLater404Terminate()` |
| MK11 | Empty page continues the feed | KILLED | `MangaKatanaEngineTests/testEmptyPageTerminatesWithoutAnotherRequest()` |
| MK12 | Truncated literal page list is silently accepted | KILLED | `MangaKatanaEngineTests/testMalformedAndExecutablePageArraysFailWholeChapter()` |
| MK13 | A malformed item silently truncates the page array | KILLED | `MangaKatanaEngineTests/testMalformedAndExecutablePageArraysFailWholeChapter()` |
| MK14 | Page origin allowlist is bypassed inside the engine | KILLED | `MangaKatanaEngineTests/testOffListPageOriginsAndMalformedURLsRefuseWholeChapter()` |
| MK15 | Chapter ID validation accepts traversal before transport | KILLED | `MangaKatanaEngineTests/testTraversalAndInvalidIDsFailBeforeHTTP()` |
| MK16 | Chapter identity omits its parent Listing and collides across titles | KILLED | `MangaKatanaEngineTests/testRealChaptersPreserveFullPathsOrderNumbersAndDates()` |
| MK17 | Explicit Adult genre is incorrectly safe | KILLED | `MangaKatanaEngineTests/testOnlyExplicitGenreEvidenceProducesRatings()` |
| MK18 | Unknown rating is fabricated as safe | KILLED | `MangaKatanaEngineTests/testMixedDiscoveryHidesUnknownAndAdultWhenSwitchIsOff()` |
| MK19 | Numeric entities are corrupted | KILLED | `MangaKatanaEngineTests/testEntitiesLazyCoverPrecedenceAndScope()` |
| MK20 | Cover lazy-source priority ignores data-src | KILLED | `MangaKatanaEngineTests/testEntitiesLazyCoverPrecedenceAndScope()` |
| MK21 | Registered engine name no longer matches the declaration | KILLED | `MangaKatanaEngineTests/testAllExportsRunAtDeclaredMinimumHostAPI10()` |
| MK22 | Retry-After is dropped from the error envelope | KILLED | `MangaKatanaEngineTests/testRateLimitRetainsRetryAfterAndServerFailureStatus()` |
| MK23 | Declaration changes approved mixed classification | KILLED | `MangaKatanaEngineTests/testIndexPinsEngineAndExactSourcePolicy()` |
| MK24 | Declaration pin does not match the exact engine bytes | KILLED | `MangaKatanaEngineTests/testIndexPinsEngineAndExactSourcePolicy()` |
| MK25 | Inactive HTML-comment scripts interfere with the active page array | KILLED | `MangaKatanaEngineTests/testInactiveHTMLCommentScriptDoesNotOverrideActiveReaderArray()` |

25 assertion-backed kills, 0 survivors, 0 unresolved errors.

The first attempt had 17 launch ERRORs and one caught-runtime-error detection; the second attempt had one execution-worker preparation timeout. All 18 infrastructure failures remain in the native audit. MK10 was rerun with an explicit assertion. No runner/build failure is counted as a kill.

The scoped MK01 follow-up (`mutate-zeenglqu`) passed its one-test baseline, then failed one real XCTest case with five assertions at lines 252, 254–256 and 258. The first assertion found 0 remaining rows instead of 15. There were no System Failures; the restored 32-test suite passed. Both earlier MK01 infrastructure ERRORs remain in the native audit. [Committed native evidence](mangakatana-mk01-native-proof/02-MK01-details.json).
