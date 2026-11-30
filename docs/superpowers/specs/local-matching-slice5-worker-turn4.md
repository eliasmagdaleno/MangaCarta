# Slice 5, turn 4: fix the actor-isolation warning in `LocalLibraryStore.init` (review of `646e5d2`)

Same worktree, same simulator (`1C3F5468-70C7-4633-8DAE-80204A5FCE58`), same rules: commit, don't push; a red suite
means report `failed`. Everything else in turn 3 is accepted (tests, Amendment 5, mutations).

## The finding
Your build log has, at `MangaCarta/Services/LocalLibraryStore.swift:91`:

> warning: actor-isolated instance method 'refreshAuthoritativeChapterSnapshot()' can not be referenced from a
> nonisolated context; this is an error in the Swift 6 language mode

A synchronous actor `init` is nonisolated, so it may not call isolated methods. It compiles only because the project
is in Swift 5 mode, and it was reported as a clean build.

## Fix
Make the construction-time fill legal **without** changing what it computes:
- Move the pure parts of the derivation (reading records from `root`, grouping by manga id, the label/provenance
  derivation `chapters(forMangaID:records:)`, `isAuthoritative`) into **`nonisolated` or `static`** helpers that touch
  only immutable/Sendable inputs, so `init` and `refreshAuthoritativeChapterSnapshot()` both call the **same** helper.
  The public `chapters(forMangaID:)` must keep using that same derivation — still exactly one copy of the label rule.
- Not allowed: `nonisolated(unsafe)`, `@preconcurrency`, `assumeIsolated`, a `Task` in `init`, an `async` init, isolated
  conformances, `@concurrent`, `nonisolated(nonsending)`, or `Task.immediate` (CI builds with Xcode 16.4 / Swift 6.0).
  If `FileManager` capture is the obstacle, use `FileManager.default` inside the helper.
- No behaviour change: the snapshot is still complete before `init` returns.

## Done means
- Build with **zero** warnings in `LocalLibraryStore.swift`, `AppComposition.swift` and `HistoryStore.swift`. Prove it:
  grep the build output (or `xcresulttool` issues) for those file names and paste the empty result.
- SwiftLint clean, no disables. Full `MangaCartaTests` green on your simulator, both counts by name.
- Rerun `scripts/mutate.py` on `docs/superpowers/specs/local-matching-slice5-mutations.json` with
  `--destination 'platform=iOS Simulator,id=1C3F5468-70C7-4633-8DAE-80204A5FCE58'` and
  `--report docs/superpowers/specs/local-matching-slice5-mutations.md`; if a mutation's `old` text moved, update only its
  `old`/`new` to the equivalent new line (say which) — all 12 must still be KILLED.
- One commit. Report the helper names and how `init` and refresh share them.
