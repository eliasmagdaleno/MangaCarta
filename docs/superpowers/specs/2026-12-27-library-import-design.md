# Bring your library with you: design

- **Date:** 2026-12-27
- **Status:** Proposed. No app code until the owner approves it.
- **Decision record:** [ADR-0036](../../adr/0036-a-tracker-import-stores-nothing-until-a-source-has-the-title.md)

## Recommendation

**Version 1 imports from MyAnimeList only, into a Source the reader already has.** Etoki reads the list, looks each
title up on one Source the reader picks, shows what it found, and adds the titles the reader accepts with their chapters
marked read.

**It keeps no list of titles waiting for a Source.** MyAnimeList already keeps that list. Running the import again skips what is
already in the Library, so a second run does the job a stored waiting list would do.

This differs from the starting suggestion in two ways:

- **No backup format in version 1.** Mihon, Aidoku and Tachimanga all have a MyAnimeList tracker, so readers of those apps who
  use it are already covered. The other readers wait for the first update.
- **No new kind of Library title.** Nothing would be readable before a Source exists, and storing the list raises a question under
  MyAnimeList's agreement (below).

## What the research found

### MyAnimeList (read in the browser, 2026-12-27)

From the [API reference](https://myanimelist.net/apiconfig/references/api/v2#operation/users_user_id_mangalist_get):

| Question | Answer |
|---|---|
| Call | `GET /users/@me/mangalist`, optional `status` filter |
| Page size | 100 by default, 1,000 at most, with `offset` |
| Per title | id, title, other titles, cover, type (manga, manhwa, novel and so on), total chapters (0 = unknown), adult rating |
| Per list entry | status, score, chapters read, volumes read, rereading, updated date |
| Permission | `write:users`, the only one MyAnimeList has. It is the one the API lists for the calls Etoki already makes. |
| Adult titles | "Some APIs" leave them out unless `nsfw=true` is sent |
| Request limit | None published. 403 can mean "too many requests". |

Not tested against a real account. The first build step does that, with the owner's permission.

From the [API agreement](https://myanimelist.net/static/apiagreement.html). This is a plain reading, not legal advice:

- **3(c):** a user's content may be kept on the device only as long as reasonably necessary for the app to work. Keeping nothing
  but the titles the reader accepted is the easy way to respect this.
- **3(e):** content must be removed within 24 hours of a request from MyAnimeList or the user. Undo and removing a title cover it on the device.
- **4(b):** the developer must tell MyAnimeList when the app is released and when it gains substantial new functions. **The owner has to do this.**
- **3(a)(xiv):** no revenue through the API without written permission. This already applies to sync.

### AniList: left out

Its terms page refused our request, and we did not work around that. The project's
earlier research reports a ban on using it for backup or storage. Nothing we have read clearly allows a one-time import.

### Other apps' backups

Read from each project's source unless noted.

| App | File | What helps us | How it reaches an iPhone | Stability and licence |
|---|---|---|---|---|
| **Mihon / Tachiyomi** (Android) | Protobuf, usually gzipped | Titles, categories, chapters with number and read flag, tracker entries with the tracker's title id and last chapter | Copied from the Android phone to Files | Numbered fields, with old ones still read. Apache-2.0. |
| **Aidoku** (iPhone) | Binary property list, `.aib`; older JSON is still read | Titles, categories, chapters, history with a "completed" flag, tracker items with an id | Written to the app's own `Backups` folder | Most sections optional, no format number, only the app version. GPL-3.0. |
| **Suwatte** (iPhone) | JSON | Library, collections, progress, tracker info per title | Written to the app's own `Backups` folder | Has a schema version, and changed shape at 14 and 16. GPL-3.0. |
| **Tachimanga** (iPhone) | **Not stated** in its help pages | Titles, categories, read chapters, history | Files › On My iPhone › Tachimanga › backups | It says it imports Tachiyomi backups, not that it writes them. No licence found. |
| **Paperback** (iPhone) | **Unknown.** Field names come only from a third-party converter for schema 3 | Titles, tabs, chapter markers. No tracker ids seen. | Not documented where we looked | No licence found. |

- **Licence:** we may read a file format, but must not copy GPL code. Write our own reader from a description of the fields.
- **Secrets:** an Aidoku backup can hold sign-in tokens if its owner chose to include them. A reader must never decode its settings.
- **Who would arrive:** iPhone readers come from Aidoku, Suwatte, Tachimanga and Paperback. Mihon readers only arrive when they change phones.
  We have no numbers for any of them. The demand evidence is weak to medium
  (`docs/research/2026-12-26-standing-out.md`, not committed yet).
- **Next format:** Aidoku looks like the best first one: iPhone app, active, readable format, tracker ids. Test it on a real file first.

## The design

### 1. What an imported title is before a Source is installed

It is a row on the import screen, held in memory. It is not in the Library, not saved, and not in a backup.
With no Source, the import page says so before asking for a sign-in or contacting MyAnimeList.

After the reader accepts a match it is an ordinary Library title with a Listing and a Work, so covers, backup, moving Sources
and removal already work.

**Backup files will need more later,** because a file is not a list we can ask for again. That version would add a separate
`WaitingTitleStore`, shown as its own list, never as fake Library titles. `WorkStore` relies on a Work having a Listing, so Works without one are rejected.
Details belong to that design.

### 2. How matches are made

Reuse `SourceTitleSearch` and `SourceMatchGrader`. Move the choosing rule out of `LibraryMigrationModel.apply` so both screens share it.

| Result | What happens |
|---|---|
| The Source gives the same MyAnimeList id | **Ready.** Ticked. |
| One result with a close title, no id | **Check these.** Not ticked. Both titles and covers are shown, with one button to tick them all. |
| Several close results | **Check these.** The reader picks one. |
| Different id, or only weak titles | Not offered as a match. The reader can search by hand. |
| Nothing | **Not found.** |
| Timed out or failed | **Could not check**, with Retry. Never shown as "not found". |

- This is stricter than the move tool, which ticks a single close title by itself. An import also sets read marks, so the reader decides.
- MyAnimeList's other titles are used as spellings. Novels are left out, and the page says how many.
- When the reader accepts a match without an id, the MyAnimeList id is recorded through the existing confirm path
  (`confirmExternalIds`), which refuses conflicts. The app never records one by itself.
- One Source per run, a few titles at a time. The reader can add what is ready before the search ends.

### 3. How "read up to 45" becomes read marks

A title is added only after its chapter list has loaded. If the list fails, the row stays under "Could not check", so no half-finished state is saved.

1. Mark every chapter whose number is 45 or lower, including 12.5. Leave 45.5 unread, because MyAnimeList only counts whole chapters.
2. Never mark a chapter without a number.
3. 0 chapters means no marks, even if the status is Completed or volumes were read. The row says so.
4. If the Source's numbers stop before 45, do not mark anything by default. Say "MyAnimeList says 45. This Source stops at 12" and offer
   **Mark all as read** or **Leave unread**. The Source may be incomplete, or may count volumes.
5. Each row shows the result first: "Marks 45 of 120 chapters as read".

These are normal `ReadMark`s, so ADR-0027 applies them to the title's other Listings by number. Two Sources that number a title differently can
still be wrong, a risk ADR-0027 already accepts.

Statuses map to Reading, On Hold, Planned and Dropped. Etoki has no Completed collection, so the import makes a custom one called "Completed" when needed.
Reading, On Hold and Planned are selected by default. Scores, dates, tags and notes are not imported, because Etoki has nowhere to show them.

### 4. Safety

| Risk | Rule |
|---|---|
| Losing or lowering something | A title already in the Library, by MyAnimeList id or by Listing, is skipped and untouched. Import only adds. |
| Importing twice | Those same skips make the second run change nothing. |
| Undo | One small receipt records the titles, marks and collection the last import added. Undo removes only those. A title read, moved or edited since is kept and named. It needs its own removal by mark id, because "Mark unread" clears the number across the whole Work. |
| Sending progress back | `markRead` does not call the tracker hook; only real reading does. A test must hold this. |
| Analytics | Saving a title reports it when analytics is on. Import must skip that hook, or it would report the whole list. |
| Notification prompt | The first save can trigger it. Hold it until the import ends. |
| Updates flood | The first check of a title is only a baseline and raises nothing. Do not start a refresh of every title right after an import. |
| Adult titles | Ask for all ratings, then drop everything not rated safe while "Show adult content" is off, the rule `LocalDetails` uses. The page says, without a count, that adult titles are left out. Search results pass the existing adult filter too. |
| Large or broken replies | Pages of 500, one at a time, 10,000 titles and 10 MB per reply at most. Build each address from the offset and never follow the `next` link, so the token cannot be sent elsewhere. Any bad page stops with Retry, before anything is added. |
| Leaving halfway | Titles already added stay and are in the receipt. The rest is found again on the next run. |
| Restoring a backup | The receipt is not in the backup and is deleted on restore. |

### 5. Texts that change

- **Privacy policy, MyAnimeList section:** Etoki also reads your manga list when you ask for an import. The list goes from MyAnimeList to your
  device, not to us. The titles you import are searched for on the Source you pick, so **that Source sees them**.
- **Import page:** the same second sentence, before the search starts.
- **App Review notes:** add to MYANIMELIST that a user can import their own list, that Etoki adds only titles
  found on a Source or server the user set up, and that it suggests none.
- **Privacy label:** no new category expected, since the developer receives nothing. Check it against `submission-copy.md` at release.
- **Store description:** one line, "Bring your MyAnimeList list with you", next to the text about Sources. Do not name other reader apps.
- **Sign-in:** signing in to import must not quietly start sending progress. Show that switch on the import page.

### 6. Where it lives

Settings › MyAnimeList has **Import my list**. The empty Library has a small link to the same page. First run stays about importing files.

```text
NO SOURCE YET                      1. CHOOSE
+------------------------------+   +------------------------------+
| Import from MyAnimeList      |   | Import from MyAnimeList      |
| Etoki needs somewhere to     |   | Signed in as reader_1        |
| find your titles. Add a      |   | [x] Reading           38     |
| Source or your own server    |   | [x] On Hold            6     |
| in Settings, then come back. |   | [x] Planned           51     |
|                              |   | [ ] Completed        120     |
| [ Open Settings ]            |   | [ ] Dropped            9     |
+------------------------------+   | Look on:  My Source      >   |
                                   | My Source will see the       |
EMPTY LIST                         | titles you search for.       |
+------------------------------+   | [ ] Send chapters I finish   |
| Your MyAnimeList list has    |   | [ Find 95 titles ]           |
| no manga in it.              |   +------------------------------+
+------------------------------+
                                   3. DONE
2. CHECK                           +------------------------------+
+------------------------------+   | 61 titles added              |
| 70 of 95 checked    [Stop]   |   | 4 already in your Library    |
| Ready (44)                   |   | 18 not found on My Source    |
| [x] Title A   45 of 120 read |   | 12 could not be checked      |
| Check these (17) [Tick all]  |   |            [Try those again] |
| [ ] Title B  ->  Title B!    |   | To look for the rest later,  |
|     Source stops at 12   >   |   | run this again.              |
| Not found (6)            >   |   | [ Undo import ]  [ Done ]    |
| Could not check (3) [Retry]  |   +------------------------------+
| [ Add 44 titles ]            |
+------------------------------+
```

## 7. Size, and launch now or later

| Option | What it takes | Cost |
|---|---|---|
| **A. This design (recommended)** | List call, shared match rule, import screen, receipt and undo, texts | Four small PRs, roughly 1,200 to 1,600 lines with tests |
| B. A, plus a stored waiting list | Also a new store, its page, backup and restore rules, and an answer on 3(c) | About half as much again |
| C. A, plus one backup format | Also B, a file reader, hostile-file tests and real sample files | About double |
| D. Wait for the first update | Nothing now | None |

Sizes are estimates. Under A the release also waits for a test on a real list, a pass on the owner's phone, updated privacy text and a message to MyAnimeList.

A is worth it if the owner wants this at launch: it is the smallest version that truly moves a library, and it stores nothing new except the receipt.
The honest case for D is that a new reader still has to add a Source first, so the import cannot help in the first minute.

### Build order

1. **List call**, with paging, limits and rating filter. Then one read-only run on a real list, with permission.
2. **Rules without screens:** shared match rule, read-mark rule, skip rule, receipt and undo. Mutation tests here, since this can touch a reader's progress.
3. **Import screen** and its entry points.
4. **Texts:** privacy policy, review notes, store line. Then a phone pass with a large list.

### What waits

Backup files (Aidoku first), the waiting list, AniList, scores, matching imported files to the list, updating titles already in the Library, and searching
several Sources in one run.

## Not confirmed

- The list call with a real account: speed, and whether an unrated title has no rating at all.
- AniList's terms, Tachimanga's own file format, and everything official about Paperback's.
- How long a few hundred searches take on one Source, and whether some Sources object.
