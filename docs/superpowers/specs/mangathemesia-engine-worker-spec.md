# Worker brief: MangaThemesia theme engine, first site Thunderscans (turn 1)

Owner roadmap 2026-11-30: after Madara/LilyManga (#451), build a MangaThemesia engine with Thunderscans as its first
Source. The image-Referer host capability is **out of scope** (Host API v1: `Page.headers` stays empty).
Read `CLAUDE.md` first. Report with `worker_done` when finished; report `failed` if any required check below is red or
skipped. **Do not push anything, in either repository.** Report `succeeded` ONLY if every item under "Required checks"
holds and every test named under "Tests" exists and passes.

The model to follow is #451: `madara/engine.js` in the engines repo, `MangaCartaTests/MadaraEngineTests.swift`,
`MangaCartaTests/__Fixtures__/madara/`, `docs/superpowers/specs/madara-engine-worker-spec.md` and
`docs/superpowers/specs/madara-engine-mutations.json`. Read all of them before writing anything. Reuse their structure
(signed cursor, `host.http.request`, error mapping, entity decoding, test harness) rather than inventing a new one.

## Two repositories

1. **App repo**: the current worktree,
   `/Users/eliasmagdaleno/Manga-Reader/.claude/worktrees/mangathemesia-engine-3505c9`, branch
   `claude/mangathemesia-engine-3505c9`. `Secrets.xcconfig` is already copied in and git-ignored; never commit it,
   never `git add -f` anything.
2. **Engines repo**: `/Users/eliasmagdaleno/mangacarta-sources-mangathemesia`, branch `mangathemesia-engine`
   (already created from `origin/main`, which holds the Madara engine). **Before every commit there, check
   `git config user.email` prints `332702946+proxy-link@users.noreply.github.com`; if it prints anything else, stop
   and report `failed`.** Never use `--author`, never change that config.

Paperback/Keiyoushi MangaThemesia code may be read for technique only. **Copy no code from it.**

## Simulator

Use only `MTS iPhone 17 Pro`, UDID `E0DD5F5A-F688-4F0C-8828-D8A9B3E1C868`
(`-destination 'platform=iOS Simulator,id=E0DD5F5A-F688-4F0C-8828-D8A9B3E1C868'`). No other device. Unit tests only;
do not run UI suites.

## What Claude measured on Thunderscans (2026-12-01, plain curl, pinned iOS Safari UA, no challenge)

Base URL `https://en-thunderscans.com`, series directory `comics`.

- **Popular:** `GET /comics/?page=N&order=popular` → 200, 30 cards per page
  (`div.bsx > a[href][title]`, cover `img[src]` inside it, title also in `.tt`). Series URLs are
  `https://en-thunderscans.com/comics/<slug>/`. **Past the last page it is 200 with zero cards** (page 999), not 404:
  an empty later page must end the feed, not error and not loop.
- **`/comics/?order=update`** exists but its cards carry **no chapter link** (the `epxs` is commented out), so it cannot
  feed `latestUpdates` (which needs real chapter ids).
- **Latest updates:** the home page `GET /` has a "Latest Comics" block, `div#manga-posts` (class `latest-updates`),
  with 72 `div.bs.styletere` cards. Each card has the series link and a `div.chapter-list` of up to three chapter
  anchors, newest first, e.g. `<a href="https://en-thunderscans.com/the-postman-walking-through-the-apocalypse-chapter-48/">`
  then a final "All Chapters" anchor back to the series (not a chapter). **An anchor containing `i.fa-coins` is a
  coin-locked (paid) chapter.** `GET /page/2/` returns the same block again (the home page does not paginate it), and
  `/page/999/` is 404. So: `latestUpdates` reads only `/`, pages through its 72 rows with the row offset in the cursor,
  and ends after them; never request `/page/N/`. Each item's `chapterId` is the newest **non-locked** chapter anchor in
  that card; skip a card with no non-locked chapter anchor. Popular and latest must therefore differ, and must be
  tested to differ.
- **Search:** `GET /?s=<query>` (page 1), `GET /page/N/?s=<query>` (later pages), 10 cards per page, same `div.bsx`
  cards. Page 999 is **404** — a 404 on a later page ends the feed; a 404 on page 1 is still an HTTP failure.
- **Detail:** `GET /comics/<slug>/`. `h1.entry-title`; alternative titles in `div.alternative`;
  description `div[itemprop=description]` (has `&#8217;` entities); genres `span.mgen a` (e.g. Action, Drama);
  cover `div.thumb img[src]`; status under `.imptdt` (find it in the fixture).
- **Chapters:** in the detail HTML itself, `#chapterlist li[data-num]` (48 rows for the Postman title), newest first.
  Free rows: `<li data-num="1"><a href="https://en-thunderscans.com/<series-slug>-chapter-1/">` with
  `span.chapternum` ("Chapter 1") and `span.chapterdate` ("February 5, 2026").
  **Locked rows have no `href`**: `<a data-bs-toggle="modal" data-bs-target="#lockedChapterModal" data-id="709335"
  data-coin="50" …>`. Omit locked rows from `chapters` (5 of 48 on that title). Chapter URLs live at the **site root**,
  not under `comics/`: a chapter id is that one root path segment, and validation must reflect that (series ids under the
  directory, chapter ids a single root segment, nothing else accepted).
- **Pages:** `GET /<chapter-slug>/`. Images are not in `<img>` tags; they are in an inline script
  `ts_reader.run({...});` whose JSON has `sources[0].images` (absolute URLs, with `\/` escapes). Chapter 1 of the
  Postman title: one source ("Server 1"), 17 images on `https://en-thunderscans.com/wp-content/uploads/manga/…webp`.
  A locked chapter's page is 200 with **no** `ts_reader.run` — return a clear error, not an empty page list.
- **Images load without a Referer:** `curl` with no Referer returned 200 `image/webp` (also checked 2026-11-30).
  **If any fixture or live check shows images on another host, or needing a Referer, stop and report `failed` with
  the evidence. Do not work around it.**
- **Adult:** the site has an explicit `Adult` genre (2 titles), plus `Ecchi` (3) and `Mature` (4). Declare
  `"adult": "mixed"`. On detail, set `contentRating` from genres: `Adult` → `erotica`; `Ecchi` or `Mature` →
  `suggestive`; otherwise `safe`. Cards carry no genres: leave their rating absent (unknown). Check that the result
  validators accept this; if `contentRating` is not allowed where the spec shows it, report it.
- Cloudflare fronts the site and did not challenge. Transport is **`host.http.request` only**, like Madara
  (`browserOrigins` empty). Make as few live requests as possible: capture fixtures once.

## What to build

### Engine: `mangathemesia/engine.js` in the engines repo

A **generic** MangaThemesia (WordPress `mangareader` theme) engine, engine name `mangaThemesiaTheme`. No site is baked
into the script: base URL, directory and any per-site override come from the declaration's `configuration`.
Capabilities: `search`, `popular`, `latestUpdates`, `detail`, `chapters`, `pages`, `webURL`. No `newTitles`.

Feed rules — review caught each of these in #451, so each needs a test:
1. popular and latest use different requests and return different first items;
2. latest `chapterId`s are chapter ids (root chapter slugs), never series ids;
3. paging continues past a site page shorter than the requested limit (row-offset cursor, as Madara does);
4. a later page that is empty (popular) or 404 (search) ends the feed with no error and no next cursor.

### Index entry: `index.json` in the engines repo

**Append** a new bundle `mangathemesia` (version 1) with one Source `localId: "thunderscans"`, `name: "Thunderscans"`,
engine `mangaThemesiaTheme`, `adult: "mixed"`, `hostAPI.minimum` = the lowest version whose features you use (Madara
used 1.0), `network.httpOrigins` and `assetOrigins` exactly `["https://en-thunderscans.com"]`, `browserOrigins` `[]`,
`languages` fixed `["en"]`, presentation eyebrows like Madara's, configuration
`{ "baseURL": "https://en-thunderscans.com", "directory": "comics" }`, and `scriptSHA256` = SHA-256 of `engine.js`.
Keep the `script` URL pattern of the other bundles (`…/main/mangathemesia/engine.js`).

**Do not change any other byte of `index.json`.** #451's worker rewrote the root index with a wrong MangaDex hash,
which would have broken every MangaDex install. Before committing, `git diff origin/main -- index.json` must show only
added lines for the new bundle (plus the comma that joins it). Update the README's Status line to name Thunderscans
(MangaThemesia theme).

### Tests: app repo

- `MangaCartaTests/__Fixtures__/mangathemesia/`: `engine.js` **byte-identical** to the engines repo copy; `index.json`
  (the mangathemesia bundle only, same shape as `__Fixtures__/madara/index.json`); and real Thunderscans responses
  captured with plain `curl` and the pinned UA: `popular.html` (page 1), `popular-page-2.html`, `popular-empty.html`
  (page 999, the 200-with-no-cards page), `home.html` (latest), `search.html`, `search-page-2.html`, `detail.html`
  (use the Postman title: it has both free and locked rows), `chapter.html` (a free chapter), `chapter-locked.html`.
  Truncate long card lists and chapter lists (keep at least one locked and several free rows; keep the `ts_reader.run`
  script intact); edit nothing else. Add a `mangathemesia/` row to `__Fixtures__/README.md`. Never solve a challenge.
- `MangaCartaTests/MangaThemesiaEngineTests.swift`, added with
  `xcp add-file "$PWD/MangaCarta.xcodeproj" --file "$PWD/MangaCartaTests/MangaThemesiaEngineTests.swift" --targets MangaCartaTests`.
  Model it on `MadaraEngineTests`. Drive the engine through `ExtensionRuntime` and the result validators, offline.
  At least these tests:
  - `testIndexPinsFixtureEngineAndDeclaresExpectedSourcePolicy` — validates with `RepositoryIndexValidator`; engine,
    `adult: mixed`, exact origins, hash equals the fixture engine's SHA-256;
  - `testSearchAndDetailParseThunderscans` — first search titles; detail title, description with decoded entities,
    genres, cover, status;
  - `testDetailContentRatingFollowsGenres` — safe / suggestive / erotica (synthetic detail fixtures are fine);
  - `testPopularAndLatestUseDistinctFeeds` — different URLs (`/comics/?…order=popular` vs `/`) and first items;
  - `testLatestChapterIdsAreNewestUnlockedChapters` — a card whose newest anchor is coin-locked yields the newest
    unlocked one; a card with only locked anchors is skipped; "All Chapters" is never taken;
  - `testLatestUpdatesPagesWithinHomeAndThenEnds` — never requests `/page/N/`, ends after the block;
  - `testPopularRowsAcrossSmallLimitsHaveNoGaps` — paging past a short page, no gaps or duplicates;
  - `testPopularEmptyLaterPageEndsFeed` and `testSearchLaterPage404EndsFeed`;
  - `testPageOne404RemainsHTTPFailure`;
  - `testChaptersOmitLockedRowsAndKeepOrderAndNumbers` — ids are root chapter slugs, numbers parsed, dates parsed,
    order as the host expects (check Madara's test for the expected order);
  - `testPagesComeFromReaderScriptWithinAssetOrigin` — 17 absolute, unescaped URLs, all within the declared asset origin;
  - `testLockedChapterPagesFail` — a clear error, not an empty list;
  - `testForgedCursorIsRejected`, `testMissingDirectoryReturnsInvalidRequest`;
  - `testSameEngineSupportsSyntheticSite` — a second, **synthetic** MangaThemesia configuration (different base URL and
    directory, its own tiny fixtures) works with the same script: proof that nothing is Thunderscans-specific.
- Existing tests must pass **unmodified** (`git diff main -- MangaCartaTests/` shows only your new files plus the README
  row). No `swiftlint:disable`. Zero new warnings in the files you touch. CI builds with Xcode 16.4 / Swift 6.0: use no
  Swift 6.2+ syntax.

## Required checks (all must pass; paste the numbers)

1. Full `MangaCartaTests` on the simulator above: give the XCTest count and the Swift Testing count, by name.
2. SwiftLint on changed Swift files (zsh: `git diff --name-only main | grep '\.swift$' | xargs swiftlint lint`).
3. Mutations with `scripts/mutate.py` (`"runner": "swift"`) against
   `MangaCartaTests/__Fixtures__/mangathemesia/engine.js`, at least **14**, each an edit that breaks real behaviour:
   popular order swapped to update; latest reading `/comics/?order=update` instead of `/`; latest taking the series id;
   latest taking a locked chapter; latest taking "All Chapters"; locked chapter rows kept; row offset not advanced;
   empty later page treated as error or as "continue"; search 404 on a later page treated as error; chapter id accepted
   under the directory; `\/` unescape dropped; asset-origin check dropped; contentRating mapping wrong; cursor signature
   unchecked; entity decoding broken. Save the JSON as `docs/superpowers/specs/mangathemesia-engine-mutations.json` and
   the printed table as `docs/superpowers/specs/mangathemesia-engine-mutations.md`. Every mutation KILLED, or justified
   `equivalent`. After the run, confirm `engine.js` is again byte-identical to the engines repo copy (`shasum -a 256`).

## Commits

- App repo: commit on the current branch (fixtures, test, pbxproj, mutations JSON and table). Check
  `git diff --stat -- MangaCarta.xcodeproj/project.pbxproj` right before `git add`: the four `xcp` entries (the
  synchronized-group reformat is acceptable). Do not push.
- Engines repo: one commit "Add MangaThemesia engine with Thunderscans" after the identity check. Do not push.

## Report

The declaration you wrote; per-operation request URLs; test and mutation tables; the two repos' commit SHAs; the
`git diff origin/main --stat` of the engines repo; anything on Thunderscans that did not match the measurements above.
