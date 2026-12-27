# ADR-0026 — Reading mode is per Work, and the reader sets it

- **Status:** Accepted (2026-09-30)
- **Related:** ADR-0001, ADR-0014, ADR-0025
- **Issue:** [#290](https://github.com/eliasmagdaleno/MangaCarta/issues/290)
- **Design:** [`docs/superpowers/specs/2026-09-30-per-title-reading-mode-design.md`](../superpowers/specs/2026-09-30-per-title-reading-mode-design.md)

## Context

Reading mode (left to right, right to left, webtoon) was one app-wide setting, changed only from
the reader's mode menu. A reader with a left-to-right comic beside right-to-left manga had to flip
it on every switch, and flipping it for one title flipped it for all of them.

## Decision

**A reading mode belongs to the Work** (ADR-0001), not to a Listing. The mode is a fact about the
title, so it follows the reader across Sources — a pin, or a change in the ranking, does not lose
it. Two Sources shipping one title in different formats is real but rare, and keying by Listing
would make the mode seem to vanish on every switch.

**Two tiers, in this order:** the Work's own mode, else the global default.

- **Every change in the reader is per title.** Picking a mode in the reader's menu gives the open
  Work its own mode, even when it equals the default: choosing it on purpose is what pins it. The
  menu's **Default** entry clears it.
- **The global default moves to Settings** (a Reader section). Changing it moves only Works with no
  mode of their own. It keeps the existing `readingMode` key, so no reader's mode changes on update.
- **A local import's ComicInfo seeds the Work's own mode** at import, only if the Work has none:
  `Manga=YesAndRightToLeft` → right to left, `Manga=No` → left to right, `Yes` / `Unknown` /
  absent → nothing. The seeded value is indistinguishable from one the reader chose.
- **Merges carry the mode** to the surviving Work; when both had one, the survivor's wins.

## Consequences

- A reader who used the reader's menu to change the mode *everywhere* now does that in Settings.
- There is no "suggested" tier: nothing records that a mode came from ComicInfo.
- **Source-supplied defaults are not part of this decision.** No Source declares one, and adding it
  is a Host API change. If one lands, it is a third tier between the Work's own mode and the
  global default, and is recorded as an amendment here.
- Files imported before ComicInfo's `Manga` field was parsed are not backfilled.

## Amendment 1 — a Source's `detail.readingMode` seeds the Work once (2026-12-01)

ADR-0003 Amendment 12 lets a Source's Detail result carry a `readingMode` hint. It seeds the
Work's own mode under ComicInfo's rule, **only if the Work has no mode of its own**, plus two
differences that follow from where it arrives:

- **Once per Work, not every time.** A file is imported once; a detail page loads on every visit.
  Re-seeding on each load would make "Default" impossible to keep for a hinted title, which is a
  hint overriding the reader's choice. So a Work that has been offered a hint is remembered
  (`reader.sourceHintedWorks`, merge-resolved like the modes themselves) and never offered another.
- **Staged until the first read.** Viewing a detail page never mints a Work (the same rule as
  `WorkStore.noteListingTags`). A hint for an unminted title is held in memory, keyed by the
  Listing. The reader opens in it, and the first page turn's mint makes it the Work's own.
  A hint staged and never read is lost at relaunch, and the next detail load stages it again.

## Amendment 2 — an EPUB's page direction seeds the Work, like ComicInfo (2026-12-10)

**Status: accepted; implementation pending.** Owner approval is recorded in the
[EPUB and folder plan, question 1](../superpowers/plans/2026-12-09-epub-folders.md#1-owner-answers-2026-12-10).

A fixed-layout EPUB's `page-progression-direction` seeds the Work's own mode: `rtl` means right
to left and `ltr` means left to right. `default`, or no value, seeds nothing. This lets a comic
open in its declared direction without requiring the reader to set it by hand.

It follows ComicInfo's rule exactly: at import, only if the Work has no mode of its own, and
indistinguishable afterwards from one the reader chose. When the EPUB also contains a ComicInfo
with a usable `Manga` value, ComicInfo wins. An existing Work mode is never overwritten.

An EPUB never seeds webtoon mode. The format has no settled way to say it.

## Amendment 3 — a "Long Strip" tag stands in for a missing hint (2026-12-24)

Of the seven engines published on 2026-12-24, one sends `detail.readingMode`. MangaDex does not,
though it tags such titles "Long Strip", so its webtoons opened as pages turning right to left.

When a Source's Detail carries no `readingMode` and one of its tags is "Long Strip", "Webtoon" or
"Webtoons" (any case), the app treats that as a `vertical` hint. Everything in Amendment 1 then
applies unchanged: only a Work with no mode of its own, once, and staged until the first read. A
hint the Source does send always wins.

Tags never hint a paged direction. "Manhwa", "Manhua" and "Web Comic" are not used: they say where
a comic comes from, and many of those have pages.
