# Filling missing chapters: design

- **Status:** Behaviour approved by the owner (2026-12-26). Hold the merge until after the first release.
- **Decision record:** [ADR-0035](../../adr/0035-a-missing-chapter-is-filled-from-another-listing.md), which owns the numbering rule

If the usual Source goes from 16 to 18 and another linked Source has 17, then 17 is the next chapter, and 18 follows it on
the usual Source. The same applies going backwards.

## 1. What the reader sees

| Place | Filled | Not filled |
|---|---|---|
| Card between chapters | "Chapter 17", then "from WeebCentral" | Today's warning, then **Look on other Sources** |
| Reader's top bar | "from WeebCentral" beside the chapter title | |
| Reader's chapter list | The chapter, in its place, "from WeebCentral" | |
| Title page and full chapter list | The same row as any other, plus "from WeebCentral" | |

- While other Sources are being asked, the card says so in place of the button.
- If a linked Source has the number but counts differently, the warning adds that.
- **Look on other Sources** opens the Add a Source sheet. Once a match is confirmed, the hole is filled at once.
- The button is hidden while private reading is on and the title is unknown to the app, because adding a Source saves the title.

## 2. The pieces

- **`ListedChapter`** is a chapter, the Listing it is read from, and the Source name when it was filled. Its id is the pair.
- **`ChapterNumbering`** and **`ChapterFills.plan`** are pure. They take the usual list and the other lists, and return the chapters to fill.
- **`MissingChapterFinder`** finds the Listings to ask through `FulfillmentCoordinator.candidates`, in its order, fetches
  their lists and calls the plan. `ListingCountCache` keeps the lists, in memory only, beside the counts it already
  keeps. `reconcile` now records the lists it fetched, so the title page does not ask twice.
- **`ReaderViewModel`** holds the usual list and the fills apart. One commit changes the chapter, its pages, its image policy
  and its report target together.

## 3. When other Sources are asked

Only when the usual list has a hole that `ChapterGap` trusts. On the title page that is after the counts have been reconciled;
in the reader it is as soon as the usual list is known. Nothing on screen waits for it. After 10 seconds the answers so far are used, and a later
answer is kept for next time. A Source that failed is not asked again for five minutes. With no network, a
list kept with that Listing's downloads is used.

## 4. When a filled chapter will not load

It gets 20 seconds, not counting time spent on a site check the reader is answering. Then the reader stays on the page they were on, a banner names the chapter and
the Source, and the next swipe goes to the usual Source's next chapter, whose card carries the warning again. The chapter
stays in the chapter list, so it can be tried again by hand.

## 5. Reading modes

- **Webtoon:** the strip runs from 16 into 17 and then 18, with the same cards. The strip still replaces its pages at each chapter, so two Sources' pages are never in one strip.
- **Two pages side by side:** pages are paired within one chapter only, so a pair never spans two Sources. A filled chapter starts its own pairs.
- **Reading direction** belongs to the Work, so it does not change.

## 6. History, Continue, progress

- The history entry names the Listing the chapter was read from. Its new optional `continuesOn` names the usual one. Older entries read as before, and the source-id
  migrations rewrite the new field too, because it holds an ordinary Listing key.
- Home, History and the title page's Continue button reopen the chapter on its own Listing and continue on the usual one. "View Manga Details" opens the usual one.
- History shows one row per title per day, filled chapters included.
- **Fixed on the way:** Continue on the title page sent an unfinished chapter's id to the current Source even when it was read on another one that alone had it.
- Private reading, MyAnimeList, AniList, the unread badge and Updates need no change. A filled chapter passes through the same
  `HistoryStore.record`. Progress only moves forward. The badge and Updates count the lists the Sources publish.

## 7. Downloads

A filled chapter downloads as its own Listing's chapter (ADR-0034). "Next 5 unread" and "All unread" include filled chapters.
They are stored under their own Source, and the title page already lists those as "saved from" that Source.

## 8. Testing

Unit tests cover the rule, the finder, the reader, resume and history. A UI fixture (`-uitest-missing-chapters`) has three Sources: one with holes, one that fills them, and one that can be
added. The UI test reads across a hole in both directions. Mutations cover the numbering rule, the adult check, and the
places where a chapter could be paired with the wrong Listing.
