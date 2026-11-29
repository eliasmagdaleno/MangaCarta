Slice 4, turn 3: review fixes to turn 2 (5d48687..283c778), the §6 remote-Listing decision, then the hermetic UI
fixture and UI tests. Mutations come in turn 4; don't start them. Same constraints and simulator as the original spec
(`docs/superpowers/specs/local-matching-slice4-worker-spec.md`; simulator id 0991DA94-D85C-4F39-BE93-603AC150D80A only).

## A. Review of turn 2 (Claude) — fix first, one commit per item or a small group

1. **`providerTitle` stores the wrong string.** `LocalMatchViewModel.confirmSelection` passes `candidate.matchedTitle`
   (the local spelling that decided the match, e.g. the ComicInfo Series) as `providerTitle`, so the detail section reads
   "Matched to <local spelling>". The row shows `candidate.titles.first ?? candidate.matchedTitle`. Use that same
   expression for `providerTitle` (one shared helper used by both the row and confirm, so they can't drift). Keep
   `LocalMatchEvidence.titleSpelling = candidate.matchedTitle`. **Fix the test fixture:** today the canned candidate has
   `matchedTitle == titles[0]` ("Provider title"), so neither assertion can tell the two apart. Make them differ
   (e.g. `matchedTitle: "Series"`, `titles: ["Provider title", "Series"]`) and assert both: the confirm closure receives
   `"Provider title"` as the title and `"Series"` as `titleSpelling`.
2. **"Search by another title…" can't narrow.** `search(using:)` always starts from `sourceWork` + all evidence and then
   appends the typed spellings, so deleting a spelling from the editor changes nothing and a typed title only widens the
   set. Change it: `load()` searches with the Work plus all evidence (as now); `searchAgain()` searches with **only** the
   spellings in the editor — a copy of the Work whose `knownTitles` are exactly those spellings (same resolver rules,
   still a copy, never written to `WorkStore`). An empty editor disables the search control (no search with zero titles).
   Unit test: after deleting one of two spellings and searching again, the resolver sees only the remaining one, and the
   Work's original titles are not in its input.
3. **The default-to-Local test proves nothing.** `testConfirmedLocalWorkStillOpensOnLocalWhenRankingPrefersRemoteListing`
   builds `MangaDetailViewModel(manga: local)` and checks it starts on Local — true for any Manga, untouched by
   fulfillment. In the app, the detail page retargets on open only when the Work is pinned
   (`MangaDetailView` ~line 113: `sourcePreferences.choice(for:)`), and the library opens the saved Listing. So what must
   hold is: **`LocalMatchingCoordinator.confirm` never pins** (`SourcePreferenceStore.choice(for:)` stays nil after a
   confirm, including one with a remote Listing and one with `combine: true`). Replace the test with that, and keep a
   positive control (a pinned Work does report its choice). Delete the vacuous assertion rather than keep it beside.
4. **After success the sheet still offers to confirm.** On `.confirmed` the results section stays, "Use this match" stays
   enabled, and the toolbar still says Cancel. Add a `.done(String)` state (or equivalent): show only the completion
   message and **Done**; no candidate list, no Use this match, no toolbar Cancel. A `.failed` from `confirm` keeps the
   results and shows the message (the reader can retry). Unit test: after `.confirmed`, a second `confirmSelection()`
   does not call `confirm` again.
5. **Queue-wake test lacks a precondition.** In `testComposedLocalMatcherRejectsUnavailableSourceAndRequestsQueue`,
   assert `composition.queue.loopTask == nil` before the confirming call (and after the refused one), so the test fails
   if the wake isn't what started it.
6. Nits: delete the unused `LocalMatchStoreEnvironmentKey` / `EnvironmentValues.localMatchStore` in `AppComposition.swift`
   (the view uses `@EnvironmentObject`). If the sheet has no resolver or coordinator, show the
   "Couldn't search right now" failed state instead of an endless "Searching…".

## B. The §6 remote-Listing decision — settle it, don't leave it silent

Turn 2 confirms ids only and has no remote-Listing step, with no Amendment 3. Do what the original spec says: check
whether a `MangaSource` search result (`Manga` from `search`/`browse`, or anything an installed `ExtensionSource`
returns) carries an authoritative MAL id (`Manga.malId` populated from the site, not from our own resolution). Report
what you found with file:line evidence.
- If none does: ship ids-only. Write **design Amendment 3** in `docs/superpowers/specs/2026-11-09-local-library-matching-design.md`
  (after Amendment 2; amend, never edit earlier text) saying slice 4 confirms ids only, why, and that the source
  picker stays the way to read from a remote copy. Don't add any remote-linking UI.
- If one does: **stop and `ask`** before building it; describe what you'd build.

## C. Hermetic UI fixture and UI tests (original spec, "Hermetic UI fixture" and "Required tests")

- `-uitest-local-matching` launch path, `#if DEBUG`, following `MALHubUITestFixture` / `LibraryMigrateUITestFixture`,
  storage scoped by `MANGACARTA_UI_TEST_STORAGE_ID`. Seed: a local Work with ComicInfo evidence; a canned candidate list
  injected as the sheet's resolver (no MAL or network call of any kind); an existing library Work that already owns one
  candidate's MAL id, for Combine. Canned candidates must have a provider title that **differs** from the matched
  spelling, so the UI test can assert "Matched to <provider title>". Add no-result/error variants only if a test needs them.
- `MangaCartaUITests/LocalMatchingUITests.swift` via `xcp` (use the `/tmp/...` path spelling if `xcp` says
  "Group not found"), and the one `-only-testing:MangaCartaUITests/LocalMatchingUITests` line in the hermetic list in
  `.github/workflows/ci.yml`.
- `existingWorkShowsIrreversibleCombineWarning`: the exact warning text; Cancel leaves "Not matched"; Combine shows
  "Already matched; combined with your existing title." and, after Done, the section reads "Matched to <provider title>".
- `matchSheetIsAccessibleAndUnmatchIsExplicit`: at `UICTContentSizeCategoryAccessibilityXL`,
  `performAccessibilityAudit` on the detail section and on the sheet; candidate combined labels; no pre-selection on an
  ambiguous row (positive control: tapping it then reads "Selected"); confirm → "Matched to <provider title>"; Unmatch's
  confirmation copy; "Not matched" afterwards. Every negative assertion has a positive control on the same query.
  Attach a screenshot of the sheet at that size.
- CI's UI device is iOS 26.2: close menus by tapping an entry, never the button behind them; tap toolbar buttons by
  coordinate if `.tap()` fails. Give new controls accessibility identifiers where the test needs them.

## Evidence

Build; full unit suite (`-only-testing:MangaCartaTests`) with XCTest and Swift Testing counts separately; hermetic UI:
`LocalMatchingUITests`, `AccessibilityAuditUITests`, `LocalImportUITests`, `DetailSectionsUITests` green on your
simulator; SwiftLint on changed files (`git diff --name-only origin/main...HEAD | grep '\.swift$' | xargs swiftlint lint`);
commit SHAs; the §6 finding with evidence and whether Amendment 3 was written. `git merge origin/main` before the final
report if main moved. Commit locally; don't push.

Report `succeeded` only if every item in A, B and C is done or explicitly justified. A red suite means `failed`.
