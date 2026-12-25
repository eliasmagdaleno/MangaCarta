# ADR-0033: AniList gets progress sync beside MyAnimeList, on the same queue

**Status: proposed, 2026-12-24.** The owner asked for AniList support that day. Merging accepts it.

## Context

The app already reads public AniList data for genres and recommendations (ADR-0002, ADR-0007).
Readers who keep their list there had no way to send progress.

From AniList's documentation, read 2026-12-24:

- An app that cannot keep a secret signs in with the implicit grant: the token comes back in the
  redirect. It lasts one year, cannot be renewed, and has no scopes, so it gives almost full access.
- The API is free for non-commercial use, and for commercial apps under $150 of revenue a month. It may
  not be used inside a competing list or tracker service.

## Decision

1. **Both services can be signed in at once.** A finished chapter goes to each, on its own.
2. **One implementation of the queue.** `MALProgressCoordinator` and `MALProgressOutbox` serve both.
   Each service has its own coordinator, file, account and client, so one being down or signed out
   does not hold up the other. The `MAL` names stay: renaming them would change much and explain little.
3. **An AniList id comes only from the Work** (`externalIds.anilist`). The id a Source sends with a
   title is MyAnimeList's and is never used here. Progress for a Work without an AniList id waits, as
   it does for MyAnimeList.
4. **Same rules as MyAnimeList:** progress only goes up, an existing entry keeps its status, and a new
   title is added as reading only if the reader allows it.
5. **An entry at AniList's known total counts as sent**, even if the Source numbers its chapters
   further. Otherwise the last chapters of such a title would be retried forever.
6. **The token stays in this device's Keychain,** goes only to `graphql.anilist.co`, and is never part of a
   backup (ADR-0032). After a year Settings asks for a new sign-in and keeps the queue.
7. **No client ID, no AniList.** The row in Settings appears only when the build has
   `ANILIST_CLIENT_ID`. Its redirect address at AniList must be `etoki-anilist://auth`.

## Consequences

- AniList's allowance is shared with recommendations through the one limiter, so a send may wait a
  few seconds behind them.
- Before a release with a client ID: update the published privacy policy, name AniList next to MyAnimeList
  in the App Review notes and the privacy label text (`docs/app-store/submission-copy.md`), and revisit the terms if the app
  ever earns $150 a month.
