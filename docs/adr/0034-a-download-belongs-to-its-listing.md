# ADR-0034 — A download belongs to its Listing, and goes through the Source's own rules

- **Status:** Accepted (2026-12-26)
- **Related:** ADR-0001, ADR-0003 (Amendments 3, 8, 9, 13, 15), ADR-0004, ADR-0022 (Amendment 6), ADR-0025, ADR-0027, ADR-0032
- **Design:** [`2026-12-26-chapter-downloads-design.md`](../superpowers/specs/2026-12-26-chapter-downloads-design.md)

## Context

Pages are read over the network and kept only in a cache that iOS may empty. The owner put chapter downloads in
version 1 on 2026-12-26, for every Source. A saved chapter outlives things a page load does not: the network, the Source,
and the ranking that chose that Source.

## Decision

1. **Every Source can be downloaded from.** One constant in code can narrow this to the reader's own servers or turn it
   off. It stops new downloads only; saved chapters stay readable and deletable.
2. **A download belongs to one Listing's chapter,** by exact Source id, title id and chapter id. It is never used in
   place of another Listing's chapter, even one with the same number.
3. **A download needs neither its Source nor the network to be read.** Disabling, removing or replacing a Source deletes nothing.
4. **Downloads use the one image path the reader uses.** Referer, cookieless loads, address checks, size limits, server
   sign-in and image-load reports apply unchanged. There is no second downloader.
5. **Downloads run while the app is open,** plus the short time iOS gives on leaving. The
   screen stays on while the Downloads page is showing and a download is running (owner, 2026-12-26). They never present a site check.
6. **A finished folder is the record.** Files live in Application Support, excluded from device backups and from the
   Etoki backup file, and only the reader deletes them.
7. **A download is something the reader saved.** The adult-content switch does not hide it. It mints no Work and
   records no reading, so it also works during private reading.

## Consequences

- Long downloads need the app open. iOS 26's continued-processing task can lift this later without changing the rest.
- After a switch of Source, the same chapter can be saved twice. Both sizes are shown, and the reader decides.
- A Source that is gone leaves files the app cannot fetch again, so deleting them states that.
- Everything that opens the reader must get its Source from the shared function, or it will miss saved chapters.

## Alternatives rejected

- **A background `URLSession`.** It cannot apply the peer-address check or the streaming size cap, so it would be the
  second downloader that point 4 forbids.
- **Importing downloads into the Local library.** It would create a second Work for the same title and split its history.
- **Making the page cache permanent.** It is keyed by URL, some Sources' URLs change on every request, and it has no
  idea which pages make a chapter.
- **Matching a download by chapter number across Sources.** Read state accepts that risk (ADR-0027); showing different pages
  than the ones asked for is worse than a wrong read mark.
- **One index file.** If it were damaged, the app would lose track of every download on the disk.
