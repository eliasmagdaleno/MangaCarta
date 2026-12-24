# ADR-0031 — The chosen cover belongs to the Work

- **Status:** Accepted (2026-12-23)
- **Related:** ADR-0001, ADR-0003 (Amendment 19), ADR-0007, ADR-0024, ADR-0026
- **Plan:** [`docs/superpowers/plans/2026-12-23-volume-covers.md`](../superpowers/plans/2026-12-23-volume-covers.md)

## Context

The owner put volume covers in version 1 on 2026-12-22: where a Source offers more covers for a
title, the reader picks one, "the choice belongs to the Work and is used wherever the app shows it"
(`DESIGN.md`). A Listing's cover is a URL copied into the library, the history and several feeds, so
the choice needs one owner and one rule for which cover wins.

## Decision

**The choice is stored per Work** as the cover's URL and the Listing it came from, in
`CoverChoiceStore`. It follows merges by ADR-0026's rule: the surviving Work's own choice wins. The
saved Listing covers are never rewritten, so going back to the default is only forgetting the choice.

**The Listing is stored because the cover belongs to its Source.** Every load of a chosen cover uses
that exact Source's cover policy, also when the screen is showing another Source's Listing.

**Choosing a cover mints the Work**, like the other deliberate choices (ADR-0007). Looking at covers
does not.

**A choice is used only while it can be undone and loaded.** It is kept but not used while its Source
is removed or turned off, no longer offers covers, or its Listing is no longer part of the Work. The
app then shows the cover it would have shown without a choice, and the choice returns with its
Source, as pins do.

**A chosen cover that will not load costs nothing.** The view falls back to the Listing's own cover
and keeps the choice, because the app cannot tell a deleted image from a bad connection.

**Which covers are offered:** those of the Listing being read, or, if its Source offers none, of the
first other Listing of the Work that has them. One cover is not a choice, so nothing is offered.

## Consequences

- One lookup decides a Work's cover for every screen and the widgets. A new screen that shows a
  Work's cover uses `WorkCoverImage`, not `CachedAsyncImage`.
- Lists that compare Sources keep each Listing's own cover, since that is what is being compared.
- A widget shows the chosen cover once the app has loaded it; widgets never fetch images.

## Alternatives rejected

- **Rewriting the saved cover URL.** The next refresh or a Source switch would overwrite it, and the
  URL would be loaded under the wrong Source's policy.
- **A choice per Listing.** It would vanish on every Source switch, as ADR-0026 found for reading mode.
- **Deleting the choice when its Source goes.** Reinstalling a Source restores everything else.
