Slice 4, turn 2: review fixes to 1c62af1 plus a testable presentation layer. Do ONLY this turn's items; the
hermetic fixture, UI tests, CI line and mutations come in later turns. Same constraints and simulator as the original
spec (id 0991DA94-D85C-4F39-BE93-603AC150D80A only).

Review of 1c62af1 (Claude):

1. **The sheet never uses local title evidence.** `load()` passes `work.knownTitles` straight to `candidates(for:)`.
   Nothing in the app builds `LocalTitleEvidence` (grep: it's used only in its own file and one test). Build it from
   this Work's local items (`LocalLibraryStore` records for the Work's Local Listings), apply it with
   `appending(to:)` to a *copy* of the Work, and search with that. Never write the evidence into `WorkStore` from the
   sheet. The prefilled "Search by another title…" spellings = those evidence titles (all of them, not `.first`).
   Record the *deciding* spelling (the candidate's `matchedTitle`) in `LocalMatchEvidence.titleSpelling`, not
   `displayTitle`, and keep the candidate's score.
2. **Matched state comes from the match record, not `externalIds.mal`.** A Local Work can hold a MAL id that this
   flow didn't confirm (e.g. after a merge), and "Matched to MAL #123" isn't the provider title the design asks for.
   Show Matched only for a `.confirmed` `LocalMatchRecord` (resolve through `WorkStore.canonicalWorkID`/aliases as
   `unmatch` does). To show "Matched to <provider title>", store the confirmed candidate's title: add
   `providerTitle: String?` to `LocalMatchRecord` with a Codable decode default of nil (old files keep decoding; add a
   round-trip test with a file lacking the key), set it in `confirm`. Show the MAL/AniList ids, and "Reading source:
   <Source name>" when `remoteListing` is set.
3. **`LocalMatchStore` doesn't publish,** so the section won't redraw after confirm/unmatch unless something else
   happens to. Make it observable (`ObservableObject` + `objectWillChange.send()` on save/markUnmatched, or the
   pattern `WorkStore` uses), and observe it in the view. Add a unit test that a save publishes.
4. **Unmatch copy after a merge:** when the record's `localWorkID != originalLocalWorkID` (the confirmation combined
   Works), add "This does not separate the combined Works." to the confirmation message. Don't drop `unmatch`'s
   returned error string: show it.
5. **Combine message is never seen:** `confirm` sets "Already matched; combined with your existing title." and then
   dismisses at once. Show it where the reader will see it (the detail section after dismissal, or keep the sheet up
   with a Done button). Same for "Match confirmed."
6. **Hit targets:** `.frame(minHeight: 44)` sits outside the label on every button in `localMetadataSection`. Put the
   sizing inside the label (`Button { … } label: { Text(…).frame(minHeight: 44) … }`) or use a bordered style that is
   44 pt. Same check for every new button.
7. **Candidate row:** "Ambiguous" appears twice; show it once. Include in the row and in its single combined label:
   provider (MAL), title, the deciding spelling when it differs from the title, MAL id; type/status only if the
   resolver has them (it doesn't today; don't add a fetch for them; say so in your report). Keep the checkmark plus
   the selected accessibility value.
8. **Sheet states per §1:** results → Use this match, Search again, Cancel. No confident result → "No confident match"
   + "No change was made." + Search by another title… + Done. Error → "Couldn't search right now" + retry. "Search
   again" and "Search by another title…" are the same action today; one control per state is enough.
9. `metadataChanged` in `AppComposition` is wired to `malProgress.workMetadataChanged`, which `confirm` already calls
   itself, so it runs twice. Wire `metadataChanged` to whatever the other metadata-change callers notify (check
   `MetadataUpgradeQueue`'s use), or `{ _ in }` with a comment if nothing else listens; say which in your report.
10. **Move the sheet out of `MangaDetailView.swift`** into `MangaCarta/Views/Components/LocalMatchSheet.swift`
    (synchronized group, no pbxproj edit), and put its logic in a `@MainActor` view model
    (`LocalMatchViewModel` in `MangaCarta/Models/`) that takes the resolver as a closure/protocol so tests can stub it:
    states (searching / results / noConfidentMatch / failed), the selection (nil after every search; ambiguous rows
    never pre-selected), confirm → `.confirmed` / `.combineRequired` / `.failed`, combine.
11. **Default-to-Local (owner decision 2):** confirm that a confirmed local Work with a remote Listing still opens its
    detail page on Local. Find where fulfillment picks the Listing for a detail page, and add a unit test.

Unit tests (new `MangaCartaTests/LocalMatchViewModelTests.swift` via `xcp`): evidence titles reach the resolver; the
deciding spelling is recorded; ambiguous never pre-selected and selection clears on search; empty result → no
confident match and no `confirm` call; thrown error → failed state, nothing persisted; combineRequired → warning shown,
Cancel makes no write, Combine passes `combine: true`; merged-record Unmatch copy; the composition's `sourceAvailable`
is false for an unregistered/disabled Source; `requestMetadata` reaches the queue; `providerTitle` decode default.

Evidence: build, full unit suite counts (XCTest and Swift Testing separately), SwiftLint on changed files, commit SHAs.
Report `succeeded` only if every numbered item is done or explicitly justified.
