# MangaKakalot viability — not viable: required routes are challenged

Dispatched 2026-12-08 after the owner chose MangaKakalot as the first MangaBox target, rated
`mixed`. Captures made **2026-12-08 20:08:29–20:09:11 UTC**. This is read-only network evidence,
not Source approval. It follows [the 2026-12-07 recon](2026-12-07-mangabox-recon.md).

**Verdict: not viable as briefed.** Every required MangaKakalot route except the homepage
returned a Cloudflare challenge (`HTTP 403`, `cf-mitigated: challenge`, `<title>Just a
moment...</title>`): search through both of its routes, the latest listing through both of its
routes, and title detail. No unchallenged alternative exists on the MangaKakalot origin for
search, listing or detail. The dispatch's stop rule applied. **No page image was fetched**, so the
Referer comparison was not run. No engine plan is proposed.

## Method

Plain `curl` 8.7.1 GETs, 3–11 s apart. Each request used one ordinary iOS Safari UA (below), no
cookie jar, no Referer, and did not follow redirects. Only one non-document request was made: the
site's static `fsearch.js`, fetched to find a second search route. Nothing was executed and no
challenge was solved. No other identity, proxy or mirror was tried.

UA: `Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1`

## Routes

| # | Operation | URL | Status | Challenged |
|---|---|---|---|---|
| 01 | homepage | `https://www.mangakakalot.gg/` | 200 `text/html` | no |
| 02 | search (page) | `https://www.mangakakalot.gg/search/story/one_piece` | 403 | **yes** |
| 03 | latest listing | `https://www.mangakakalot.gg/manga-list/latest-manga` | 403 | **yes** |
| 04 | latest listing (genre route) | `https://www.mangakakalot.gg/genre/all?type=latest&state=all&page=1` | 403 | **yes** |
| 05 | title detail | `https://www.mangakakalot.gg/manga/love-algebra` | 403 | **yes** |
| 06 | static script, read only | `https://www.mangakakalot.gg/js/fsearch.js?v=1.0.1` | 200 `application/javascript` | no |
| 07 | search (autocomplete JSON, found in 06) | `https://www.mangakakalot.gg/home/search/json?searchword=one_piece` | 403 | **yes** |
| 08 | chapter page | `https://www.mangagoku.com/manga/love-algebra/chapter-9` | 200 `text/html` | no |

The 2026-12-07 recon had already found `/manga-list/hot-manga` challenged. With this run, the
MangaKakalot origin serves the homepage and static assets, and challenges every catalogue
route that was tried. `fsearch.js` shows how the site's search builds keywords: lowercase, with
punctuation and spaces turned into `_` (`change_alias`). That transform was used for 02 and 07,
so the 403s are not caused by a malformed query.

The homepage carousel and update rows are the only unchallenged catalogue data. They are a
fixed snapshot with no paging, and they do not stand in for search, a pageable listing or
detail.

### Chapter pages — observed, not pursued

Fetch 08 was made before the detail result had been read. It is recorded here and nothing
was built on it. The chapter page on `https://www.mangagoku.com` was **not** challenged. Its
canonical URL is itself. It links a `https://www.mangagoku.com/manga/love-algebra` Listing page,
which was not fetched. Its `<img>` tags reference 88 URLs under
`https://img-r1.2xstorage.com/love-algebra/…`, apparently page images, and thumbnails under
`img-r1`/`img-r2.2xstorage.com/thumb/`. So the likely page-image destination is a single exact
origin, `https://img-r1.2xstorage.com`, which a bounded Referer declaration could list. That is
unverified, because no image was requested.

Using MangaGoku's own detail and listing routes in place of MangaKakalot's would mean treating
a different site as the Source. That is an owner decision, like a mirror switch, and this run
did not make it.

## Hosts

| Origin | Role seen | Reachable here | Fits bounded Referer contract? |
|---|---|---|---|
| `https://www.mangakakalot.gg` | homepage, search, listing, detail | homepage only; catalogue routes challenged | moot: required routes blocked |
| `https://www.mangagoku.com` | chapter pages (linked from MangaKakalot) | yes (one chapter page) | would be the candidate root Referer `https://www.mangagoku.com/`; untested |
| `https://img-r1.2xstorage.com` | covers (`/thumb/`), apparent page images | not requested | exact single origin, listable; untested |
| `https://img-r2.2xstorage.com` | covers (`/thumb/`) | not requested | exact, listable; covers need no Referer per contract; untested |

No evidence of rotating or unbounded image hosts in the one chapter observed. Header
requirements for images are **unknown**: neither the no-Referer fetch nor the root-Referer fetch
was made.

## Evidence

Raw headers, bodies and a manifest are in `/tmp/mc-mangakakalot-viability/` (`manifest.txt`,
`SHA256SUMS`). They are temporary audit material and are not committed. No page images exist
there. Body SHA-256 (decompressed bytes):

```
627dd9adb2f54a23015ef75e10f4489fe3b0c4196ea0eaabf75f1aac4713babf  01-home.body
9dcb7f71de3de151800e922eca38ba4801b8d9959921064c81a3110fd4bcc815  02-search.body
65915332515b131e8a0aeff16a1ae604c295a44d41618eeb1c2e496a96ad06ec  03-latest.body
9f4e8dfeeb10d03956688546c5d7a0d99b637dc8dc9f8de660817e67053a3444  04-genre-all-latest.body
88dd3e58694069f116c1773f86856949d0e966e32b07bb070b3d8bfa94540fdf  05-detail.body
cb0123a30cd309251e59ceb1780a1f1eb8d669413b7c50e98a5ad888e2e4b724  06-fsearch-js.body
e7e3914d8b06414cf4bac2e9658a148d082c2994f6c25ea7ddb6b02578aae5ac  07-search-json.body
f2e37c106e4933261648a13dd89bb49f371b4cf22a21038ad50d109e0a3cbbdf  08-goku-chapter.body
```

Each 403 body is a Cloudflare challenge document (`_cf_chl_opt`, `challenges.cloudflare.com`
in its CSP). Each one's headers carry `cf-mitigated: challenge` and `server: cloudflare`.

## What this leaves for the owner

The host has no way to clear an interactive challenge for a background extension fetch. The
shared WebView challenge sheet exists for HTML-scraping Sources, but using it is a
product decision and the dispatch excluded it. So MangaKakalot as briefed cannot be the first
MangaBox Source. These are options, not recommendations made by this run:

1. Choose a different first target (MangaBat, MangaNato or MangaNelo). Each needs its own run
   of this check. None was contacted here.
2. Treat MangaGoku, MangaKakalot's own chapter host, as the Source, if its search, listing and
   detail routes are unchallenged. That is a new target, so it needs the owner's approval.
3. Accept challenge-gated routes through the WebView challenge sheet. This changes the Source's
   behaviour and needs an owner decision and its own design.
