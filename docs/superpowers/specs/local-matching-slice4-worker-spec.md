# Task: MangaCarta local matching — slice 4 (detail UX)

Repository: MangaCarta (SwiftUI iOS app). Your fresh Orca worktree is based on `eliasmagdaleno/local-matching-slice3`
(PR #438, green, not yet merged to `main`), because slice 4 builds on it. Read `CLAUDE.md` first (build destination,
synchronized groups, `xcp` for new view/test files, mutation testing) and `DESIGN.md` (Ink & Seal).

## Setup (do first)
1. `cp /Users/eliasmagdaleno/Manga-Reader/Secrets.xcconfig ./Secrets.xcconfig`, then confirm
   `git check-ignore -v Secrets.xcconfig` reports it ignored. Never commit it.
2. **Use only your own simulator, `LM4 iPhone 17 Pro`, id `0991DA94-D85C-4F39-BE93-603AC150D80A`** (iOS 26.5), for every
   xcodebuild: `-destination 'platform=iOS Simulator,id=0991DA94-D85C-4F39-BE93-603AC150D80A'`. Never use any other
   simulator id, and never the seeded one (`ADDAB2F8-…`): other sessions share it.
3. **Before your final report:** `git fetch origin`. If `origin/main` contains #438's squash commit, `git merge origin/main`
   (a merge, never a rebase), resolve, and rerun the suites. If not, say so and don't merge.

## Spec
Design: `docs/superpowers/specs/2026-11-09-local-library-matching-design.md`. Read §1 "Explicit match flow", §6
"Candidate-to-Listing selection", "Errors and edge cases", "Accessibility", acceptance criteria 4, 10 and 11,
"Implementation slices" item 4, "Owner decisions" 1–2, and Amendments 1–2. Line numbers in the design may be stale;
locate code by symbol.

What already exists (slices 1–3; do not rewrite them):
- `LocalTitleEvidence`, `LocalMatchRecord`, `LocalMatchStore` (`local-matches.json`).
- `MALEntityResolver.candidates(for:)` → `[ScoredCandidate]` (read-only; carries `isAmbiguous`).
- `MangaCarta/Services/LocalMatchingCoordinator.swift`: `confirm(localWorkID:ids:remoteListing:evidence:combine:at:)`
  returns `.confirmed` / `.combineRequired(incumbent:warning:)` / `.failed(String)`; `unmatch(workID:at:)` returns an
  error string or nil. The Combine warning string lives there; reuse it, don't duplicate it.
- `MetadataUpgradeQueue.request(workID:)` and `metadataEligibility(for:matches:listingParticipates:)`.

**Known gap you must close:** nothing in the app constructs `LocalMatchingCoordinator` today. Compose it in
`AppComposition` (one instance, sharing the composition's `WorkStore`, `LocalMatchStore` — the one at
`AppComposition.swift` ~line 472 — and `MALProgressCoordinator`), with a **real** `sourceAvailable` (the registry and
Source lifecycle: a disabled/uninstalled Source is unavailable), `metadataChanged` wired like the existing callers, and
`requestMetadata` = the composition's queue `request(workID:)`. Inject it into views through the environment (or the
existing composition-to-view path); views must not build their own or reach for a singleton.

Slice 4 = **the detail UX**:
- On a Local Work's detail page (`MangaDetailView`, where `isLocalManga`), a **Metadata and sync** section with the exact
  §1 copy: before confirmation "Not matched", the explanation sentence, and **Match…**; after confirmation
  "Matched to <provider title>", the external IDs, "Reading source: <Source>" when a remote Listing was linked, and
  **Change match…** and **Unmatch**.
- The Match sheet: runs `candidates(for:)` with the Work's local title evidence; lists every candidate with provider,
  title, the deciding alternate spelling, MAL/AniList ids, type/status; ambiguous ones side by side, labelled
  "Ambiguous", **never pre-selected**; option 2 (always ask, even for a unique exact result). Actions **Use this match**,
  **Search again** / **Search by another title…** (prefilled with the collected spellings; same resolver rules), **Cancel**.
  No confident result → "No confident match" + "no change was made" + Search by another title… + Done. Network error →
  "Couldn't search right now", nothing persisted.
- Confirmation → `.combineRequired` shows the warning in full with **Combine** / **Cancel**; Cancel writes nothing;
  Combine calls `confirm(... combine: true)` and the UI reports "Already matched; combined with your existing title."
- Unmatch asks first, with the exact Accessibility-section copy ("Your local chapters and read history stay on this
  device", "future progress sync for this match", and after a merge "This does not separate the combined Works.").
- **Remote Listing (§6):** link a Source Listing only when it carries the same authoritative MAL id, or after the reader
  explicitly confirms it having seen its title and Source. First check whether a `MangaSource` search result exposes a MAL
  link at all. If it doesn't, ship slice 4 confirming ids only (no remote Listing), write a short design **Amendment 3**
  saying so and why, and flag it in your report. Do not fuzzy-link by title.
- **Owner decision 2:** a confirmed local Work's detail page keeps defaulting to Local; the existing source picker offers
  the remote Listing explicitly. Prove it with a test.
- Accessibility per the design: native buttons, ≥44 pt hit targets (do NOT put `.frame(minHeight: 44)` outside the label
  of a `.buttonStyle(.plain)` control — that bug recurred twice here), one combined label per candidate row, selection
  shown with the native checkmark plus an accessibility value (never vermilion alone), meaningful VoiceOver order, rows
  that wrap at accessibility Dynamic Type sizes (no fixed heights).

## Hermetic UI fixture
- A new `-uitest-local-matching` launch path (follow `MALHubUITestFixture` / `LibraryMigrateUITestFixture`, `#if DEBUG`,
  storage scoped by `MANGACARTA_UI_TEST_STORAGE_ID`), seeding: a local Work with ComicInfo evidence; a canned candidate
  list (no live MAL or network call of any kind — CI has no real MAL client id); and an existing library Work that already
  owns one candidate's MAL id, for the Combine test. Variants for no-confident-match and network-error if you need them.
- New file `MangaCartaUITests/LocalMatchingUITests.swift` (add with `xcp`, and use the `/tmp/...` spelling of your
  worktree path if `xcp` says "Group not found"), and add `-only-testing:MangaCartaUITests/LocalMatchingUITests` to the
  hermetic list in `.github/workflows/ci.yml`.
- CI's UI device is iOS 26.2: close menus by tapping an entry, never the button behind them; tap toolbar menu buttons by
  coordinate if `.tap()` fails.

## Required tests
- `LocalMatchingUITests.existingWorkShowsIrreversibleCombineWarning` — the exact warning text, Cancel leaves "Not
  matched", Combine shows the combined message.
- `LocalMatchingUITests.matchSheetIsAccessibleAndUnmatchIsExplicit` — at an accessibility Dynamic Type size
  (`-UIPreferredContentSizeCategoryName UICTContentSizeCategoryAccessibilityXL` or similar): `performAccessibilityAudit`
  on the detail section and the sheet, candidate labels, no pre-selection on ambiguous rows, Unmatch's confirmation copy,
  and "Not matched" afterwards. Every negative assertion needs a positive control on the same query.
- Unit tests for any view model / presentation logic you add (candidate row label, ambiguous never pre-selected, error
  and no-result states, Combine flow, default-to-Local) and for the composition wiring (the app's coordinator gets a
  `sourceAvailable` that says false for a disabled Source, and `requestMetadata` reaches the queue).

## Constraints
- Edit `MangaCarta/Views/` (incl. `Components/`), `MangaCarta/Services/`, `MangaCarta/Models/`,
  `MangaCarta/MangaCartaApp.swift` (wiring only), `MangaCartaTests/`, `MangaCartaUITests/`, `.github/workflows/ci.yml`
  (the one hermetic list line), `project.pbxproj` only via `xcp`, `docs/superpowers/specs/`.
- CI builds with Swift 6.0 / Xcode 16.4: no isolated conformances, `nonisolated(nonsending)`, `@concurrent`,
  `Task.immediate`, `weak let`.
- Every string interpolation is `"\(x)"`, never `"(x)"`. `Text("\(someInt)")` localizes ids ("1,600"): use `String(_:)`.
- No `swiftlint:disable`. No `guard … else { return }` in tests (fail loudly).
- Don't add behaviour the spec doesn't ask for; if you think something is needed, ask (`ask`) rather than adding it.
- Never `git add -f`. Never commit `Secrets.xcconfig`, `.superpowers/` or `Info.plist` churn. Check `git diff --stat`
  right before `git add`; drop unrelated `project.pbxproj` reformat hunks.
- Build before every commit. Don't push, open a PR or merge. Commit locally with Conventional Commit messages.

## Evidence that proves it's done
1. Full unit suite green (`-only-testing:MangaCartaTests`) with XCTest **and** Swift Testing counts given separately.
2. Hermetic UI: `LocalMatchingUITests`, `AccessibilityAuditUITests`, `LocalImportUITests` and `DetailSectionsUITests`
   green on your simulator. Attach (XCUITest attachments) a screenshot of the sheet at the large Dynamic Type size.
3. SwiftLint clean on changed files: `git diff --name-only origin/main...HEAD | grep '\.swift$' | xargs swiftlint lint`.
4. `docs/superpowers/specs/local-matching-slice4-mutations.json`, at least 10 mutations: ambiguous pre-selection,
   Cancel writing, Combine not passing `combine: true`, the warning text, Unmatch without confirmation, default-to-Local,
   `sourceAvailable` always true, `requestMetadata` not wired, no-result treated as a match, error persisting. Run
   `python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice4-mutations.json --report docs/superpowers/specs/local-matching-slice4-mutations.md`
   and paste the table. ERROR is not KILLED. Fix or justify every SURVIVED.
5. Report: files changed, decisions the spec didn't dictate (and any Amendment 3), commit SHAs, whether the main merge happened.
A red suite, a skipped mutation run or an unjustified SURVIVED means the Task failed: report it honestly.
Placement: this machine (local), the user named it.
