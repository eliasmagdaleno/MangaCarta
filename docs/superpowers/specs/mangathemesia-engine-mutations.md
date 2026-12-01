| id | description | result | killed by |
|---|---|---|---|
| M01 | Popular feed uses update order | KILLED | `MangaThemesiaEngineTests/testPopularAndLatestUseDistinctFeeds()` |
| M02 | Latest feed requests the non-updates directory feed | KILLED | `MangaThemesiaEngineTests/testLatestUpdatesPagesWithinHomeAndThenEnds()` +1 more |
| M03 | Latest update carries the series id as chapter id | KILLED | `MangaThemesiaEngineTests/testLatestChapterIdsAreNewestUnlockedChapters()` |
| M04 | Latest update accepts locked coin chapters | KILLED | `MangaThemesiaEngineTests/testLatestChapterIdsAreNewestUnlockedChapters()` |
| M05 | Latest update treats All Chapters as a chapter | KILLED | `MangaThemesiaEngineTests/testLatestChapterIdsAreNewestUnlockedChapters()` |
| M06 | Chapter parser keeps rows without a free href | KILLED | `MangaThemesiaEngineTests/testChaptersOmitLockedRowsAndKeepOrderAndNumbers()` |
| M07 | Pagination cursor does not advance row offset | KILLED | `MangaThemesiaEngineTests/testPopularRowsAcrossSmallLimitsHaveNoGaps()` |
| M08 | An empty later popular page is treated as non-exhausted | KILLED | `MangaThemesiaEngineTests/testPopularEmptyLaterPageEndsFeed()` |
| M09 | Search later-page 404 remains an HTTP failure | KILLED | `MangaThemesiaEngineTests/testSearchLaterPage404EndsFeed()` |
| M10 | Chapter IDs allow paths beneath the configured directory | KILLED | `MangaThemesiaEngineTests/testChapterIDsMustBeSingleRootSegments()` |
| M12 | Drop engine-side declared asset-origin enforcement | KILLED | `MangaThemesiaEngineTests/testPageRejectsOffOriginImages()` |
| M13 | Map every title to safe content rating | KILLED | `MangaThemesiaEngineTests/testDetailContentRatingFollowsGenres()` |
| M14 | Accept cursors without checking signature | KILLED | `MangaThemesiaEngineTests/testForgedCursorIsRejected()` |
| M15 | Break numeric HTML entity decoding | KILLED | `MangaThemesiaEngineTests/testSameEngineSupportsSyntheticSite()` |
| M16 | Reader JSON extraction stops at the first closing parenthesis | KILLED | `MangaThemesiaEngineTests/testReaderScriptScannerHandlesParenthesesInStrings()` |
| M17 | Latest update omits its card cover image | KILLED | `MangaThemesiaEngineTests/testLatestChapterIdsAreNewestUnlockedChapters()` |

16 killed, 0 survived, 0 equivalent, 0 error (of 16).
