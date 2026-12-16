| id | description | result | killed by |
|---|---|---|---|
| F1 | Follow file and folder symlinks | KILLED | `LocalFolderScanTests/symlinksAreNeverFollowed()` |
| F2 | Leak access when stale-bookmark renewal fails | KILLED | `LocalFolderScanTests/bookmarkCreationRequiresOpenAccessAndBalancesErrors()` |
| F3 | Stop a lease twice | KILLED | `LocalFolderScanTests/leaseStopsAccessExactlyOnce()` +1 more |
| F4 | Mark absent entries missing after an incomplete scan | KILLED | `LocalFolderScanTests/incompleteScanMarksNothingMissing()` +1 more |
| F5 | Restore an unchanged copy deleted by the reader | KILLED | `LocalFolderScanTests/deletedCopyIsNotImportedAgain()` +1 more |
| F6 | Retry unchanged failures on automatic scans | KILLED | `LocalFolderScanTests/recordsFailuresWithoutLosingCopiesAndRetriesOnlyOnRequest()` +1 more |
| F7 | Forget the older copy when a changed file imports | KILLED | `LocalFolderScanTests/changedFileKeepsOlderIdsAndSameIdDoesNotAddOne()` |
| F8 | Keep a moved path as missing | KILLED | `LocalFolderScanTests/movedFileIsNotMissing()` |
| F9 | Allow writes after loading an unreadable store | KILLED | `LocalFolderBookmarkStoreTests/unreadableOrNewerFileIsMovedAside()` |
| F10 | Persist an absolute external entry path | KILLED | `LocalFolderBookmarkStoreTests/noAbsolutePathIsStored()` |
| F11 | Order paths as plain text instead of naturally | KILLED | `LocalFolderScanTests/findsNestedComicsInNaturalOrder()` |

11 killed, 0 survived, 0 equivalent, 0 error (of 11).
