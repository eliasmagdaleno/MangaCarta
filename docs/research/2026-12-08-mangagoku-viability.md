# MangaGoku viability — not viable: covers need a Referer

Dispatched 2026-12-08 after the owner's answer to the
[MangaKakalot stop](2026-12-08-mangakakalot-viability.md) ("yes, option 1 and no install"):
the owner chose MangaGoku (`https://www.mangagoku.com`) as the Source and asked for no install.
Captures made **2026-12-08 20:25:01–20:27:35 UTC**. This is read-only network evidence, not Source
approval. It contains no engine plan and no content rating; the owner sets the rating.

**Verdict (revised 20:28 UTC): not viable under Amendment 15 as written.** Header-free cover
loads fail: both cover thumbnails, one on `img-r1` and one on `img-r2`, returned 403 with no Referer
(see [Covers](#covers--header-free-loads-blocked)). Amendment 15 keeps covers header-free and may not
be widened by a Source slice, so this goes back to the owner. The original page-route verdict below
still holds as evidence.

**Original verdict (pages only): viable.** Every required route has an unchallenged route on the MangaGoku origin:
search, popular and latest listings, title detail, the full chapter list, and chapter pages.
A page image returned **403 with no Referer** and **200 `image/webp` that decodes, with only
the root Referer `https://www.mangagoku.com/`**. No cookies or tokens were involved. Page images
came from one exact origin, `https://img-r1.2xstorage.com`. This fits
[ADR-0003 Amendment 15](../adr/0003-extension-substrate.md) as written.

## Method

The rules match the MangaKakalot check. Plain `curl` 8.7.1 GETs were made 2–14 s apart, with
one ordinary iOS Safari UA. There was no cookie jar, redirects were not followed, nothing was
executed and no challenge was solved. The only request that carried a Referer was image fetch 12.
To find the chapter-list route, the detail page's 12 static `_next` JS chunks were fetched and
read as text, not run.

UA: `Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1`

## Routes

| # | Operation | URL | Status / type | Result |
|---|---|---|---|---|
| 01 | homepage | `/` | 200 html | Next.js app, server-rendered |
| 02 | search, legacy MangaBox route | `/search/story/one_piece` | **403, `cf-mitigated: challenge`** | blocked; not needed (see 07) |
| 06 | search page, empty | `/search` | 200 html | filter form; SSR props carry `filters.q` |
| 07 | **search** | `/search?q=one%20piece` | 200 html | results server-rendered: `/manga/one-piece`, `/manga/one-piece-kids`, … |
| 03 | **latest listing** | `/manga-list/latest-manga` | 200 html | 24 Listing links; `?page=2` … `?page=4122` |
| 04 | **popular listing** | `/manga-list/hot-manga` | 200 html | 24 Listing links; `?page=2` … `?page=4122` |
| 05 | detail, short title | `/manga/love-algebra` | 200 html | `<h1>`, JSON-LD `"genre":["Romance"]`, all 9 chapter links inline |
| 08 | **detail**, long title | `/manga/one-piece` | 200 html | JSON-LD genres; only 11 of 1388 chapter links inline, behind "Show all chapters" |
| 09 | **chapter list** | `/api/manga/one-piece/chapters?limit=-1` | 200 `application/json` | `success: true`; 1388 chapters, newest first; `pagination: {total:1388, limit:-1, offset:0}` |
| 10 | **chapter pages** | `/manga/one-piece/chapter-1201` | 200 html | 17 page `<img src>` in order, `…/one-piece/1201/0.webp` … `/16.webp` |
| 13 | genre listing (adult signal) | `/genre/hentai` | 200 html | 24 Listing links; `?page=51` last |

Paths are relative to `https://www.mangagoku.com`. Fetches 06–09 were made only because route
02 was challenged and the detail page truncates long chapter lists. Both replacement routes are
on the same origin and unchallenged.

**Search.** The legacy `/search/story/{kw}` route is Cloudflare-challenged, as it is on
MangaKakalot. The site's own client builds `/search?q=…&type=&status=&genres=&sort=&page=`
(`searchHref` in chunk `17kd-k5c9wnm1.js`), and that route is server-rendered. Sorts it
declares: relevance, latest, newest, az, chapters, views, follows, rating.

**Chapter list.** Chunk `283nq7xmd8pek.js` defines `fetchAllChapters`. It calls
`/api/manga/{slug}/chapters?limit=-1` and requires `success` and `data.chapters`. Each item
looks like
`{"chapter_name":"Chapter 1201","chapter_slug":"chapter-1201","chapter_num":1201,"updated_at":"2026-12-03 11:18:54","view":37410}`.
The oldest is `chapter-0` (`chapter_num` 0). Decimal slugs exist, such as `chapter-1200-5`
next to `chapter-1200` and `chapter-1201`. The API carries `chapter_num`, so the slug suffix
doesn't need to be parsed into a number.

**Chapter pages.** Each page image is a plain `<img src="https://img-r1.2xstorage.com/{slug}/{chapter}/{n}.webp" loading="eager">`,
in document order, with alt text `"One Piece Chapter 1201 page N - MangaGoku"`. No lazy-load
placeholder, script decode or alternate server switch was seen in this chapter. One chapter was
sampled, so other chapters may still differ.

## Page images

The same page URL, `https://img-r1.2xstorage.com/one-piece/1201/0.webp`, was fetched twice:

| # | Referer | Status | Content-Type | Bytes | Decodes | Notes |
|---|---|---|---|---|---|---|
| 11 | none | **403** | `text/html` | 1769 (decompressed) | no | Cloudflare **block** page ("Sorry, you have been blocked"), *not* a challenge: no `cf-mitigated` header |
| 12 | `https://www.mangagoku.com/` | **200** | `image/webp` | 236540 (`content-length` matches) | **yes**: VP8 WebP 800×1130; `sips` re-encoded it to PNG at 800×1130 | `cf-cache-status: HIT`; no `Set-Cookie`, no redirect |

So the CDN refuses requests with no Referer and serves the image when the Referer is the root.
No cookie, token, query string or path Referer was needed. No response anywhere in the run set a
cookie. Body 12 was deleted after it was hashed, and no page image is retained or committed.

## Hosts and the bounded Referer contract

| Origin | Role | Contract fit |
|---|---|---|
| `https://www.mangagoku.com` | all HTML and the chapter-list JSON | the only HTTP origin; the root-Referer origin is this exact HTTP origin, serialized `https://www.mangagoku.com/` |
| `https://img-r1.2xstorage.com` | page images (all 17 in sample) and covers (`/thumb/{slug}.webp`) | exact destination origin; listable |
| `https://img-r2.2xstorage.com` | covers only (`/thumb/…`, 5 in the chapter page's side lists) | asset origin for covers; no page image seen on it |

Checks against Amendment 15:

- One fixed origin-only HTTPS Referer: **yes**, `https://www.mangagoku.com/`, which is the
  Source's own HTTP origin.
- Exact destinations: **yes**. Page images came only from `img-r1.2xstorage.com`, with no
  rotating or numbered hosts. Two cover hosts, `img-r1` and `img-r2`, were seen across all pages.
  Whether `img-r2` ever serves pages is unobserved; listing both destinations exactly would cover
  it.
- No per-page or path Referer, cookies, tokens or open assets: **yes**, none were needed.
- Covers: **fail.** Both cover hosts refuse requests with no Referer; see below. Amendment 15
  makes the capability pages-only and keeps covers header-free.

## Adult-content signals (factual; no rating proposed)

- The site-wide genre list, shown on every page, includes **Adult, Ecchi, Erotica, Hentai,
  Mature, Netorare, Pornographic, SM/BDSM, Smut, Yaoi, Yuri, Doujinshi** alongside general
  genres.
- `/genre/hentai` returns 200 with 24 Listings per page and 51 pages, and needs no age gate.
- No age gate, 18+ interstitial or warning appeared on the homepage, detail pages or the hentai
  genre page. There was also no adult flag field in the detail data. The sampled titles' JSON-LD
  `genre` values (`["Romance"]` and One Piece's list) carry no adult tags. So per-title adult
  status would have to come from genre tags, as far as seen.
- Search exposes `genres` and `exclude` filters with a limit of 10 genres, so genre-based
  exclusion is available server-side.

## Evidence

Raw headers, bodies, the JS chunks and `manifest.txt` are in `/tmp/mc-mangagoku-viability/`. All
SHA-256 values are in `SHA256SUMS` there. This is temporary audit material and isn't committed.
Body SHA-256 (decompressed bytes):

```
b14b52208e079b8183ba6a2c7199077591bd363716595a78bf579760554ccb99  01-home.body
0797bff3fec1847646c49f6d076a669563fc06b315aa9b0b21a4225cf7237881  02-search.body
9cff5fb149438a9226d46b58f3146ad257308f7e462557a05f8eee13fa5a6e3f  03-latest.body
b1be144af50be61750bf6d80990b3aaa3b7d842306a132ab99529396c60343fd  04-hot.body
4a13150b8905e1cc51516e71fe622794a472e7371f3c899854553c95aa292c68  05-detail.body
def7c6a93d8b1a415721235cf5eb52c079bf9c93f690e5d0df8dda92763be1a4  06-search-adv.body
228763d0c9f1e25c6be0b8ea7122cea2ebe04137d757969bed0c70033c5eeaa2  07-search-q.body
4c07b7459c63b096f6ff441cd6a02d4a9ece121667a743388fda32bdea04befc  08-detail-long.body
c672460f1d76c4633d04b7f1056204e29f07e43c83de49c2016008b6dc0a79a8  09-chapters-api.body
bc0dc08137e8ca684baca848196419dcacac8d5e672a7c5e0e357c00ac4ec77a  10-chapter.body
62ff51aeb67fd7ba997932ef12fe32e572e91319d39a952e6aa1e74b2edbcbd3  11-img-noref.body
3c4f6965abd96665bd28d601e03cbba084e57fc338a3c3b4143baaf5dc80a45c  12-img-rootref.body (deleted after hashing)
3cfed4453de9ee08808fe7f439f37a11dfac08a86f2e23f9c3d4751e8823f0fa  13-genre-hentai.body
3462a95a7d454fe9d317a8a02aefc1a6bdb87530658f9906f1cd02e12ddd7d62  11-img-noref.headers
3d2dc20d1adb1f7420fed02af753a905dc684f9f25ad42563832dd8ff67415d0  12-img-rootref.headers
```

## Limits of this evidence

- One sample each: one search, one chapter page, one image. Paging past page 1, empty search
  results and decimal-chapter pages were not fetched.
- The site is a Next.js app whose markup and chunk names change with each deploy. The chapter
  JSON API is probably steadier than the HTML class names, but that is a guess.
- This run says nothing about MangaKakalot, other mirrors, or Listing identity carrying over
  between MangaKakalot and MangaGoku.
- Cover loading with no headers was tested afterwards and fails; see below.

## Covers — header-free loads blocked

A follow-up check at 2026-12-08 20:28:50–20:28:54 UTC made two cover GETs. Both cover URLs come
from the captured HTML: `one-piece.webp` from the One Piece detail page (08), and
`jujutsu-kaisen.webp` from the hot listing (04). The rules were the same as above: no Referer, no
cookies, redirects not followed.

| # | URL | Status | Content-Type | Bytes | Decodes |
|---|---|---|---|---|---|
| 14 | `https://img-r1.2xstorage.com/thumb/one-piece.webp` | **403** | `text/html; charset=UTF-8` | 1770 | no: Cloudflare block page ("Sorry, you have been blocked") |
| 15 | `https://img-r2.2xstorage.com/thumb/jujutsu-kaisen.webp` | **403** | `text/html; charset=UTF-8` | 1769 | no: same block page |

Neither response carried `cf-mitigated`. These are hotlink blocks, the same response the page
image gave with no Referer (fetch 11), not interactive challenges. No retry with a Referer or any
other header was made, because the contract does not allow one for covers.

**Consequence.** Under Amendment 15, MangaGoku pages would load and covers would not. Search,
listing and detail rows, and the library, would show no artwork. Amendment 15 says a MangaBox slice
that finds the bound insufficient must return to the owner and may not widen the contract. The
owner's options include accepting coverless Listings, or amending the contract so covers may carry
the same root Referer. The second is a new decision, which this research does not make.

```
0f9fbc91a40e878c934881b95a248d47c692a8936493797218ff741a7d45909c  14-cover-r1-noref.body
412a887c1bac4924f2d9e2ad5bc7822fcd5040a3ff0211df2ee89682942edee0  15-cover-r2-noref.body
7dcf121e34a9bcdee7240e18ffbc9eab73c1c7d4dcd9812c2280afd5deab3c65  14-cover-r1-noref.headers
6f68f667ec6ae58b05b0ee4ccad63406533472ca0b05f4d5ab79fb5a9c14f1da  15-cover-r2-noref.headers
```

## Covers with the root Referer (owner option b)

The owner then chose **option b**: covers may opt into the same root Referer. The owner also set
the content rating to **`mixed`**. The contract change itself belongs in an ADR-0003 amendment,
not in this research doc.

The same two cover URLs were fetched again at 2026-12-09 00:12:24–00:12:28 UTC. The only header
added was `Referer: https://www.mangagoku.com/`. There were still no cookies and redirects were
still not followed.

| # | URL | Status | Content-Type | Bytes | Decodes |
|---|---|---|---|---|---|
| 16 | `https://img-r1.2xstorage.com/thumb/one-piece.webp` | **200** | `image/webp` | 45448 (`content-length` matches) | **yes**: VP8 WebP 280×400; `sips` re-encoded it to PNG at 280×400 |
| 17 | `https://img-r2.2xstorage.com/thumb/jujutsu-kaisen.webp` | **200** | `image/webp` | 31148 (`content-length` matches) | **yes**: VP8 WebP 280×400; `sips` re-encoded it to PNG at 280×400 |

Both responses had `cf-cache-status: HIT`, no `Set-Cookie` and no redirect. **Both covers
loaded.** With covers allowed the same fixed root Referer, the destinations are exactly
`https://img-r1.2xstorage.com` for pages and covers, and `https://img-r2.2xstorage.com` for
covers. Every required route and both image kinds then work. Both bodies were deleted after they
were hashed.

```
a17c3ecca9ab27ac7d5d828cb2cbd9fee0794c16494ce206199223663bd2bc09  16-cover-r1-rootref.body (deleted)
d30a742c843af4d104f535cae4d8abf1ce3a7527fb90c9af2c54bb93b6d25195  17-cover-r2-rootref.body (deleted)
346555e2c2bb98cde684071f92bf951d46b0f29946ce747be0587adfb1f7054f  16-cover-r1-rootref.headers
32375e7cdf87f20daa9b62967ff63a1a09af92f950e21234e3cf6abd77f0b783  17-cover-r2-rootref.headers
```
