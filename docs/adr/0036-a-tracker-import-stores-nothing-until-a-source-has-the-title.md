# ADR-0036: A tracker import stores nothing until a Source has the title

- **Status:** Proposed (2026-12-27). The owner has not approved it.
- **Related:** ADR-0001, ADR-0003, ADR-0007, ADR-0018, ADR-0022, ADR-0027, ADR-0032
- **Design:** [`2026-12-27-library-import-design.md`](../superpowers/specs/2026-12-27-library-import-design.md)

## Context

The owner wants readers to bring an existing library to Etoki in version 1. A Library title belongs to a Source's Listing, and Etoki ships with
no online Sources, so an imported title has nowhere to live at first. MyAnimeList's agreement allows a user's content on the device only as long as reasonably necessary.

## Decision

1. **The first import is MyAnimeList only,** using the sign-in Etoki already has.
2. **Nothing from the list is stored until the reader accepts a match on a Source they added.** The tracker stays the record of the rest, and running
   the import again picks it up.
3. **Only an equal MyAnimeList id counts as sure.** A close title is offered to the reader, never accepted for them.
4. **"Read up to N" becomes ordinary read marks,** on numbered chapters up to N, after the chapter list has loaded. If the list ends
   before N, the reader decides.
5. **Import only adds.** A title already in the Library is skipped. The last import can be undone, except for titles used since.
6. **An import is not reading.** It sends nothing to trackers or analytics, and raises no updates.

## Consequences

- With no Source installed, there is nothing to import into, and the page says so without naming a place to get one.
- Titles that were not found are forgotten when the page closes.
- The Source the reader picks sees the titles searched for, so the page and the privacy policy must say it.
- Importing a backup file will need a store for waiting titles, because a file cannot be asked again. That is a later decision.

## Alternatives rejected

- **A Work without a Listing.** `WorkStore` creates a Work from a Listing and deletes it with its last one. Changing that touches every feature.
- **A stored waiting list now.** It adds a store, backup rules and a retention question, for titles that still cannot be read.
- **A read-up-to number on the Work.** Every screen that asks "is this read?" would need to learn it, and marking one chapter unread would need exceptions.
- **AniList.** We could not read terms that clearly allow it.
