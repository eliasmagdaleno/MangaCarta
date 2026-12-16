| id | description | result | killed by |
|---|---|---|---|
| IG1 | Do not suspend between image pages | KILLED | `LocalImportConcurrencyTests/cancellationAfterPageReleasesGateAndCleansStaging()` +3 more |
| IG2 | Skip the duplicate check immediately before publishing image pages | KILLED | `LocalImportConcurrencyTests/sameFileTwiceYieldsOneItem()` |
| IG3 | Release the import permit only on success | KILLED | `LocalImportConcurrencyTests/cancellationAfterPageReleasesGateAndCleansStaging()` +1 more |
| IG4 | Leave the remaining series title, cover and chapters stale after one member is deleted | KILLED | `LocalLibraryDeletionTests/deletingOneFileKeepsTheRestOfTheSeries()` |
| IG5 | Delete the entire series instead of the selected imported file | KILLED | `LocalLibraryDeletionTests/deletingOneFileKeepsTheRestOfTheSeries()` +1 more |
| IG6 | Erase persisted history during deletion; reflection reaches the test's isolated defaults without adding a production history dependency | KILLED | `LocalLibraryDeletionTests/deletingOneFileKeepsHistory()` |
| IG7 | Replace the filename and format with the old fixed banner label | KILLED | `LocalImportBannerTests/accessibilityTextNamesFileFormatAndProgress()` |
| IG8 | Announce each file error instead of waiting for the batch result | KILLED | `LocalImportBannerTests/errorsAreAnnouncedOnceAtBatchEndAndCanBeDismissed()` |
| IG9 | Keep staging behind when the second duplicate check succeeds | KILLED | `LocalImportConcurrencyTests/sameFileTwiceYieldsOneItem()` |
| IG10 | Register a record after the reader has deleted its imported copy | KILLED | `LocalLibraryDeletionTests/deletedMemberCannotRegisterAnUnbookmarkedSeries()` |

10 killed, 0 survived, 0 equivalent, 0 error (of 10).
