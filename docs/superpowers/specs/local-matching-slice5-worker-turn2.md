# Slice 5, turn 2: fix the provenance seam (review of `c8d0606`)

Same worktree, same simulator (`1C3F5468-70C7-4633-8DAE-80204A5FCE58`), same rules: commit, don't push; a red suite
means report `failed`. Keep Amendment 4 and the HistoryStore gating logic; fix how provenance reaches it.

## Findings to fix
1. **Disk scan per call (blocking).** The `AppComposition` closure calls `LocalLibraryStore.authoritativeChapterIDs()`,
   which reads and decodes every `item.json` on each call. `HistoryStore` calls it from `readOrdinals` (per read
   number), `isRead(_:in:)`, `entry(for:in:)`, `clearsOrdinal` and `unreadCount` — i.e. while chapter lists and Library
   badges render, on the main actor. Replace it with an **in-memory snapshot** (`Set<String>` of authoritative chapter
   ids) that the closure reads in O(1). Build it at composition from the library's current records and **refresh it
   whenever the local library changes** (import, delete, any path that writes or removes an `item.json`, including
   `rewriteLocalListing` callers). Find those paths by symbol; say in your report which ones you hooked.
2. **Three derivations of one rule.** The label algorithm now exists in `chapters(forMangaID:)`, a mirrored copy in
   `authoritativeChapterIDs`, and `hasAuthoritativeChapterNumber` (unused anywhere). Keep **one**: the snapshot must be
   computed from `chapters(forMangaID:)`'s `authoritative` flag (iterate the distinct manga ids of all records). Delete
   the mirror and `hasAuthoritativeChapterNumber`.
3. **Wrong root.** The closure always reads `LocalLibraryPaths.defaultRoot`, but `MangaCartaApp.swift` (~line 154) and
   `LocalMatchingUITestFixture` build `LocalLibraryStore` on other roots. The snapshot must come from the **same store
   instance** the composition uses.
4. `isAuthoritativeLocal` compares `sourceId != "local"`; use `LocalSource.sourceID`.
5. The duplicated `authoritative` expression in the two branches of `chapters(forMangaID:)` — one private helper.

## Tests to add (the gaps you reported, plus the seam)
- Non-series item whose ComicInfo `Number` (7) differs from its index label ("1") → unnumbered.
- Through a real `HistoryStore` + `MALProgressCoordinator` (signed in, sync on): completing an unnumbered local "1"
  leaves the outbox empty in **both** cases — Work with a MAL id (ready) and without (deferred). And an authoritative
  local "7" with a MAL id queues 7 (if `localChapterProgressUsesExistingMapper` doesn't already go through the real
  path, make it).
- `unreadCount(for:)` on a remote Library item of a Work whose local Listing has an unnumbered "1" read: remote "1"
  stays unread; with an authoritative local "1" read it counts as read.
- Snapshot refresh: importing (or writing a record for) a new authoritative item makes its chapter authoritative to
  `HistoryStore` without rebuilding the composition; deleting it removes it.

## Done means
Build, SwiftLint, full `MangaCartaTests` green on your simulator. One commit. Report the files, which change paths
refresh the snapshot, the test names and the suite counts.
