| id | description | result | killed by |
|---|---|---|---|
| S2-M1 | OPF overrides root ComicInfo | KILLED | `EPUBImportTests/metadataAndCoverPrecedence()` |
| S2-M2 | Series position becomes a chapter number | KILLED | `EPUBImportTests/seriesPositionIsAVolumeNeverAChapter()` |
| S2-M3 | Bad cover fails the import | KILLED | `EPUBImportTests/badCoverFallsBack()` |
| S2-M4 | EPUB uses non-strict rules | KILLED | `EPUBImportTests/oversizedPictureRefusesTheBook()` +2 more |
| S2-M5 | ZIP uses strict rules | KILLED | `EPUBImportTests/zipKeepsItsNonStrictBehavior()` |
| S2-M6 | Skip page pixel limit | KILLED | `EPUBImportTests/oversizedPictureRefusesTheBook()` |
| S2-M7 | Skip per-page capacity check | KILLED | `EPUBImportTests/spaceIsCheckedBeforeEveryPage()` |
| S2-M8 | Page file uses archive entry name | KILLED | `EPUBImportTests/pageFilesUseGeneratedNames()` |
| S2-M9 | Import overwrites existing Work reading mode | KILLED | `ReadingModeTests/epubDirectionSeedsOnlyAnUnsetMode()` |
| S2-M10 | Drop skipped-page notice | KILLED | `EPUBImportTests/skippedPagesAreReportedOnce()` |
| S2-M11 | EPUB extension wins over PDF bytes | KILLED | `EPUBImportTests/bytesWinOverTheEPUBExtension()` |
| S2-M12 | EPUB is registered as Owner | KILLED | `DocumentTypeTests/infoPlistDeclaresFormats()` |

12 killed, 0 survived, 0 equivalent, 0 error (of 12).
