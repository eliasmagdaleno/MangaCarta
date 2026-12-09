# CBR/RAR mutation results

Mutations: `docs/superpowers/specs/cbr-rar-mutations.json`, run with `scripts/mutate.py` on the iPhone 17 Pro / iOS 26.5 seeded simulator. The baseline was green in both runs. KILLED means a named Swift Testing `#expect` failed; the failing expectation for each is listed below.

| id | description | result | killed by | run 1 (2026-12-08 12:40) |
|---|---|---|---|---|
| RAR01 | callback copies a chunk before refusing an over-budget entry | KILLED | `RARArchiveReaderTests/outputBudgetStopsBeforeCopy()` | ERROR: test runner infrastructure failure |
| RAR02 | split-volume entry flags allowed | KILLED | `RARArchiveReaderTests/rejectsUnsafeArchives()` | ERROR: test runner infrastructure failure |
| RAR03a | redirect (hardlink/symlink/file-copy) entries allowed | KILLED | `RARArchiveReaderTests/rejectsUnsafeArchives()` | ERROR: test runner infrastructure failure |
| RAR03b | Unix symlink/special modes allowed | KILLED | `RARArchiveReaderTests/rejectsUnsafeArchives()` | ERROR: test runner infrastructure failure |
| RAR04 | listing header error ends the listing as success | KILLED | `RARArchiveReaderTests/listingErrorDoesNotReturnPartialSuccess()` | ERROR: test runner infrastructure failure |
| RAR05 | solid predecessors skipped instead of replayed under budget | KILLED | `RARArchiveReaderTests/solidReplayIsBudgetedAndCancellable()` | ERROR: test runner infrastructure failure |
| RAR06 | no capacity check before each page extraction | KILLED | `LocalRARImportTests/rarSpaceCheckedBeforeEachExtraction()` | ERROR: test runner infrastructure failure |
| RAR07 | absent stored format defaults to rar | KILLED | `LocalItemFormatTests/oldRecordDefaultsToZipWithoutRewriting()` | ERROR: test runner infrastructure failure |
| RAR08 | new PDF records stored as zip | KILLED | `LocalItemFormatTests/newPDFRecordHasPDFFormat()` | ERROR: test runner infrastructure failure |
| RAR09 | importer keeps every page's Data alive | KILLED | `LocalRARImportTests/rarImportHasOnePageBuffer()` | ERROR: test runner infrastructure failure |
| RAR10 | failed or cancelled import leaves staging behind | KILLED | `LocalRARImportTests/rarCancelledOrFailedImportRollsBack()` | ERROR: test runner infrastructure failure |
| RAR11 | root ComicInfo in a RAR ignored | KILLED | `LocalRARImportTests/rarComicInfoGroupsWithExistingZIPSeries()` | ERROR: test runner infrastructure failure |
| RAR12a | password callback continues | KILLED | `RARArchiveReaderTests/volumeAndPasswordCallbacksRefuse()` | ERROR: test runner infrastructure failure |
| RAR12b | volume-change callback continues | KILLED | `RARArchiveReaderTests/volumeAndPasswordCallbacksRefuse()` | ERROR: test runner infrastructure failure |
| RAR13 | dictionary ceiling doubled | KILLED | `RARArchiveReaderTests/rejectsUnsupportedDictionaryBeforeDecode()` | ERROR: test runner infrastructure failure |
| RAR14 | RAR imports not serialized by the gate | KILLED | `LocalRARImportTests/rarImportsAreSerializedThroughTheGate()` | ERROR: test runner infrastructure failure |
| RAR15 | case-folded duplicate member paths allowed | KILLED | `RARArchiveReaderTests/duplicatePathsAreRejected()` | ERROR: test runner infrastructure failure |
| RAR16 | entry count checked after append | KILLED | `RARArchiveReaderTests/entryCountStopsBeforeAppend()` | KILLED (kept; not re-run) |
| RAR17 | UnRAR licence notice altered | KILLED | `LocalAcknowledgementsTests/pinnedNoticesAreComplete()` | ERROR: test runner infrastructure failure |

**19 killed, 0 survived, 0 equivalent, 0 error (of 19).**

## Run history

**Run 1 (2026-12-08, about 12:40–12:54 PST):** baseline green, then 1 KILLED (RAR16), 0 survived,
18 ERROR. Every ERROR was mutate.py's "Xcode reported a test runner infrastructure failure", which
is a `System Failures` node in the result bundle, not a test result. The logs were deleted with
that run's scratch directory.

**Diagnosis:** `~/Library/Logs/CoreSimulator/CoreSimulator.log` has one
`FBSOpenApplicationErrorDomain Code=6 "Application failed preflight checks"
(BSErrorCodeDescription=Busy)` launch refusal for the test host from xcodebuild roughly every 38
seconds, from 12:42:48 to 12:54:20, which matches the 18 test-without-building runs one to one. So
the simulator refused to launch the host app, and none of those mutants was ever tested. The seeded
iPhone 17 Pro (ADDAB2F8) was shut down at the time. Disk was not the cause (15 GiB free).

**Run 2 (2026-12-08, 12:57–13:03 PST), the 18 ERROR ids only:** the seeded device was booted first
with `xcrun simctl boot`, and the device was passed by UDID
(`--destination 'platform=iOS Simulator,id=ADDAB2F8-…'`). Baseline green; 18 killed, 0 survived,
0 error. No result bundle had a `System Failures` node.

## Failing expectation per mutant (run 2, from the .xcresult)

| id | expectation that failed |
|---|---|
| RAR01 | `copied == 0` (5 bytes copied) |
| RAR02, RAR03a, RAR03b, RAR04, RAR05, RAR13, RAR15 | `#expect(throws:)` — an error was expected but none was thrown |
| RAR06 | expected refusal not thrown; `calls.current == 2 + pages.count`; `fixture.itemDirectories().count == 1` |
| RAR07 | `record.format == .zip`, `record.displayFormat == .zip` |
| RAR08 | `record.format == .pdf`, `stored.format == .pdf` |
| RAR09 | `reader.livePagesAtEachRead == [0, 0, 0, 0]` |
| RAR10 | `fixture.stagingIsEmpty()` |
| RAR11 | `library.items.count == 1`, `chapters.map(\.number) == ["1", "2"]` |
| RAR12a | `state.handle(...) == -1`, `state.reason == reason`, expected error not thrown |
| RAR12b | `state.handle(...) == -1`, `state.reason == reason` |
| RAR14 | `waiting == 1`, `second.openCount == 0 && second.maxOpen == 0` |
| RAR16 | (run 1) killed by `entryCountStopsBeforeAppend()` |
| RAR17 | `sha256(LocalAcknowledgements.unrarLicense) == "c4a6c4…908a"` |
