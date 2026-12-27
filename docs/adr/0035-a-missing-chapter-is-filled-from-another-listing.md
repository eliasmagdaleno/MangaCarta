# ADR-0035 — A missing chapter is filled from another linked Listing, and keeps its own identity

- **Status:** Accepted (2026-12-26)
- **Related:** ADR-0001, ADR-0004, ADR-0013, ADR-0021, ADR-0022 (Amendments 6 and 8), ADR-0027, ADR-0034
- **Design:** [`2026-12-26-fill-missing-chapters-design.md`](../superpowers/specs/2026-12-26-fill-missing-chapters-design.md)

## Context

A Source's list often skips whole chapters that another Source has. ADR-0004 picks one Listing for a title, so the
reader had to notice the hole, switch Source, find the chapter, and switch back. The card between two chapters already
says when a list skips one (`ChapterGap`). The owner asked for the hole to be filled, and approved the behaviour below on
2026-12-26.

Two Sources can also count differently, and then the same number is a different chapter. **A wrong chapter is worse than
none.**

## Decision

1. **The title keeps its usual Listing.** ADR-0004 still picks it. Only the whole chapters `ChapterGap` finds missing are
   taken from another Listing of the same Work, and the reader is then back on the usual one. Extras such as 16.5, and
   chapters after the end of the usual list, are never filled.
2. **Only Listings already linked to the Work are used.** Titles are never matched here. When no linked Listing has the
   chapter, the card offers the existing Add a Source search, where the reader confirms the match.
3. **A filled chapter is always handled with its own Listing.** `ListedChapter` pairs a chapter with its Listing.
   Its pages, Referer, image-load reports, prefetch, download and history entry all use that Listing. A chapter id is
   unique only inside its Listing, so a bare id is never compared or sent across two.
4. **History remembers the way back.** The entry for a filled chapter names the Listing that served it and, in
   `continuesOn`, the usual one. Continue reopens the chapter where it was read and goes on in the usual list. The pin and
   the ranking never change.
5. **The numbering has to agree, on evidence.** The rule is `ChapterNumbering`, below. Any doubt means nothing is filled and
   the warning stays.
6. **Reading never waits.** Other lists are asked for only when there is a hole, in the background, with a time limit, and
   without ever showing a site check. If a filled chapter will not load, it is skipped for this reading session, and the next
   chapter of the usual list takes its place.
7. **A Source hidden by the adult switch is neither asked nor named** (ADR-0022). Files and the reader's own servers neither
   fill nor get filled, because they number by volume, name or position. Neither does a second Listing on the
   same Source, which is usually another edition, such as a coloured one. The two Sources must also be reading in the same language.

## The numbering rule

A number is wrong only when something **before** it was counted differently. There are three ways that happens: the lists
start differently (a prologue is 0 in one and 1 in the other), an extra or a part got a whole number of its own, or one
list counts something else (parts, volumes, seasons). So `ChapterNumbering` looks for each.

The other list must:

1. have a usable number on every chapter, and not mostly skip numbers;
2. have the chapters on **both sides** of the hole, and the missing number itself, exactly once or from different groups;
3. not start at 1 where the usual list starts at 0, or the reverse;
4. have the same extras and parts before the hole. If they differ, both lists must at least end on the same chapter;
5. not be half as long again as the usual list, or the reverse. That is what splitting chapters looks like.

**Titles outrank all of this.** If a chapter title appears once in each list but under different numbers, the numbering is
shifted and nothing is filled. If matching titles sit on both sides of the hole under the same numbers, the numbering agrees, and
points 3 to 5 are not needed.

A Source that is a few chapters ahead or behind is normal, so different ends alone are not a reason to refuse.

## Consequences

- **Some correct chapters are refused.** Examples are a Source far behind the other, or one that lists a prologue the other
  leaves out, when neither has titles. The card then says that another Source numbers its chapters differently.
- **One case still gets through.** If one Source gave an extra its own whole number, and no list shows the extra, no titles
  exist, and the lengths are close, nothing reveals the shift. The card and the chapter list name the Source, so the reader can tell where the chapter came from.
- Read state needs nothing new. It matches by ordinal across the Work (ADR-0027), and progress sync only moves forward.
- The other Sources' lists are kept in memory with their counts, for the same 24 hours, and are never written to disk.
- Everything that opens the reader must hand it the finder, or it will not fill.

## Alternatives rejected

- **Switching the title to the Source with more chapters.** ADR-0004 already ranks on that. It trades the reader's
  preferred scans for two chapters.
- **Merging every linked list into one.** It would replace chapters the usual Source has, mix extras that are numbered
  differently, and turn each numbering disagreement into a visible fault.
- **Putting the Source on `Chapter` itself.** Every existing caller pairs a bare chapter with the title's Listing. They would
  still compile, and would send one Source's id to another.
- **Comparing upload dates.** Sources add old chapters in bulk, so dates say when a list was built, not what is in it.
- **Comparing page images.** Different scans of one chapter differ, and it would download chapters nobody asked for.
