| id | description | result | killed by |
|---|---|---|---|
| M01 | Accept paths outside the configured directory | KILLED | `MadaraEngineTests/testSameEngineSupportsSyntheticBaseAndTwoSegmentDirectory()` |
| M02 | Skip trimming whitespace from chapter image URLs | KILLED | `MadaraEngineTests/testPagesTrimImageURLsAndResolvePagingCursor()` |
| M03 | Prefer data-lazy-src over data-src for covers | KILLED | `MadaraEngineTests/testSameEngineSupportsSyntheticBaseAndTwoSegmentDirectory()` |
| M04 | Break absolute resolution for root-relative assets | KILLED | `MadaraEngineTests/testSameEngineSupportsSyntheticBaseAndTwoSegmentDirectory()` |
| M05 | Fetch AJAX chapters with GET instead of POST | KILLED | `MadaraEngineTests/testAjaxChaptersIsSinglePostAndPreservesChapterOrder()` |
| M06 | Drop the same-origin chapter request Referer | KILLED | `MadaraEngineTests/testAjaxChaptersIsSinglePostAndPreservesChapterOrder()` |
| M07 | Order popular listings by latest instead of views | KILLED | `MadaraEngineTests/testPopularAndLatestUseDistinctFeedOrders()` |
| M08 | Use listing ID instead of newest chapter ID for updates | KILLED | `MadaraEngineTests/testPopularAndLatestUseDistinctFeedOrders()` |
| M09 | Fail to advance the row offset in the paging cursor | KILLED | `MadaraEngineTests/testPopularRowsAcrossSmallLimitsHaveNoGaps()` |
| M10 | Ignore the row offset when slicing listing cards | KILLED | `MadaraEngineTests/testPopularRowsAcrossSmallLimitsHaveNoGaps()` |
| M11 | Accept cursors without checking their signature | KILLED | `MadaraEngineTests/testForgedCursorIsRejected()` |
| M12 | Treat 404 on later listing pages as an HTTP error | KILLED | `MadaraEngineTests/testPopularAndSearchTreatLaterPage404AsExhausted()` |
| M13 | Corrupt decoded numeric HTML entities | KILLED | `MadaraEngineTests/testSameEngineSupportsSyntheticBaseAndTwoSegmentDirectory()` |
| M14 | Allow declarations without a configured directory | KILLED | `MadaraEngineTests/testMissingDirectoryReturnsInvalidRequest()` |

14 killed, 0 survived, 0 equivalent, 0 error (of 14).
