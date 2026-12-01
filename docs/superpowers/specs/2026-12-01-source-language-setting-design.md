# Source language setting (2026-12-01)

**Status:** Draft. Two product questions (§7) are open with the owner; everything else is settled
here.
**Decision it implements:** the owner's answer to question 1 of #445's research
(`docs/research/2026-11-30-source-candidates.md`, shortlist item 1): MangaDex reads other languages
through **one MangaDex Source with a language setting**, not one Source per language.
**Records:** ADR-0003 Amendment 12 (the decision) and Host API design Amendment 8 (the wire change).

## 1. What is wrong today

The Host API already has a language contract (§8 of `2026-09-02-host-api-design.md`): a declaration
is `fixed`, `selectable` or `mixed`, and for the last two the host passes a language. The engine side
is ready — `mangadex/engine.js` sends `translatedLanguage[] = request.language || "en"` for
`chapters` and `latestUpdates`. The host side is not:

| Where | What it does |
|---|---|
| `HomeViewModel.swift:93` | `latestUpdates(limitTitles: 20, language: "en")` |
| `HomeViewModel.swift:131` | `reloadLatestUpdates(lang: String = "en")` |
| `HomeView.swift:213` | paging closure passes `language: "en"` |
| `ExtensionSource.chapters` | sends no `language` at all, against §8's "latestUpdates and chapters use the same language mode" |
| `ExtensionSource` listing ops | `popular`, `newTitles`, `search`, `tagBrowse` send no language (§8 does not ask them to) |
| published `index.json` | MangaDex is `fixed: ["en"]` |

`chapters(mangaId:)` has eight callers (detail, reader, refresh, Updates loader, notification
actions, fulfillment counts, MAL hub counts, library). None knows about language, and none should.

## 2. Where the setting lives

**Per Source, owned by the host, read by `ExtensionSource` on every invocation.**

- Per Source, because the language set is a property of one declaration (§8). A reader who reads
  MangaDex in Spanish has said nothing about a future Source with its own list.
- Keyed by the Source's **qualified id**, in a small `SourceLanguageStore` (UserDefaults, like
  `SourcePreferenceStore`). Uninstalling keeps the choice, as uninstall keeps pins and history;
  reinstalling restores it.
- `ExtensionSource` gets a `selectedLanguage: () -> String?` provider, injected at construction the
  way `showAdultContent` is. It resolves the effective language (§4) and adds `language` to the
  request of every catalogue operation. **No caller of `chapters`, `latestUpdates` or the feeds
  changes**, and the `language:` parameter of `MangaSource.latestUpdates` becomes a value the
  extension adapter ignores in favour of the setting. The three hard-coded `"en"` call sites are
  deleted, not replaced with a lookup.
- The paging cache key of every operation includes the effective language, so a feed cached in
  English is never served after a switch.

The setting appears in Settings on the installed Source's row (the repository manager), as a picker
of the declared languages, **only** when the declaration is `selectable` or `mixed` and lists more
than one tag. A `fixed` Source shows nothing.

## 3. Which languages are offered

**The declaration's `languages.values`, in declared order.** No list in the app. Names come from
`Locale.current.localizedString(forIdentifier:)` (so `es-419` reads "Spanish (Latin America)"),
falling back to the tag itself.

Tags are BCP 47 as the validator canonicalizes them. MangaDex's own codes are not all BCP 47 (`es-la`
means Latin-American Spanish to MangaDex but Spanish-in-Laos to BCP 47; `pt-br` is only a casing
difference). So the **engine** maps host tags to MangaDex codes, and the declaration lists real tags:
`es-419` → `es-la`, `pt-BR` → `pt-br`, `zh-HK` → `zh-hk`, otherwise lower-cased. MangaDex's
romanized codes (`ja-ro`, `ko-ro`, `zh-ro`) are transliterations of untranslated text, not
translations, and are not declared.

The declared list for MangaDex is the languages with a meaningful catalogue there, English first
(the published list is settled in the engine slice, not in the app).

## 4. Effective language

1. The stored choice, **if it is still in the declaration**.
2. Otherwise the default (§7 Q2).

A Source update that drops the chosen language falls back to the default rather than sending an
undeclared tag (§8: "the host never passes a language outside the declaration"); the stored choice is
kept, so a later update that restores the tag restores it.

For a `fixed` Source nothing is sent, as today.

## 5. Discovery follows the language

With only `chapters` and `latestUpdates` filtered, a Spanish reader's Popular rail and search results
would be dominated by titles with no Spanish chapters, each opening onto an empty list. So the host
also passes `language` to `popular`, `newTitles`, `search` and `tagBrowse` for a non-`fixed` Source,
and the MangaDex engine filters them with `availableTranslatedLanguage[]`.

This is a **backward-compatible** widening of §8 (Host API Amendment 8): it adds an optional field
to requests that old engines never read, and an engine that reads it degrades on an older host to
today's unfiltered behaviour. So it needs **no Host API version bump**, and it does not collide with
the webtoon reading-mode work, which is the session proposing 1.4.

`detail`, `listing`, `pages` and `webURL` do not take a language: they address one Listing or one
chapter whatever the language.

## 6. Existing Works, read state, Updates and refresh

**Works and Listings are unchanged.** MangaDex's manga id does not depend on language, so the
Listing a Work points at is the same Listing in every language; only its chapter ids differ. No
migration, no new Work, no duplicate.

**Read state carries over for saved titles** (ADR-0027). `HistoryStore.isRead(_:in:)` matches by
chapter id *or* by `ChapterOrdinal` across the Work's Listings, including the Listing's own records.
English chapter 7 read means Spanish chapter 7 shows read; the resume marker follows the ordinal the
same way. This is ADR-0027 working as written — a chapter is a fact about the title, not about whose
scans (or which translation) showed it — so **ADR-0027 needs no amendment**. Two consequences worth
stating:

- A title browsed but never saved has no Work, so it matches by chapter id only (ADR-0027 "No Work,
  no change"). After a switch its English chapters show as unread in Spanish. Accepted: nothing was
  committed to.
- Marking Spanish chapter 7 unread clears chapter 7's English record too, as it would across Sources.

**Refresh and Updates need no code of their own.** `LibraryRefreshCoordinator`, `UpdatesChapterLoader`
and the notification handler all fetch through `ExtensionSource.chapters`, so they see the new
language on their next run. The frontier (ADR-0021) is ordinal-based and absorbs every ordinal ever
seen, so:

- switching to a language that lags English discovers nothing, and announces nothing;
- a chapter whose ordinal is past everything seen in any language is new, and is announced. That is
  correct: it is a chapter the reader has not had.
- `applyRefreshedChapterNumbers` recomputes the unread badge from the new list, so a language with
  fewer chapters lowers the badge. Correct: those are the chapters the reader can open.

**Chapter counts.** `ListingCountCache` (24 h TTL) holds counts for ranking (ADR-0004). A count taken
in English is wrong in Spanish, so a language change **invalidates that Source's cached counts**.
Ranking then compares the Spanish count against other Sources as it compares any two Listings; an
English Source with more chapters can outrank Spanish MangaDex for a Work with two Listings. The
per-Work pin is the reader's override, as for any routing they disagree with. This is not a change to
ADR-0004, so it gets no amendment; it is noted in Amendment 12's consequences.

**Empty list.** When the chosen language has no chapters for a title, the detail page says so
("No chapters in Spanish") instead of showing a bare empty list, since discovery filtering (§5) does
not cover titles already saved.

## 7. Open product questions (owner)

**Q1 — one language, or an ordered list with fallback?** §8 passes one value. A list ("Spanish, then
English") suits bilingual readers but means a chapter list with the same ordinal twice, a reader
choice per row, and a §8 change that is not backward-compatible. *Recommendation: one language now;
a list later if asked for.*

**Q2 — the default.** Either the declaration's first language (English for MangaDex) for everyone,
or the device's preferred language when the Source declares it. The second helps a Spanish-phone
reader who never opens Settings, and switches existing readers with non-English phones to a
language they did not pick on first launch after the update. *Recommendation: the first declared
language; the picker is one tap away and nothing changes under anyone.*

## 8. Slices

1. **Host: setting and plumbing.** `SourceLanguageStore`; `ExtensionSource` provider and effective
   language; `language` on `chapters`, `latestUpdates` and the four listing ops for non-`fixed`
   Sources; language in the paging cache key; delete the three `"en"` sites. Unit tests through
   `ExtensionSource` with a stub script that echoes the request.
2. **Host: Settings picker** on the installed Source's row; count-cache invalidation on change;
   detail page empty-language state.
3. **Engine (branch in `proxy-link/mangacarta-sources`, unpublished):** tag mapping;
   `availableTranslatedLanguage[]` on listing ops; declaration `selectable` with the language list;
   bundle v4. Published only on the owner's word.
4. **Docs:** ADR-0003 Amendment 12, Host API Amendment 8, `CLAUDE.md` current state.

Testing beyond unit tests and mutations (live MangaDex in another language on device) is the owner's
testing pass, per the standing "features first, testing last".
