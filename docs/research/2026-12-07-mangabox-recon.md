# MangaBox reconnaissance — stopped at a challenged feed

Requested 2026-12-07; controlled captures made **2026-12-08 17:55–17:56 UTC**
(09:55–09:56 PST), after the worker resumed. This is a research brief, not Source approval.

**Result:** MangaKakalot's homepage returned usable HTML, but its advertised Hot Manga feed
returned a Cloudflare challenge. Network investigation stopped there, as the dispatch required.
There is **no currently verified viable first Source** from this run. The earlier recommendation
of MangaKakalot remains a candidate, not an owner selection or an approval to implement.

**Recommendation:** defer engine implementation until a complete Source flow is verified. Keep
MangaKakalot as the provisional first candidate; if the owner prefers a mirror, evaluate MangaBat
next because the earlier research compared its template directly with MangaKakalot's. That is an
order for further evaluation, not evidence of MangaBat's current viability or image compatibility.

## Provenance and stop evidence

Only public document GETs were made. The controlled client was curl 8.7.1, with exact UA
`MangaCarta-HTMLRecon/1.0 (public HTML metadata only)`, no cookies, credentials or Referer,
no redirects followed, and no script execution or subresource requests. No page/cover image
was requested. A preceding web-reader open of the homepage was discovery only: it does not
expose its UA or response status, so the controlled captures below own the evidence.

| Capture | Requested and final URL (identical; no redirect) | Response | UTC time | Body bytes; SHA-256 |
|---|---|---|---|---|
| H | [MangaKakalot homepage](https://www.mangakakalot.gg/) | HTTP/2 200; `text/html; charset=UTF-8` | Server Date `2026-12-08 17:55:42`; completed before clock read at `17:55:43` | 249544; `0258c04f8e0720a8e80aaaf71b00ea9dc32ba58344404bc65d83680900383fcf` |
| P | [Hot Manga](https://www.mangakakalot.gg/manga-list/hot-manga) | HTTP/2 403; `text/html; charset=UTF-8` | Request started `2026-12-08T17:56:19.634950+00:00`; Server Date `17:56:19` | 5386; `6d2ef5e95fe499f2e423f74c397fa29d6b521963328d9a18c28fe2f2425ffc18` |

P's decisive minimal evidence:

```http
cf-mitigated: challenge
server: cloudflare
```

```html
<title>Just a moment...</title>
```

P also contains `_cf_chl_opt` and `challenge-platform`. This is an HTML access challenge,
**not** evidence of a CDN hotlink refusal or an image Referer requirement. No retry with a
different identity, browser challenge, mirror request, script fetch or challenge solving followed.
The stop does not establish that every route or every client is challenged.

Raw document captures, headers and the second request's machine-readable manifest remain local
at `/tmp/mc-mangabox-recon-2026-12-07/`; they are temporary audit material, not committed fixtures.
The fragments and hashes here preserve the relevant evidence without a large HTML dump.

## Structures actually observed

All positive observations in this section come from [H](https://www.mangakakalot.gg/).
Links establish advertised routes, not successful responses from those routes.

| Operation / concern | Captured evidence | Still unknown |
|---|---|---|
| Search | `form[name=frmsearch]`, `input#search_story`; inline `_base_url_search` and JSON-LD SearchAction both name `/search/story/` | Result markup, encoding of spaces/Unicode, empty results, pagination; no search submitted |
| Popular | Homepage carousel has `.slide-caption h3 a` Listing links; menu advertises `/manga-list/hot-manga` | Hot feed structure and pagination blocked by P; homepage carousel is not proof of a pageable popular feed |
| Latest | Homepage `.itemupdate.first` contains a Listing/cover anchor, with chapter links and relative time text; menu advertises `/manga-list/latest-manga` | Dedicated feed response, ordering guarantees, continuation and terminal page |
| New | Menu advertises `/manga-list/new-manga` | Dedicated feed response, sort meaning, paging; never substitute latest for new |
| Detail | Homepage Listing links use `/manga/{slug}`; anchors also carry `data-id` values | Actual detail fields, canonical URL, authors/status/tags, rating signals and chapter-list markup |
| Chapters | Homepage chapter links use another origin, `https://www.mangagoku.com/manga/{slug}/chapter-{suffix}`; a `chapter-9-1` link is labelled chapter 9.1 | Chapter response, ownership validation and canonical path; suffix-to-number conversion must not be guessed |
| Page list | Not fetched | Current reader selector, `src`/lazy attributes, ordering, alternate CDNs, transforms or encryption |
| Pagination | Sidebar advertises `/genre/all?type=latest&state=all&page=1`; no `.pagination` in H | Actual next links, page-size, last-page semantics and search cursor rules |
| Rendering | Homepage Listing, chapter and cover markup is present in response bytes | Other operations' rendering; no conclusion that the whole site is server-rendered |

Minimal structural samples from H (omissions below are explicitly marked):

```html
<link rel="canonical" href="https://www.mangakakalot.gg"/>
<link rel="stylesheet" href="/css/app.css?id=34211bdb6b7984ead6e3">
<form name="frmsearch">
<input id="search_story" autocomplete="off" placeholder="Search manga..." />
```

The source script text, read without executing it, includes:

```js
_base_url_search = 'https://www.mangakakalot.gg' + '/search/story/';
```

One `.itemupdate.first` contains these attributes (intervening markup and title text omitted):

```html
<a data-tooltip="sticky_102733" data-id="102733"
   class="tooltip cover bookmark_check" href="https://www.mangakakalot.gg/manga/love-algebra">
<img src="https://img-r1.2xstorage.com/thumb/love-algebra.webp"
     data-src="https://img-r1.2xstorage.com/thumb/love-algebra.webp"
<a class="sts sts_1" rel="nofollow"
   href="https://www.mangagoku.com/manga/love-algebra/chapter-9"
```

These are attribute fragments, not a complete valid HTML fixture. No synopsis or reading content
is reproduced. The site's original operator and catalogue ownership remain unverified; the
[earlier catalogue assessment](2026-11-30-paperback-catalog.md#ranked-build-list-top-5) describes
this family as an aggregator mainly rehosting licensed releases.

## Exact origin evidence and proposed engine boundary

H contains cover `img` `src`/`data-src` URLs on **`https://img-r1.2xstorage.com`** and
**`https://img-r2.2xstorage.com`**, plus relative site UI images. It contains Listing links on
**`https://www.mangakakalot.gg`** and chapter links on **`https://www.mangagoku.com`**.
These are observed origins, **not a complete declaration allowlist**. No page-image origin has
been established, no linked origin's response has been checked, and cover loading is untested.
Ad, analytics, social and unrelated footer-link origins are not content origins and should not be
added to a declaration merely because they occur in HTML.

The [2026-11-30 research](2026-11-30-paperback-catalog.md#theme-groups-bucket-a) found a shared
CSS bundle and template across four sites. H still advertises that CSS fingerprint. This run
verifies **one homepage template, zero complete Source flows and zero cross-mirror variations**.
It supports a provisional shared engine direction, not a claim that four declarations work.

For a later approved slice, prefer one configuration-backed MangaBox engine with one Source
initially: declaration-owned base origin, separate exact chapter origin when necessary, route
templates for nested Listing/chapter paths, selector profiles and explicit paging rules. Keep
site names and routing out of the host. Whether to deepen `htmlSelectorTheme` or use a separate
engine needs complete operation fixtures first; do not expand a general selector interface from
this homepage alone. Keep opaque identity distinct from chapter ordinal, and reject links outside
the declared origin/path and the requested Listing. A mirror's similar slug is not authority to
rewrite existing Listing identities or switch sites automatically.

Only implement feed operations whose actual semantics and continuation are demonstrated. Parse
the returned page list in document order if later captured; do not execute remote scripts, infer
a page URL pattern, join/split strips, decrypt or substitute an alternate CDN to make it work.
No current capture proves transformations are needed or proves their absence.

## Next feasibility work, within the existing bound

The accepted boundary is [ADR-0003](../adr/0003-extension-substrate.md), Amendment 15, and Host
API Amendment 9, read on `eliasmagdaleno/image-referer-design` during this run. This brief adds
no authority to those decisions. Implementation must wait for the host slice and Source gates.

1. After a coordinator rebrief, finish HTML-only route/identity/pagination reconnaissance for the
   chosen Source. This run's challenge ends its requests; it does not authorize solving the
   challenge or testing alternatives under another identity.
2. Once exact page URLs/origins are known and bounded image feasibility is separately authorized,
   compare a small, recorded sample without Referer and with **one fixed HTTPS origin-only
   Referer ending `/`**, chosen from that Source's exact HTTP/browser origins. Determine which
   referring origin is appropriate from evidence; do not assume MangaKakalot's root works for
   chapters linked to MangaGoku. Destinations must be exact, nonempty and covered by assetOrigins.
3. Use a bounded real **GET and decode**, recording final URL/status/type, bytes, dimensions and
   decode result without retaining reading images. HEAD alone cannot prove success: it has no
   representation body to decode, may be handled differently, and a 200 can still contain HTML,
   corrupt bytes, an oversized image or scrambled content. Inspect the decoded sample only under
   that later authorization; successful decode alone does not prove correct page composition.
4. Check representative covers **without headers**, because the capability covers pages only.
   Stop and return concrete evidence if covers require headers, the page requires a chapter/full
   path/query Referer, auth/cookies, a transform/decryption or an image redirect. Do not widen the
   capability, populate Page.headers, use arbitrary headers, or combine it with openAssetOrigins.

Root-only image success, exact page CDN coverage and any cover-header need remain **unproven**.
The [live handoff's historical MangaBat no-Referer 403](../superpowers/handoff/archive/2026-12-06-coordinator-running.md)
does not establish any of those facts. Later transport keeps redirects refused, cookies off,
32 MiB streaming and 100 MP predecode caps, disclosure before persistence and Source/policy/URL
cache isolation. The owner's final installed-Source/device pass remains separate.

## Later acceptance and mutation targets — not run here

- Complete operation fixtures with provenance: search (including encoding and empty results),
  popular/latest/new distinct routes, detail/chapter metadata, page-list order, terminal paging,
  challenge/rate-limit/error documents. An error document must fail explicitly, never masquerade
  as an empty catalogue. Prove independent pagination state per operation/query.
- Identity assertions: nested chapter suffix survives round trip, chapter belongs to the requested
  Listing, decimal label does not get silently truncated, duplicate rows deduplicate without
  losing order, and wrong-origin/path or malformed URLs fail closed. Mutate route construction,
  origin acceptance, Listing ownership and decimal parsing; require named assertion failures.
- Extraction assertions: lazy/real image attributes beat placeholders; ad images and inactive
  script decoys are excluded; exact page order survives. Mutate selectors, attribute priority,
  ordering, feed route selection, next-page recognition and challenge detection.
- Run the real engine through offline Host API integration with declaration origin checks and
  Source-id stamping. Add a second configuration fixture only after actual second-site evidence
  demonstrates reuse. Preserve published baseline `d481f39c21ad6f3182df00b1441a63e3fb811e3c`
  and all older bundles in the later engine work; publication remains its separate owner gate.
- Host 1.6 transport/cache/disclosure proofs belong to that host slice. Later Source integration
  must exercise its actual declared policy, covers unchanged, refusal of redirects, retry and
  paged/webtoon paths without relaxing that contract. Native tests/mutations require the lease;
  none were run here. Use `scripts/mutate.py`; infrastructure failures are ERROR, not kills.

## Smallest owner question packet

1. **Which first Source should the next evaluation target?** MangaKakalot remains the earlier
   recommendation, but its challenged Hot Manga route prevents a viable-first recommendation now.
   Alternatives documented previously are [MangaBat](https://www.mangabats.com),
   [MangaNato](https://www.manganato.gg) and [MangaNelo](https://www.nelomanga.net). All three are
   **unrechecked in this run**; none is a verified fallback or an implicitly approved Source.
2. **For that chosen Source, what declared content rating: `none`, `mixed`, or `adultOnly`?**
   The research bucket and earlier mirror grouping are not a rating decision. The worker and
   coordinator must not choose it. Per-Listing adult handling also needs real metadata evidence.

Coordinator review precedes the parent/owner questions. No app/engine code, complete fixtures,
native builds/tests, simulator operations, engine worktree, dependency installation, publication,
push, PR or device reading check was performed.
