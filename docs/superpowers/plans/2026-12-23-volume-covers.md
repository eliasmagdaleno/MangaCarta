# Volume covers

The last version 1 piece of the UI overhaul: where a Source offers more covers for a title, the
reader picks one and the app shows it everywhere for that Work. The look is owned by `DESIGN.md`
("Rotating Cover"), the wire contract by the Host API design (Amendment 11), the decisions by
[ADR-0031](../../adr/0031-the-chosen-cover-belongs-to-the-work.md) and ADR-0003 Amendment 19.

## What existed (checked 2026-12-23)

- No Source, engine or Host API operation returned more than one cover. A Listing has one `coverURL`.
- MangaDex has the data: `GET /cover?manga[]=<id>`. One title had 24 covers for 12 volumes in three
  languages, another 116, so results need paging and a language label.
- Every screen drew the cover from its own saved copy of the Listing's URL, each with its own
  `registry.coverImagePolicy(for:)` call.

## Where a Work's cover is drawn

| Surface | View |
|---|---|
| Library | `BookmarksView` |
| Home rails, See all, search | `MangaRail`, `CategoryGridView`, `PagedMangaGrid` |
| Home: For you, Continue reading, updates | `RecommendationCarousel`, `ContinueReadingCard`, `WorkUpdateRow` |
| History, Updates | `HistoryView`, `UpdatesView` |
| Moving titles to another Source | `LibraryMigrateSheet` |
| Widgets | `WidgetSnapshotBuilder`, `WidgetSnapshotPublisher` |
| Title page | `MangaDetailView`, through the rotating cover |

Left alone on purpose: lists that compare one Source's copy with another (`AddSourceSheet`, the
Source choice in `MALHubCandidateRail`), where the Listing's own cover is the evidence, and
MyAnimeList art, which is not a Listing's cover.

## Slices

1. `covers` operation, Host API 1.8, validation, `MangaSource.covers(mangaId:)`.
2. `CoverChoiceStore`: the per-Work choice and the one place that resolves a Work's cover.
3. `WorkCoverImage`: the one view that draws it, falling back when the chosen image fails. All
   surfaces above except the title page; widgets use the same resolver.
4. MangaDex engine v5. Published separately, with the owner's OK.
5. After the rotating cover merges: the title page's cover, "Choose cover" and the picker.
