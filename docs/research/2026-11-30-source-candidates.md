# Which content Sources to add next (2026-11-30)

Research for the question "which 5–10 Sources are most worth adding next, and in what order?"
Read-only: no code changed. Code references are to `main` at `172691c` and to the engines
repository checkout at `~/mangacarta-sources` (`index.json`, bundles `mangadex-api` v3 and
`html-selector` v2).

**The short answer:** the strong candidates are fewer than ten. The best next Source isn't a new
site. It's **MangaDex in more languages**, which is almost entirely configuration. After that come
the self-hosted servers the queued Komga/OPDS feature already reaches (**Kavita**, **Suwayomi**), then
a few small, stable JSON sites. The big official services (MANGA Plus, WEBTOON) are blocked twice
over. The host lacks a capability each one needs, and their terms forbid this kind of access.
Most large scanlation aggregators were shut down in 2025–2026.

## Terms used here

- **Engine**: a JavaScript bundle run by `ExtensionRuntime`. A **Source** is an engine plus a
  `SourceDeclaration` (its configuration, allowed network origins and content class). "Fits an
  existing engine" means a new declaration only, with no new JavaScript.
- **Origin**: scheme + host (+ port), for example `https://api.mangadex.org`. Declarations list
  them statically. The host refuses anything else.
- **Aggregator**: a site that collects scanlations or rips from many places and hosts them
  without a licence. **Scanlation**: an unofficial fan translation.
- **Referer header**: a request header naming the page that asked for an image. Some image
  servers refuse requests that lack it.
- **Image scrambling / XOR encryption**: the site serves page images whose bytes or tiles are
  shuffled or encrypted, and its own app un-shuffles them. The host can only display images as
  delivered. It can't transform their bytes. This is what shelved comix.to.

## What the host can and cannot do (the constraints every candidate is measured against)

From `docs/superpowers/specs/2026-09-02-host-api-design.md`:

- `http` supports GET/HEAD/POST to **declared HTTPS origins only**, and redirects are rechecked.
  It **rejects `Authorization`, `Cookie` and `User-Agent`** headers, so a Source can't log in
  (§4.1). Engines may send `Referer`/`Origin` on their own `http` calls.
- **Page images carry no headers.** `Page.headers` "must be absent or empty in Host API v1" (§2.5),
  so a CDN that requires a Referer on image loads can't be read.
- **No byte-level image transform** of any kind (no descrambling, no decryption).
- `browser.extract` runs injected JS in an off-screen WebView, **one extraction at a time
  globally** (§4.2). It handles Cloudflare challenges by showing a sheet in the foreground
  (§9), and returns `interaction_required` in the background.
- **Private-network and plain-HTTP destinations are rejected** after DNS (§10). That's why home
  servers are a compiled Source, not an engine (`2026-11-09-komga-opds-source-design.md` §2.2).
- Asset origins may use one leftmost wildcard (`https://*.mangadex.network`) since Host API 1.2 (§10).
- Languages: `fixed`, `selectable` or `mixed` (§8). **But the app only ever passes `"en"`.**
  `HomeViewModel.swift:93,131` and `HomeView.swift:213` hard-code it, and
  `ExtensionSource.chapters` passes no language at all (`ExtensionSource.swift:331-334`). So
  `selectable` is validated but has no reader-facing control yet.

The two existing engines:

- `mangadexApi` already reads `request.language || "en"` for chapters and updates
  (`mangadex/engine.js:181,259`).
- `htmlSelectorTheme` (WeebCentral) is a **generic selector theme**: paths, pagination style and
  CSS selectors live in the declaration's `configuration`, and it extracts through
  `browser.extract`. A server-rendered HTML site with stable markup could in principle be a new
  configuration of it. No candidate below turned out to be that kind of site with an acceptable
  policy posture.

## Summary table

| # | Candidate | Kind | Fit | Policy risk | Recommendation |
|---|---|---|---|---|---|
| 1 | **MangaDex, more languages** | Scanlation host with an official API and an Acceptable Usage Policy (AUP) | Existing engine: one-line engine change + new declarations; or a small host change | Same as today's MangaDex (`mixed`) | **Do first** |
| 2 | **Kavita** (self-hosted) | Open-source home server, OPDS-PSE | Covered by the queued compiled Komga/OPDS Source; no engine | Low (reader's own files) | Make it an explicit test target of the OPDS feature |
| 3 | **Suwayomi** (self-hosted) | Open-source server running Mihon extensions, OPDS-PSE | Same as Kavita | Low for the app; the server may proxy piracy sites (the reader's choice) | Same as Kavita |
| 4 | **Dynasty Reader** (dynasty-scans.com) | Yuri scanlation hub with JSON endpoints | New small JSON engine | Unlicensed scanlations; `mixed` | Recommend, after 1–3 |
| 5 | **Cubari gists** (cubari.moe) | Proxy for scanlator-published JSON series lists | New engine, origin problem | Unlicensed scanlations; `mixed` | Maybe; needs a host decision on origins |
| 6 | **Internet Archive** (archive.org) | Non-profit library; public-domain and user-uploaded comics | New JSON engine, image path unverified | Mixed licensing; niche catalogue | Spike only |
| 7 | **Flame Comics** | Scanlation group site, static JSON | New engine | Unlicensed scanlations of mostly unlicensed manhwa | Optional; low priority |
| — | **MANGA Plus** (Shueisha) | Official, free first/last 3 chapters, 9 languages | **Blocked**: XOR-encrypted images | Official content, but terms bar reverse engineering; high App Store complaint risk | Not now; the strongest argument for an image-transform capability |
| — | **WEBTOON** | Official, free, multilingual | **Blocked**: image Referer | Terms explicitly ban scraping | Not now |
| — | Comick, Bato, MangaFire, Asura, Mangakakalot family, TCB, VIZ, NamiComi, GlobalComix, Comikey, Tapas, Manga UP!, Kagane | various | see "Rejected" | | Rejected |

## Ranked shortlist

1. **MangaDex in more languages.** MangaDex's API filters chapters by `translatedLanguage`, and
   the published engine already sends `request.language`. The only reason the app reads English
   alone is that nothing passes another language. Spanish, Brazilian Portuguese, French,
   Indonesian and other readers get a whole catalogue with no new engine, no new site and no new
   policy obligations. MangaDex's AUP (credit groups, honour rate limits, no ads) is already met
   for English per `docs/research/2026-09-22-mangadex-engine.md`, and it applies the same way to
   every language. This is the cheapest large gain available.

2. **Kavita, via the queued Komga/OPDS Source.** The OPDS design already names Kavita
   ("its OPDS docs describe 'OPDS-PS' support", `2026-11-09-komga-opds-source-design.md` §2.1)
   and notes that Kavita puts each user's key in its OPDS URL (lines 141 and 227). Adding Kavita costs nothing beyond making sure the
   OPDS feature is tested against a real Kavita server. Legally it's the cleanest kind of Source:
   the reader's own files.

3. **Suwayomi, via the same OPDS Source.** Suwayomi-Server's README lists "OPDS and OPDS-PSE
   support" at `/api/opds/v1.2` ([README](https://github.com/Suwayomi/Suwayomi-Server)). It's
   attractive because one self-hosted server gives the reader every site Mihon's extensions
   support, including scrambled ones, since the server does the work. Our app never talks to those
   sites. The trade-off: the app becomes a front end for whatever the reader's server proxies.
   That's the reader's choice on their own hardware, and it's the same posture as Paperback's
   Komga client.

4. **Dynasty Reader.** It's a long-running yuri hub: the group formed in 2005 per
   [Fanlore](https://fanlore.org/wiki/Dynasty_Scans), a community wiki. It serves plain JSON by appending
   `.json` to pages. `https://dynasty-scans.com/chapters/added.json` returned `chapters`,
   `current_page` and `total_pages` (1846 pages), and no bot check appeared on a plain fetch.
   That makes it a small, clean JSON engine with numbered pagination and probably a single origin.
   Its genre focus fills a real gap that MangaDex covers unevenly. Content is **unlicensed
   scanlation**, the same category as MangaDex, and carries explicit `NSFW` tags, so it would be
   `mixed`.

5. **Cubari gists.** Scanlators publish a JSON description of a series on GitHub Gists, and Cubari
   ([cubari.moe](https://cubari.moe/)) is "an image proxy" that "hosts none of the content". A
   gist engine would read that JSON directly. The catch is origins. Each series can point images
   at any host (imgur and others), and the host requires declared origins. Without a policy
   decision, a declaration would be limited to a fixed list (say `i.imgur.com`), and the reader
   couldn't paste in an arbitrary gist. Worth it only if the owner wants a "follow a scanlator's
   own feed" feature.

6. **Internet Archive (spike first).** Legal public-domain material and a documented metadata API
   (`https://archive.org/metadata/{identifier}`,
   [md-read](https://archive.org/developers/md-read.html)), with a published bot policy:
   descriptive UA, honour 429 / `Retry-After`
   ([bots.html](https://archive.org/developers/bots.html)). But comics there are mostly whole
   CBZ/PDF files, and whether single page images can be served from an asset origin like
   `https://*.us.archive.org` is **unverified**. Keiyoushi's extension for it is new (version code 0,
   two commits in the last year). Catalogue quality for manga is low. Run a one-day spike before
   committing.

7. **Flame Comics (optional).** Keiyoushi reads it from static JSON files (`latest.json`,
   `browse.json`, per-series JSON) at a modest rate limit, with a single image CDN
   (`cdn.flamecomics.xyz`). Technically an easy engine. But it's a scanlation group's own site,
   a category where domains move and groups shut down (see Asura, below). Only if the owner wants
   manhwa coverage MangaDex lacks.

**Not on the list but worth a decision:** MANGA Plus is the one official, free, multilingual
service with a large catalogue. It's blocked by one host capability, byte-level image decryption,
the same one comix.to needs. If the owner ever builds that capability, MANGA Plus is the reason
to. But Shueisha's terms bar reverse engineering, so building it for MANGA Plus is mainly a policy
question, not a technical one (see its section).

### First slice for the top pick (MangaDex languages)

Smallest version that ships value, with no host change:

1. In `mangadex/engine.js`, fall back to the declaration's own language when the host passes
   none: `request.language || context.source.languages.values[0] || "en"`. The runtime
   already gives engines `context.source.languages`; see `ExtensionRuntime.swift:545-548`.
2. Add declarations `mangadex-es`, `mangadex-pt-br`, `mangadex-fr` (owner picks), each
   `languages: {mode: "fixed", values: [...]}` with the same origins and `adult: "mixed"`, in the
   same bundle (bundle version 4).
3. Check that a MangaDex title saved from two language Sources resolves to one Work (ADR-0001)
   instead of duplicating. That's the real risk, and it's the first open question below.

The better long-term shape is one `selectable` MangaDex Source plus a reader language setting
that the host passes to `chapters` and `latestUpdates`. That's a host change in
`ExtensionSource.chapters`, `HomeViewModel`/`HomeView` and Settings, and it is slice 2.

## Per-candidate detail

### 1. MangaDex, more languages

- **Offers:** the same catalogue as today's English Source, in every language scanlators publish.
  MangaDex documents a `translatedLanguage[]` filter on chapter feeds
  ([API docs](https://api.mangadex.org/docs/)). Per-language catalogue sizes were **not measured**.
- **Fit:** existing engine. The engine uses `request.language || "en"`
  (`mangadex/engine.js:181,259`). The host passes a language only for non-`fixed` modes
  (`ExtensionSource.swift:390-392`), and never for `chapters` (`:331-334`). See the first slice above.
- **Policy:** unchanged from the English Source. The AUP duties (group credit, rate limits,
  at-home reports) are already met per `docs/research/2026-09-22-mangadex-engine.md` and
  CLAUDE.md "Image-load reports". `mixed` class, as today (`index.json`). App Store risk: the same
  as today's MangaDex, no more.
- **Stability:** high. Keiyoushi's MangaDex extension had 27 commits in the last 12 months, 2 of
  them fixes or domain changes (method below). A search summary reported large DMCA removals
  on MangaDex; that is **unverified** here, but it means some titles may have gaps in any language.
- **Evidence:** engine and host behaviour verified in code. Language filter verified in
  MangaDex docs. Catalogue per language not measured.

### 2. Kavita and 3. Suwayomi (self-hosted)

- **Offers:** whatever the reader has on their server. Kavita for their own files. Suwayomi for
  anything the reader's installed Mihon extensions reach.
- **Fit:** not an engine at all. The accepted design makes home servers a **compiled** Source,
  because engines can't reach private addresses or send `Authorization`
  (`2026-11-09-komga-opds-source-design.md` §2.2). Kavita is named there with its OPDS-PS support
  and its API key in the OPDS path. Suwayomi serves OPDS v1.2 + PSE at `/api/opds/v1.2`
  ([README](https://github.com/Suwayomi/Suwayomi-Server)). Whether Suwayomi's feed layout matches
  what the Komga-first design expects (series → book entries with PSE links) is **unverified**.
  It needs a real server.
- **Policy:** the reader's own server. App Store risk is low. Paperback ships a Komga client
  (per the OPDS design §Purpose). Suwayomi can proxy piracy sources, but the app sees only an
  OPDS feed on the reader's network.
- **Stability:** a protocol, not a site. It breaks only if the server changes its OPDS output.
- **Evidence:** Suwayomi's OPDS support comes from its README via a search result. Kavita comes
  from the OPDS spec's citation of the Kavita wiki (not re-fetched today).

### 4. Dynasty Reader

- **Offers:** English yuri manga and doujinshi from many groups. Explicit tags (`NSFW`,
  `Moderate amounts of sex`) are applied as ordinary tags. Freshness and image quality were
  **not measured**.
- **Fit:** new engine (JSON). `chapters/added.json` returns `chapters[]` (`title`, `series`,
  `permalink`, `tags[]` with `type` ∈ Series/Scanlator/Author/…), `current_page`, `total_pages`.
  Scanlator tags map onto chapter `groups` (Host API 1.2). Keiyoushi requests a per-chapter
  `{permalink}.json` for pages and rate-limits to 1 request/second. Inferred from its source, so
  per-chapter JSON and image origins are **unverified**. No Cloudflare seen. No login needed.
  Content rating would come from tags, since there's no rating field.
- **Policy:** unlicensed scanlations. No terms, about or bot page is linked from the homepage, so
  there's no stated policy on third-party clients either way. `mixed`. App Store risk: moderate,
  the same kind as MangaDex.
- **Stability:** the group dates to 2005 ([Fanlore](https://fanlore.org/wiki/Dynasty_Scans)).
  Keiyoushi: 18 commits in 12 months, 2 fix-ish.
- **Evidence:** homepage and `added.json` fetched directly. Everything else comes from
  Keiyoushi or Fanlore.

### 5. Cubari gists

- **Offers:** scanlator-published series as JSON on GitHub Gists, plus imgur albums. Cubari
  itself "hosts none of the content" ([cubari.moe](https://cubari.moe/)).
- **Fit:** new engine. Gist JSON is read from `raw.githubusercontent.com` (or via Cubari).
  Images live wherever the scanlator put them. The **missing capability** is reader-supplied or
  open-ended asset origins, which the URL policy forbids by design (§10). With a fixed origin
  list, it's a curated feed only. The gist schema's field names were **not verified**. Cubari
  links to a Reddit guide instead of a spec.
- **Policy:** unlicensed scanlations. `mixed`. Cubari also proxies nhentai, which must not be
  reachable.
- **Stability:** Keiyoushi: 14 commits in 12 months, 1 fix-ish. Gists themselves are stable.
- **Evidence:** homepage fetched. Schema unverified.

### 6. Internet Archive

- **Offers:** public-domain comics, magazines and user uploads. Legal status varies per item.
- **Fit:** new JSON engine. Metadata API verified
  ([md-read](https://archive.org/developers/md-read.html)). The bot policy asks for a descriptive
  User-Agent and for honouring 429/`Retry-After`
  ([bots.html](https://archive.org/developers/bots.html)). The host sends URLSession's default
  UA, which names the app but isn't a stable descriptive string (`HostHTTPClient.swift:13` only
  forbids engines from setting one). It surfaces `Retry-After`. Page images: **unverified**. Items are usually archives or PDFs, and
  single-page delivery would go through per-item `ia*.us.archive.org` servers, which a
  `https://*.us.archive.org` wildcard could cover.
- **Policy:** the terms page body didn't load ([terms.php](https://archive.org/about/terms.php)).
  Unverified. User uploads include unlicensed manga, so an engine should restrict itself to
  collections it can vouch for. Content class unknown.
- **Stability:** high as an institution. Keiyoushi's extension is new (2 commits, version code 0).
- **Evidence:** developer pages fetched. Image path and terms unverified.

### 7. Flame Comics

- **Offers:** a scanlation group's own English releases, mainly manhwa.
- **Fit:** new engine. Keiyoushi reads static JSON (`latest.json`, `browse.json`, per-series
  JSON), handles a stale build id, rate-limits to 2 per 2 seconds, and gets images from
  `https://cdn.flamecomics.xyz`. No Cloudflare or image transform seen in Keiyoushi's source.
- **Policy:** unlicensed scanlation. Terms not checked. App Store risk moderate.
- **Stability:** 16 commits in 12 months, 1 fix-ish. Domain is `.xyz`, history not checked.
- **Evidence:** Keiyoushi source only. Not fetched directly.

### MANGA Plus by SHUEISHA (blocked)

- **Offers:** official Shueisha manga, launched 28 January 2019, in English, Spanish, Thai,
  Indonesian, Brazilian Portuguese, Russian, French, Vietnamese and German. "The first three
  chapters and the three most recent chapters of all titles" are free. MAX subscription since
  October 2023 ([Wikipedia](https://en.wikipedia.org/wiki/Manga_Plus), secondary).
- **Fit:** **blocked.** The API is protobuf (an engine could decode it in JS, at some size cost).
  Page images are XOR-encrypted, with a per-page key that Keiyoushi passes in the URL fragment and
  decrypts in an interceptor. Inferred from Keiyoushi's `MangaPlus.kt`/`Dto.kt`, not observed.
  **Missing capability:** a declared byte-transform step in the image pipeline (XOR with a key
  from the page record). XOR is the simplest possible transform. Medium-sized host work, plus
  cache-key and security design, and the same capability comix.to needs.
- **Policy:** official and licensed, but the
  [Terms of Use](https://mangaplus.shueisha.co.jp/terms/eng/) ban "Reverse engineering,
  decompilation or disassemble" (Art. 9(1)(4)) and "Unauthorized access to and/or manipulation"
  (Art. 9(1)(5)). They don't name third-party apps or scraping. Decrypting their images in an
  unofficial app is hard to square with Art. 9. **App Store risk: high**: a rights-holder
  complaint about a named publisher's content is a classic removal trigger.
- **Stability:** Keiyoushi: 25 commits in 12 months, 7 fix-ish. The API changes often (endpoint
  names like `rankingV2`, `web_homeV4`).
- **Evidence:** terms fetched directly. Encryption inferred from Keiyoushi.

### WEBTOON (blocked)

- **Offers:** a very large official catalogue, free, multilingual. Size not verified.
- **Fit:** **blocked.** Keiyoushi sets `Referer` to the mobile site on requests. Image CDNs that
  need a Referer can't be read, because page headers are forbidden in v1 (§2.5). That WEBTOON's
  image CDN enforces it is **inferred, not tested**. Listing pages are server-rendered HTML,
  which would fit the selector theme.
- **Policy:** [Terms](https://www.webtoons.com/en/terms) Sec. 6(b)(iii) bans "unauthorized
  'crawling,' 'scraping,' or harvesting of content". **App Store risk: high.**
- **Stability:** Keiyoushi: 21 commits in 12 months, 4 fix-ish.
- **Evidence:** terms fetched directly. Referer requirement inferred.

## Rejected and why

| Site | Why dropped | Evidence |
|---|---|---|
| **Comick** | Shut down 16 Sept 2025. Live "comick.live/.art" domains are clones; Keiyoushi labels its extension "Comick (Unoriginal)". | [Anime Corner](https://animecorner.me/comick-shut-down-manga-piracy-site/), [Distractify](https://www.distractify.com/p/what-happened-to-comick); Keiyoushi `all/comicklive` |
| **Bato.to** | Shut down January 2026 after a CODA complaint led to a criminal investigation in China. Keiyoushi's "Bbato" points at a `bato1.co.uk` copy. | [Wikipedia](https://en.wikipedia.org/wiki/Bato_(website)), [Piracy Monitor](https://piracymonitor.org/case-study-how-a-china-japan-collaboration-shut-down-bato-to-worlds-largest-manga-piracy-operation/) |
| **MangaFire** | Piracy aggregator. Request signing (Keiyoushi `VrfSigner`), a challenge solver, and XOR image handling. Blocked several times over. 34 commits / 12 mo. | Keiyoushi `all/mangafire` |
| **Asura Scans** | Scrambled images (Keiyoushi `scrambledImageInterceptor`), most churn of any site checked (35 commits, 10 fix-ish). Unlicensed scanlation. | Keiyoushi `en/asurascans` |
| **Mangakakalot / Natomanga family** | Piracy aggregator with many mirror domains, merged images and alternate CDNs (Keiyoushi interceptors). | Keiyoushi `en/mangakakalot` |
| **TCB Scans, Mangapill** | Unlicensed copies of titles officially licensed (Jump titles are on MANGA Plus and VIZ). Primary purpose is piracy. | Keiyoushi; general 2026 crackdown ([TorrentFreak on TMO](https://torrentfreak.com/korean-rights-holders-behind-takedown-of-manga-piracy-giant-tumangaonline/)) |
| **VIZ** | Official, but login for most chapters and unscrambled bitmaps in Keiyoushi. | Keiyoushi `en/vizshonenjump` |
| **NamiComi** | Official and API-shaped, but its [terms](https://namicomi.com/_/terms) §3.1(f) bar access "through automated or non-human means", and there are no public API docs. | fetched directly |
| **GlobalComix** | Licensed, with a public JSON API at `api.globalcomix.com/v1`, but its [terms](https://globalcomix.com/terms-of-use) say "You agree not to use or launch any automated system". Free reading is partial (Gold subscription). | fetched directly |
| **Comikey** | Licensed, but only the first few chapters are free ([FAQ](https://comikey.com/faq/)), and image links are decrypted in a WebView (Keiyoushi). | search + Keiyoushi |
| **Tapas** | Needs a Referer. Pay/wait model. Terms URL returned 404 and help returned 403, so policy is unverified. | Keiyoushi `en/tapastic` |
| **Manga UP!** (Square Enix) | Protobuf plus image decryption plus login in Keiyoushi. | Keiyoushi `all/mangaup` |
| **Kagane** | Unknown operator. Integrity tokens in Keiyoushi suggest anti-scraping. 25 commits, 10 fix-ish. | Keiyoushi `all/kagane`; no reputable reporting found |
| **TuMangaOnline, Mangajikan** (non-English) | Shut down in 2025–2026. | [TorrentFreak](https://torrentfreak.com/korean-rights-holders-behind-takedown-of-manga-piracy-giant-tumangaonline/), [TorrentFreak](https://torrentfreak.com/piracy-giant-mangajikans-website-closed-after-185m-visits-in-may-alone-250613/) |

The pattern matters more than any one row. Three of the largest aggregators (Comick, Bato,
TuMangaOnline) disappeared within about five months. An engine for an aggregator should be
expected to die with no warning. That's a reason to prefer APIs and protocols over sites.

## Method and evidence notes

- **Keiyoushi** (`keiyoushi/extensions-source`, **Apache-2.0**, verified via the GitHub API) was
  read as a reference for how each site is accessed. No code is quoted. "Commits in 12 months" =
  commits touching `src/<lang>/<name>` since 2025-11-30. "Fix-ish" = commit subjects matching
  fix/domain/broken/cloudflare/image. That's a rough churn signal, not a breakage count. Keiyoushi
  version codes look reset recently (MangaDex is at 5), so they weren't used. Paperback, Aidoku and
  Suwayomi extension repos were **not** consulted.
- No endpoint was probed beyond the public pages named. No images were requested.
- Secondary sources (Wikipedia, Fanlore, Anime Corner, TorrentFreak) are marked as such where used.

## Open questions for the owner

1. **Language Sources vs one selectable Source.** Is a "MangaDex (Español)" Source acceptable as
   slice 1, given that the same MangaDex title may appear as two Listings? Or should the host
   gain a reader language setting first (`selectable` mode, slice 2)? Which languages?
2. **Scanlation policy.** MangaDex is already unlicensed scanlation with a cooperative API. Are
   Dynasty and Flame acceptable on the same footing, or should the public engines repository stay
   MangaDex-only plus legal sources?
3. **Byte-level image transforms.** Build them at all? They unlock MANGA Plus and comix.to, but
   the main official target forbids exactly that in its terms. Recommendation: no, unless a
   licensed partner asks for it.
4. **Open-ended asset origins** (for Cubari gists). Accept a reader-confirmed origin list per
   followed series, or keep the static-origin rule absolute?
5. **Suwayomi.** Treat it as a first-class tested target of the OPDS feature? It's the cleanest
   way to give readers "every site" without the app talking to any of them.
