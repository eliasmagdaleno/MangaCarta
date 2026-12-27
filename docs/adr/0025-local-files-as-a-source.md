# ADR-0025 — The user's own files are a compiled Source, `local`

- **Status:** Accepted (2026-09-22)
- **Related:** ADR-0001, ADR-0003 (Amendment 6, [#215](https://github.com/eliasmagdaleno/MangaCarta/pull/215)), ADR-0021
- **Design:** [`docs/superpowers/specs/2026-09-22-local-import-design.md`](../superpowers/specs/2026-09-22-local-import-design.md)

## Context

ADR-0003 Amendment 6 ships the release build with no built-in or bundled content Source, which
leaves an App Store reviewer, and a first-time user, looking at an empty reader. The app needs a
purpose it has on install: reading the user's own CBZ, ZIP and PDF files imported through Files.

Everything the app does with a title — Library, History, read marks, the unread badge, Work
minting — is keyed on a Listing key `(sourceId, mangaId)`. The question was whether imported files
join that model as a Source or get a parallel path.

## Decision

Imported files are served by **`LocalSource`**: a compiled `MangaSource` with the stable id
**`local`**, always registered by `AppComposition` whatever else is installed. Each imported item
is a Listing of `local` whose `mangaId` is minted at import; importing mints a Work exactly as
opening a remote title does (ADR-0001).

- `local` is **not** a browse Source: it appears in Library only, never in the Home source picker.
- `local` Listings **never take part in update polling** (ADR-0021). The Source declares this; the
  refresh coordinator does not string-match the id.
- In v1 a local Work is **not matched** to MangaDex, AniList or MAL.

**Compatibility with ADR-0003 Amendment 6 (#215).** Amendment 6 forbids built-in *content*
Sources. `LocalSource` is not one: it has no catalog, reaches no network, and serves only files the
user chose to import. It carries no third-party content, so it is host functionality in the same
sense as the reader, not an exception to the amendment.

## Consequences

- Library, History, read state and the reader work for local items without a parallel path.
- `LocalSource` is compiled host code, not an Extension: it reads the app container, which the
  Host API deliberately cannot.
- `MangaSource` gains a declared "participates in updates" capability, defaulting to true.
- Matching local Works to external metadata, and a Komga/OPDS client, are future decisions.

## Amendment 1 — EPUB, and a folder to import from (accepted 2026-12-15)

**Status: accepted 2026-12-15, when the owner approved merging #503. It records decisions the owner accepted with the design on 2026-11-10.**

1. **Fixed-layout EPUB is a local format.** Its pictures are copied out as pages. MangaCarta does not
   lay out text, and it refuses copy-protected books rather than trying to open them.
2. **A watched folder is a place to import from, never a Source and never a live dependency.** Pages
   are copied. A folder that is offline, revoked or deleted affects no imported title.
3. **The folder never deletes.** A file that disappears is reported; only the reader deletes a copy. A
   copy the reader deleted is not imported again unless they ask.
4. **Scans run in the foreground only:** at launch, on return to the app, and on request. This does
   not change "local Listings never take part in update polling": a scan imports files and creates no
   update events or notifications.

## Amendment 2 — Import again copies one file before the folder is confirmed (2026-12-16)

Owner's decision, 2026-12-16, shipped in #526. A watched folder's first copy waits until the reader
confirms the number and size of its files. **Import again** on one row copies that file without
confirming the folder: the reader named the file, so there is nothing left to ask. The folder's other
files still wait.

## Amendment 3 — Details can be looked up before a match is confirmed (proposed 2026-12-24)

**Status: proposed. The owner asked for this on 2026-12-24 ("similarly to how … plex … is able to find a
cover art"); merging it accepts it.** It changes the
[matching design](../superpowers/specs/2026-11-09-local-library-matching-design.md), which rules out
"matching local files silently". That rule protects identity and progress, and it still holds.

1. **A lookup is a guess, kept apart from a match.** What is found (`local-details.json`) fills in an
   imported title's cover, summary, authors and genres, and informs recommendations. It never writes an
   external id on the Work, merges Works, links a Listing or reaches progress sync. Only the reader's
   confirmation does, through the existing match path.
2. **The reader is asked once, and it is off until they agree.** A lookup sends the title's name, and
   the author only decides between answers on the device. It goes to MyAnimeList alone, not to installed
   Sources. Files are never sent.
3. **One clear entry, or nothing.** The matcher's threshold and ambiguity guard are unchanged. Entries
   that share a name are told apart by author; a lone entry by somebody else is refused.
4. **The reader's words win.** They can correct the title and author, keep the file's own cover, or say
   "Not this one", which is remembered. The file is never changed.
5. **A file's own genres inform recommendations without any lookup.** This is what helps Western comics,
   which MyAnimeList mostly does not list.

## Amendment 4 — The RAR library is our own copy, without its encryption code (accepted 2026-12-26)

Owner's decisions, 2026-12-26, for version 1.

1. **RAR files are read by a changed copy of Unrar.swift 0.5.4, kept in this repository** at `Packages/Unrar`, not in a separate fork.
   An app cannot switch the encryption code off in a package it downloads, so the exact upstream pin from the
   [CBR/RAR plan](../superpowers/plans/2026-12-08-cbr-rar.md) no longer applies.
2. **The encryption code is left out.** UnRAR brings AES and three old ciphers of its own, which could make Apple ask for a US encryption
   classification. Etoki already refused password-protected archives, so readers lose nothing, and they still see the same message.
3. **`ITSAppUsesNonExemptEncryption` is `NO`**, and stays true only while that code is not in the built app. CI checks the app it builds.
4. The UnRAR license allows this if its paragraph 2 is in the documentation and the source comments. It must never be used to make a RAR archiver.

What was changed, and how to move to a newer version, is in [`ETOKI-CHANGES.md`](../../Packages/Unrar/ETOKI-CHANGES.md).
