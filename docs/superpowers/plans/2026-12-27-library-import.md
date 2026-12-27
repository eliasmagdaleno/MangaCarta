# Plan: import a library from MyAnimeList

Builds the approved [design](../specs/2026-12-27-library-import-design.md) and [ADR-0036](../../adr/0036-a-tracker-import-stores-nothing-until-a-source-has-the-title.md).
Tests first, one commit per step, nothing pushed.

1. **Read marks get their own file.** Found while planning. Read marks live in `UserDefaults`, and
   [developers report](https://developer.apple.com/forums/thread/121527) that an iPhone refuses to store more than 4 MB there, for the whole app.
   That is about 20,000 marks, which one large import can add, and then the Library stops saving too. The simulator does not enforce it.
   Marks move to `read-marks.json`, old marks move over at the next launch, and backups made before and after both restore.
2. **List call.** `MALAuthenticatedClient.mangaList(offset:)` and `MALListReader`: pages of 500, one at a time, 10,000 titles, 10 MB a reply,
   no redirects, no disk cache, address built from the offset.
3. **Rules.** `SourceMatchChooser` shared with the move tool; `LibraryImportRules` for status, age rating, novels and which chapters to mark.
4. **Adding and undo.** `LibraryImporter` and its receipt. Mutation tests.
5. **Import page.** `LibraryImportModel` and `LibraryImportPage`, two entry points, a fixture and a UI test of the whole flow.
6. **Texts.** Privacy policy, review notes, store line, `CLAUDE.md`, draft message to MyAnimeList.
7. **Checks.** Unit tests, SwiftLint, UI test, looks on three sizes, one read-only run on the owner's list.

Decisions made while building, inside the design:

- The chapter list an import loads is also the title's first update check, so nothing is announced and the Source is not asked again at once.
- Signing in from the import page leaves "Sync reading progress" off for a new account. Signing in from the account page is unchanged.
- The search stops by itself after several failures in a row, so a Source that has stopped answering is left alone.
