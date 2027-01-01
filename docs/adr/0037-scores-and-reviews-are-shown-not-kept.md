# ADR-0037: Scores and reviews are shown, not kept

**Status:** accepted, 2027-01-01 (owner asked for it in version 1)

## Context

The owner wants a title's MyAnimeList and AniList scores and its reviews on the page, above all to help judge a title
found through recommendations. MyAnimeList's official API has a mean score and a count of scorers but no reviews.
AniList's public API has an average score and written reviews, and needs no sign-in to read them (both checked live on 2027-01-01).

[AniList's terms](https://docs.anilist.co/guide/terms-of-use) bar storing its data in bulk and bar competing list services. The owner
judged that Etoki, a reader that sends progress to AniList, does not compete with it.

## Decision

- The title page and the recommendation preview show each site's score on that site's own scale, with the number of scorers.
  The two are never averaged together. A site with no score is left out, never shown as zero.
- Reviews come from AniList only: up to ten, most helpful first, as the writer's one-line summary, score and name. Tapping one opens the
  whole review on AniList. Nothing is scraped from MyAnimeList.
- AniList is asked by MyAnimeList id, once that id is known, through the app's one AniList rate limiter (ADR-0007).
- Its answer stays in memory for an hour (`AniListReceptionCache`) and is never written to disk, to a Work or to a backup.
  MyAnimeList's score is part of its detail record, which was already cached for a day.
- Reviews of a title AniList marks as adult appear only while "Show adult content" is on.
- AniList reports 500 as the number of reviews for every title tried, so no count is shown.

## Consequences

- Opening a matched title now also sends its MyAnimeList id to AniList. The privacy policy says so.
- Etoki now shows words written by other people. Readers still cannot post anything through Etoki, but the App Store
  "User-Generated Content" answer has to be decided again before submission (`docs/app-store/submission-copy.md`).
- A title with no MyAnimeList match shows neither score.
- AniList's terms ask for a commercial licence above $150 of monthly revenue.
