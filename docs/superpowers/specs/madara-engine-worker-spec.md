# Worker brief: Madara theme engine, first site LilyManga (turn 1)

Owner decision 2026-11-30: build a Madara engine now, with LilyManga as its first Source; an image-Referer
host capability comes later and is **out of scope** (Host API v1: `Page.headers` stays empty).
Read `CLAUDE.md` first. Report with `worker_done` when finished; report `failed` if any required check
below is red or skipped. Do not push anything, in either repository.

## Two repositories, two worktrees

1. **App repo** — your Orca worktree (branched from `main`). Tests and fixtures go here.
   Copy `Secrets.xcconfig` from `/Users/eliasmagdaleno/Manga-Reader/Secrets.xcconfig` before building and
   confirm `git check-ignore -v Secrets.xcconfig`. Never commit it.
2. **Engines repo** — `/Users/eliasmagdaleno/mangacarta-sources-madara`, branch `madara-engine` (already
   created). **Before every commit there, check `git config user.email` prints
   `332702946+proxy-link@users.noreply.github.com`; if it prints anything else, stop and report `failed`.**
   Never use `--author`, never change that config. Do not push.

Paperback's Madara code (inkdex, GPL-3.0) may be read for technique only. **Copy no code from it.**

## Simulator

Use only `MADARA iPhone 17 Pro`, UDID `E86117E5-EEF3-44FE-BA3D-6EB1A7A30AAD`
(`-destination 'platform=iOS Simulator,id=E86117E5-EEF3-44FE-BA3D-6EB1A7A30AAD'`). No other device.

## What to build

### Engine: `madara/engine.js` in the engines repo

A **generic** Madara (WordPress `wp-manga`) theme engine, engine name `madaraTheme`. No site is baked into
the script: every site fact (base URL, directory path, any selector override) comes from the
declaration's `configuration`. Follow the existing engines' structure and Host API usage —
`weebcentral/engine.js` (browser extraction of HTML) and `mangadex/engine.js` (`host.http.request`) —
and `docs/superpowers/specs/2026-09-02-host-api-design.md` (§2 result shapes, §4.1 HTTP, §4.2 browser).

Capabilities for this turn: `search`, `popular`, `latestUpdates`, `detail`, `chapters`, `pages`, `webURL`.
(`newTitles` only if the site has a clean listing for it; say which you chose.)

What Claude measured on LilyManga on 2026-11-30 (plain GET, Safari UA, no challenge):
- Series URLs are `https://lilymanga.net/comic/<slug>/` (directory path `comic`).
- Search: `GET /?s=<query>&post_type=wp-manga` returns 200; capture it and find the result markup.
- The detail page has **no** chapter rows in its HTML. The list comes from
  `POST /comic/<slug>/ajax/chapters/` (200, an HTML fragment of `li.wp-manga-chapter` rows; 43 for
  `housewife-x-jk`). `host.http.request` allows POST and a same-origin `Referer` on engine requests.
- Chapter pages: `img.wp-manga-chapter-img`, whose `src` has **leading whitespace** — trim it. Images are
  on `https://lilymanga.net/wp-content/uploads/WP-manga/data/…` and load **without** a Referer.
- Genres include `mature` but no explicit-adult genre: declare `"adult": "none"`.
- Cloudflare fronts the site but did not challenge. Choose the transport (browser extraction vs
  `host.http.request` + parsing) per operation and **justify the choice in the report**; whatever you
  choose must be testable fully offline (below).

### Index entry: `index.json` in the engines repo

A new bundle `madara` (version 1) with one Source `localId: "lilymanga"`, `name: "LilyManga"`, engine
`madaraTheme`, `hostAPI.minimum` = the lowest version whose features you use, exact `network` origins
(nothing broader than needed), `languages` fixed `["en"]`, and `scriptSHA256` = SHA-256 of `engine.js`.
Keep the `script` URL pattern the other bundles use. Update the README's Status line to name LilyManga.
Validate the file with the app's `RepositoryIndexValidator` (via the test below), not by eye.

### Tests: app repo

- `MangaCartaTests/__Fixtures__/madara/`: `engine.js` **byte-identical** to the engines repo copy,
  `index.json` (the madara bundle only, same shape as `__Fixtures__/weebcentral/index.json`), and real
  LilyManga responses captured with plain `curl` and the host's pinned UA (search, a popular/latest
  listing, one detail page, its ajax chapters fragment, one chapter page). Truncate long lists; edit
  nothing else. Add a row for `madara/` to `__Fixtures__/README.md`. Never solve a challenge.
- `MangaCartaTests/MadaraEngineTests.swift`, added with
  `xcp add-file "$PWD/MangaCarta.xcodeproj" --file "$PWD/MangaCartaTests/MadaraEngineTests.swift" --targets MangaCartaTests`.
  Model it on `WeebCentralPortTests` / `ExtensionPortHarness` (browser fixtures) and `MangaDexEngineTests`
  (HTTP fixtures). Drive the engine through `ExtensionRuntime` and the result validators, offline. Cover at
  least: the index validates and the declaration decodes (engine, adult, origins); search returns the
  expected first titles; detail has title/description/tags; chapters come from the POST (assert the method,
  URL and that rows are parsed with numbers in the right order); pages are trimmed absolute URLs within the
  declared asset origin; paging cursor drives the next request; a second, **synthetic** Madara
  configuration (different base URL and directory path, its own tiny fixture) works with the same script —
  proof that nothing is LilyManga-specific.
- Existing tests must pass **unmodified**. No `swiftlint:disable`. Zero new warnings in the files you touch.

## Required checks (all must pass; paste the numbers)

1. Full `MangaCartaTests` on the simulator above: give the XCTest count and the Swift Testing count, by name.
2. SwiftLint on changed Swift files.
3. Mutations with `scripts/mutate.py` (`"runner": "swift"`) against
   `MangaCartaTests/__Fixtures__/madara/engine.js`, at least **10**, each an edit that breaks real behaviour
   (wrong directory path join, no whitespace trim, chapter order reversed, POST → GET, paging cursor
   ignored, a selector broken, adult flag, etc.). Save the JSON as
   `docs/superpowers/specs/madara-engine-mutations.json`; paste the table. Every mutation KILLED or justified
   `equivalent`. After the run, confirm `engine.js` is again byte-identical to the engines repo copy.

## Commits

- App repo: commit on your branch (fixtures, test, pbxproj, mutations JSON). Check `git diff --stat` on
  `project.pbxproj` right before `git add`; it should be the four `xcp` entries (the synchronized-group
  reformat is acceptable). Do not `git add -f` anything ignored.
- Engines repo: one commit "Add Madara engine with LilyManga" after the identity check.

## Report

Transport choice per operation and why; the declaration you wrote; test and mutation tables; anything on
LilyManga that did not match the measurements above.
