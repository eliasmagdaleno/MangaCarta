# MangaKatana engine acceptance brief

Owner approved the Source class `mixed` on 2026-12-06. Coordinator approved the exact
asset origins in message `msg_fe7e31b3a0a0`; publication remains a separate owner gate.
This is an unpublished engine and offline app fixture integration, with no production Source registration.

## Captured evidence and requests

The authoritative captures, unedited bytes, URLs, UTC times, pinned iOS Safari UA and SHA-256
checksums are in [the fixture provenance](../../../MangaCartaTests/__Fixtures__/mangakatana/provenance.json).
Captures use public metadata GETs only: no image downloads, page-script execution, challenges or app reading.
The original home response was HTTP 200 from nginx without Cloudflare headers. Existing no-Referer image
evidence is owned by [the live handoff](../handoff/2026-12-06-coordinator-running.md), not re-tested here.

| Operation | Request and boundary | Server-rendered evidence |
|---|---|---|
| search | `/?search=<encoded query>&search_by=m_name`; later `/page/N?search=...&search_by=m_name` | `#book_list .item`, `h3.title a`, `.wrap_img img`; 20 rows in the captured page, distinct page 2. A no-match query returns 200 with an empty body. |
| popular | `/`, finite, 35 captured entries | `#hot_book` labelled **Hot Manga**, `.item`, site ordering. No fabricated popular sort: `/manga?order=popular` was captured as negative evidence; its dropdown offers only latest/new/A–Z/chapter-count. |
| latestUpdates | `/latest`, later `/latest/page/N` | `#book_list`, each row's first valid `.chapters a` is its newest actual chapter, including fractional chapter IDs. Page 2 is distinct; `/latest/page/99999` is 404. |
| newTitles | `/new-manga`, later `/new-manga/page/N` | New Manga heading and distinct newly added series; captured page 2 is distinct. |
| detail/chapters | `/manga/<series slug.numeric-id>` | `#single_book h1.heading`; `.summary p`, `.authors a`, `.genres a`; `.chapters tr .chapter a`, `.update_time`. The recorded series has 235 ordered chapter rows; no group credits are present, so groups remain absent. |
| pages | `/manga/<series slug.numeric-id>/<chapter token>` | Inline `var thzq=['https://i1.mangakatana.com/.../0.jpg', ...];`, 18 items, consumed by the site's own `thzq[i]` reader code, matching `data-pages="18"`. |
| webURL | `/manga/<series slug.numeric-id>` | Same validated path as detail, without re-encoding existing percent escapes. |

Later-page 404 means exhausted; page-one 404 and detail/chapters/pages errors retain their HTTP status.
An empty site page ends a feed. Nonempty HTML lacking the expected section fails as schema drift.
Search/latest/new cursors hold the site page and row offset; a short site page advances to the next
site page, independent of requested limit. Hot Manga stops within its finite block. Cursors bind to
operation, base origin and exact query with an integrity checksum (not a security credential).

## Identity, parsing and policy

The engine has no baked-in site URL. Configuration provides `baseURL`, `directory`, `pageArray`,
and exact `assetOrigins`; the host independently enforces the declaration's network policy.
Listing IDs retain the complete source path segment, including its numeric suffix and percent-encoded
Unicode (observed in the new-title slug ending `%e2%99%a1.27974`). Chapter IDs retain the Listing
segment plus the full `/c...` token; chapter `c2` under different Listings never collides. Paths reject
decoded separators, traversal, double encoding, queries, fragments and lookalike authorities.

Only inert quoted-string arrays are parsed. Single/double quotes, escaped slashes, Unicode escapes
and a trailing comma are accepted; holes, non-string entries, expressions, function calls, duplicate
declarations, empty/missing arrays, count mismatches and off-list URLs reject the entire chapter.
Inactive HTML-comment scripts/counts and JS comments/string decoys are ignored, preserving active
script raw text. Regexp-expression decoys resembling array declarations are unsupported and fail
closed as ambiguous/invalid data; this engine is not a JavaScript parser. No eval, dynamic
JavaScript, transforms or headers are used.
Comments/scripts are stripped before metadata parsing. Entity decoding preserves encoded title text.
Cover precedence is `data-src`, `lazy-src`, `data-lazy-src`, `src` (real Hot Manga uses `lazy-src`).

The declaration has main-site-only HTTP and browser origins; assets are exactly
`https://mangakatana.com` and `https://i1.mangakatana.com`. No wildcard, `openAssetOrigins`, image reports,
or image headers. `Page.headers` is empty. All engine network requests use `host.http.request`;
browserOrigins exists only for the app's validated webURL opening. Host API minimum is **1.0**:
no reading-mode hint, external IDs, groups or other newer features are emitted. Fixed `en` follows
the [catalog research](../../research/2026-11-30-paperback-catalog.md)'s explicit language classification
and the captured English translated metadata/chapter titles; original Japanese alternate titles do
not change the reading language claim.

Source rating is `mixed`. The captured genre menu explicitly defines **Adult** as adult-only content
including graphic sexual content/nudity, **Erotica** by sexual-content evidence and **Ecchi** as
fanservice. Map Adult/Erotica to `erotica`, Ecchi to `suggestive`, with stronger evidence winning.
Apply only to actual genre labels in a card/detail, never numeric `data-genre` guesses. Absence of
these labels remains **unknown**, including Hot Manga's unlabelled cards. Do not manufacture `safe`.
Discovery therefore hides unknown and adult-rated rows while the adult switch is off, per
[ADR-0022 Amendment 6](../../adr/0022-no-adult-source-in-the-release-build.md); direct/library access remains.

## Verification and stop conditions

The tests use real ExtensionSource, ExtensionRuntime, HostHTTPClient and ExtensionDomainValidator,
with a fake hermetic transport and resolver. They cover real capture parsing, entities/lazy covers,
distinct feeds, full IDs, finite/short/empty/later-404 pagination, bound cursors, HTTP/rate-limit errors,
literal page order, malformed scripts, declaration/host origin refusal, rating filtering, all runtime
exports at Host API 1.0, exact engine pin and preservation of every prior repository bundle.
Synthetic origin/directory/page-array tests prove the script is configured rather than site-bound.

Before simulator validation: strict lint, Swift syntax parsing, JS syntax/execution checks and mutation
configuration validation only. Request the exclusive lease, then merge current app origin/main and
run focused/full unit tests, assertion-backed targeted mutations, restored focused tests/build and
zero-new-warning checks under the brief's exact simulator/toolchain constraints. No UI/live suites.
Keep compact native assertion/count evidence and mutation results; clean only this worker's output.
Never push, open a PR, merge, publish, change host contracts or edit the live handoff.
