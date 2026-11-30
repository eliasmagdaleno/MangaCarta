# Paperback's Source catalogue, sorted by fit to MangaCarta's engines (2026-11-30)

Read-only research. No code was changed. This report **adds to**
[the source-candidates report](https://github.com/eliasmagdaleno/MangaCarta/pull/445)
(`docs/research/2026-11-30-source-candidates.md` on branch `docs/source-candidates-research`, "PR #445"
below). That report covers the host's limits and gives per-site detail for MangaDex, Flame, MANGA Plus,
WEBTOON, Mangapill and others. Neither is repeated here.

**The short answer.** Paperback's current catalogue is **88 entries**: 30 in bucket A, 21 in B,
10 in C and 27 in D. Most of the value sits in **shared WordPress themes**. One Madara engine reaches 16
safe-for-work sites in five languages. One MangaThemesia engine reaches four. MangaBox is four mirrors of
a single large catalogue. Every one of these sites is small or an aggregator, though, and **none can be
served by today's `htmlSelectorTheme` without engine work.** Each theme needs its own engine, or a
generalised selector engine. Ten Sources are dead or blocked, five of them dead outright.

## Words used here

- **Engine / Source / declaration**: as in PR #445. A *configuration* is a new `SourceDeclaration` for an
  existing bundle, with no new JavaScript.
- **Theme**: a WordPress (or similar) site template that many unrelated sites install. Sites on the same
  theme share URL shapes and HTML markup, so one engine can serve all of them, with per-site settings
  (domain, a path prefix, a few selector overrides).
- **Madara**: a commercial WordPress manga theme ([theme folder `themes/madara`](https://lhtranslation.net)
  appears in its sites' HTML). **MangaThemesia** (Paperback calls it "MangaStream / MangaReader"): another
  WordPress manga theme (`themes/mangareader`, reader script `ts_reader.run(...)`). **MangaBox**: the
  Mangakakalot family's shared site code. **Liliana** and **MangaWorld**: smaller shared themes.
- **Aggregator**: hosts other people's scans or rips without a licence. **Rehost of licensed releases**:
  an aggregator whose catalogue is mostly titles that have an official release (Jump titles, DC/Marvel,
  Japanese raws).
- **CF column**: `y` means the response came through Cloudflare (a `cf-ray` or `server: cloudflare`
  header) and the page loaded. `y!` means a plain GET got Cloudflare's **interactive** challenge
  ("Just a moment…", HTTP 403). The app can only clear that in the foreground WebView sheet, so
  background update checks for that Source would return `interaction_required` (Host API §9).
  `n` means no Cloudflare was seen.
- **Bucket**: A, B, C or D, defined in the task. For rows Paperback rates `ADULT`, bucket D means
  adult-*focused*, judged from the name, the home page title and Paperback's rating. Those rows are
  listed, not ranked.

## Where the catalogue comes from

Paperback's own site doesn't list any repositories. Its
[third-party extensions page](https://paperback.moe/getting-started/adding-content/third-party-extensions)
says third-party extensions "are not developed or maintained by the Paperback developers". The only
first-party content extension is **Paperback (Komga)** in
[`Paperback-iOS/extensions-default`](https://github.com/Paperback-iOS/extensions-default)
("The default repo bundled with Paperback 0.8"). The older
[`Paperback-iOS/extensions`](https://github.com/Paperback-iOS/extensions) holds only trackers (Anilist,
MangaUpdates, MyAnimeList) and was last pushed 2023-07-20, so those aren't listed as rows.

In practice the catalogue is **Inkdex**. Its [installation page](https://inkdex.github.io/installation)
tells readers to add one registry URL, `https://inkdex.github.io/extensions/0.9/stable`. That registry
([`inkdex/extensions`](https://github.com/inkdex/extensions), "combining all extensions from the Inkdex
community into a single repository") is built from the per-theme repositories below. Each repository's
published index (`…/0.9/stable/versioning.json`) was read to get the Source list:

| Repository | Licence | Sources | Index built |
|---|---|---|---|
| [inkdex/general-extensions](https://github.com/inkdex/general-extensions) ("unique, non-generic themes") | GPL-3.0 | 22 | 2026-11-30 |
| [inkdex/madara-extensions](https://github.com/inkdex/madara-extensions) | GPL-3.0 | 29 | 2026-10-06 |
| [inkdex/mangastream-extensions](https://github.com/inkdex/mangastream-extensions) | GPL-3.0 | 7 | 2026-10-06 |
| [inkdex/mangabox-extensions](https://github.com/inkdex/mangabox-extensions) | GPL-3.0 | 4 | 2026-10-06 |
| [inkdex/liliana-extensions](https://github.com/inkdex/liliana-extensions) | GPL-3.0 | 3 | 2026-10-06 |
| [inkdex/mangaworld-extensions](https://github.com/inkdex/mangaworld-extensions) | GPL-3.0 | 2 | 2026-11-07 |
| [inkdex/tracker-extensions](https://github.com/inkdex/tracker-extensions) | GPL-3.0 | 2 (trackers) | 2026-11-03 |
| [inkdex/extensions](https://github.com/inkdex/extensions) (combined registry) | none stated | 68 (union of the above, minus one name clash) | 2026-11-30 |
| [karrot0/KakarotExtension](https://github.com/karrot0/KakarotExtension) | MIT | 18 | 2026-11-06 |
| [Paperback-iOS/extensions-default](https://github.com/Paperback-iOS/extensions-default) | GPL-3.0 | 1 (Komga) | — |

Licences come from the GitHub API (`license.spdx_id`). **The GPL matters.** Porting GPL-3.0 code into
`proxy-link/mangacarta-sources` would put that repository under the GPL. These repositories were read
for *technique* only (which URLs a site uses, whether it scrambles images). No code is quoted here, and
none should be copied into an engine. The registry has one name clash: Madara's `ManhuaPlus`
(manhuaplus.com) and Liliana's `ManhuaPlus` (manhuaplus.org) share an id, so the combined registry
lists only one of them (68 rather than 69).

## All Sources

Liveness was checked on 2026-11-30 with one plain `GET` of each home page, using a Safari user-agent
and following redirects. No challenge was solved. Sitemaps and WordPress REST totals give the title
counts ("about N titles"), as `<loc>` entries in the site's own `wp-sitemap.xml` / `sitemap_index.xml`.
They are rough. Theme attributions come from Paperback's repository layout, cross-checked against
markers in the live HTML (`themes/madara`, `wp-manga`, `themes/mangareader`, `class="bsx"`,
`themes/liliana`). For sites behind `y!`, the live theme could not be confirmed. Technique notes come
from each Source's Paperback directory, linked from its name.

| # | Source | Domain | Lang | Bucket | Theme / engine it would share | CF | Alive 2026-11-30 | Note |
|---|---|---|---|---|---|---|---|---|
| 1 | [AllManga](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/AllManga) | [allmanga.to](https://allmanga.to) | en | **C** | — | y | yes | Page list arrives AES-GCM encrypted (`tobeparsed`) plus a client-crypto bootstrap. Missing: in-engine decryption (JavaScriptCore has no WebCrypto). Aggregator. |
| 2 | [Atsumaru](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/Atsumaru) | [atsu.moe](https://atsu.moe) | en | **B** | own engine | y! | challenge | Interactive Cloudflare on a plain GET, so background refresh would return `interaction_required`. |
| 3 | [FlameComics](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/FlameComics) | [flamecomics.xyz](https://flamecomics.xyz) | en | **B** | own engine (JSON) | y | yes | Scanlation group's own site; static JSON. Already assessed in PR #445 (#7). |
| 4 | [HiveToons](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/HiveToons) | [hivetoons.org](https://hivetoons.org) | en | **B** | own engine (JSON API `api.hivetoons.org`) | y | yes | Scanlation site with a JSON API (`posts`, `chapters`, `query`). Image Referer unverified. |
| 5 | [LNori](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/LNori) | [lnori.com](https://lnori.com) | en | **D** | — | y | yes | Light novels (text). MangaCarta has no novel reader. |
| 6 | [MangaDemon](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/MangaDemon) | [demonicscans.org](https://demonicscans.org) | en | **B** | own engine (PHP HTML) | y | yes | Server-rendered PHP pages (`advanced.php`, `lastupdates.php`). Aggregator. |
| 7 | [MangaDex](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/MangaDex) | [mangadex.org](https://mangadex.org) | multi | **D** | `mangadexApi` | n | yes | Already built. The home page now answers with MangaDex's own `/edge/challenge` browser check, not Cloudflare; the API engine is unaffected as far as is known (unverified). |
| 8 | [MangaDot](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/MangaDot) | [mangadot.net](https://mangadot.net) | en | **C** | — | ? | **dead** | No DNS answer today. |
| 9 | [MangaFire](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/MangaFire) | [mangafire.to](https://mangafire.to) | multi | **C** | — | y | yes | Signed `vrf` URLs captured from a WebView, plus image handling flagged in PR #445. Missing: request signing and image transforms. Aggregator. |
| 10 | [MangaFox](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/MangaFox) | [fanfox.net](https://fanfox.net) | en | **B** | own engine (HTML + WebView) | y | yes | Page URLs come from a packed `eval` script (`chapterfun.ashx` key). The WebView can run it. Aggregator that rehosts licensed titles. |
| 11 | [MangaKatana](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/MangaKatana) | [mangakatana.com](https://mangakatana.com) | en | **B** | own engine (HTML) | n | yes | No Cloudflare at all. Page URLs are in inline script arrays. Aggregator that rehosts licensed titles. |
| 12 | [MangaPlus](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/MangaPlus) | [mangaplus.shueisha.co.jp](https://mangaplus.shueisha.co.jp) | en | **C** | — | n | yes | XOR-encrypted images and terms that bar reverse engineering. See PR #445. |
| 13 | [MangaTaro](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/MangaTaro) | [mangataro.org](https://mangataro.org) | en | **A** | **MangaPeak** WP theme (shared with Roliascan) | y | yes | Chapter calls carry an MD5 timestamp token (`_t`, `_ts`). An engine can compute that in plain JS. The secret is static and fragile. |
| 14 | [Mangago](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/Mangago) | [www.mangago.me](https://www.mangago.me) | en | **C** | — | y! | challenge | Canvas descrambling of page images plus encrypted `imgsrcs`. Missing: image transform. Paperback rates it ADULT. |
| 15 | [Mangapill](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/Mangapill) | [mangapill.com](https://mangapill.com) | en | **B** | own engine (HTML) | y | yes | Simple server-rendered site. PR #445 rejected it as mainly rehosting licensed Jump titles. |
| 16 | [Mgeko](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/Mgeko) | [www.mgeko.cc](https://www.mgeko.cc) | en | **B** | own engine (HTML) | y | yes | Server-rendered. Aggregator. |
| 17 | [PunkRecords](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/PunkRecords) | [punkrecordz.com](https://punkrecordz.com) | fr | **B** | own engine (JSON API `api.punkrecordz.com`) | y | yes | French; Next.js front end over a JSON API. Catalogue focus unverified. |
| 18 | [QiScans](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/QiScans) | [qimanhwa.com](https://qimanhwa.com) | en | **B** | own engine (JSON API `api.qimanhwa.com`) | y | moved → qimanga.com | Scanlation site with a JSON API (`v1/series`, `chapters`, `search`). |
| 19 | [Roliascan](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/Roliascan) | [roliascan.com](https://roliascan.com) | en | **A** | **MangaPeak** WP theme (shared with MangaTaro) | y | yes | Same token scheme and `/auth/chapter-content` call as MangaTaro, plus `wp-json/manga/v1` lists. |
| 20 | [RoyalRoad](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/RoyalRoad) | [www.royalroad.com](https://www.royalroad.com) | en | **D** | — | y! | challenge | Original web fiction (text). No novel reader. |
| 21 | [Webtoon](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/Webtoon) | [www.webtoons.com](https://www.webtoons.com) | multi | **C** | — | n | yes | Image Referer (inferred) and terms that ban scraping. See PR #445. |
| 22 | [WeebCentral](https://github.com/inkdex/general-extensions/tree/0.9/stable/src/WeebCentral) | [weebcentral.com](https://weebcentral.com) | en | **D** | `htmlSelectorTheme` | y | yes | Already built. |
| 23 | [AllPornComic](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/AllPornComic) | [allporncomic.com](https://allporncomic.com) | en | **D** | Madara | y! | challenge | Adult-only. |
| 24 | [ArthurScan](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/ArthurScan) | [arthurscan.xyz](https://arthurscan.xyz) | pt | **A** | Madara | y | yes | Portuguese scanlation. About 22 titles (sitemap). Has a custom parser in Paperback. |
| 25 | [CoffeeManga](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/CoffeeManga) | [coffeemanga.ink](https://coffeemanga.ink) | en | **C** | Madara | y | **dead** | Redirects to an unrelated PC-games torrent site. |
| 26 | [DragonTea](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/DragonTea) | [dragontea.ink](https://dragontea.ink) | en | **A** | Madara | y! | challenge | Content not confirmed behind the challenge. |
| 27 | [GourmetScans](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/GourmetScans) | [gourmetsupremacy.com](https://gourmetsupremacy.com) | en | **A** | Madara (protected chapters) | y | yes | Scanlation. About 95 titles. Uses WP-Manga *protector*: the page list is AES-encrypted in the HTML (the images are not). Needs the WebView-rendered DOM or JS AES. |
| 28 | [HiperDex](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/HiperDex) | [hiperdex.com](https://hiperdex.com) | en | **D** | was Madara | y | yes | Adult-focused. The live site is now a Vite single-page app, so Paperback's Madara config is probably stale. |
| 29 | [KunManga](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/KunManga) | [kunmanga.co.uk](https://kunmanga.co.uk) | en | **A** | Madara | y | yes | Aggregator. |
| 30 | [LHTranslation](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/LHTranslation) | [lhtranslation.net](https://lhtranslation.net) | en | **A** | Madara | y | yes | Scanlation group. About 103 titles. |
| 31 | [LekManga](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/LekManga) | [mangalik.net](https://mangalik.net) | ar | **A** | Madara (child theme `mangalik`) | y | yes | Arabic. Custom parser and a bypass page in Paperback. |
| 32 | [LilyManga](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/LilyManga) | [lilymanga.net](https://lilymanga.net) | en | **A** | Madara | y | yes | Yuri. `directoryPath: gl`. No challenge script on the home page. |
| 33 | [MadaraDex](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/MadaraDex) | [madaradex.org](https://madaradex.org) | en | **D** | Madara | y | yes | Adult-focused (Paperback: ADULT). About 1,456 titles. |
| 34 | [Manga3asq](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/Manga3asq) | [3asq.pro](https://3asq.pro) | ar | **A** | Madara | y | moved → 3asq.online | Arabic. About 404 titles. Custom parser. |
| 35 | [MangaDistrict](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/MangaDistrict) | [mangadistrict.com](https://mangadistrict.com) | en | **D** | Madara | y | yes | Adult-focused (Paperback: ADULT). |
| 36 | [MangaOrigines](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/MangaOrigines) | [mangas-origines.fr](https://mangas-origines.fr) | fr | **A** | Madara | y! | challenge | French. |
| 37 | [MangaReadOrg](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/MangaReadOrg) | [www.mangaread.org](https://www.mangaread.org) | en | **A** | Madara | y | yes | Aggregator ("catalog №1"). Custom parser. |
| 38 | [MangaScantrad](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/MangaScantrad) | [manga-scantrad.io](https://manga-scantrad.io) | fr | **A** | Madara | y! | challenge | French. |
| 39 | [MangaZin](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/MangaZin) | [mangazin.org](https://mangazin.org) | en | **C** | Madara | ? | **dead** | No DNS answer today. |
| 40 | [ManhuaPlus (.com)](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/ManhuaPlus) | [manhuaplus.com](https://manhuaplus.com) | en | **A** | Madara | y | yes | About 138 titles. Not the same site as the Liliana ManhuaPlus (.org); the registry lists only one of the two. |
| 41 | [Manhuaus](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/Manhuaus) | [manhuaus.com](https://manhuaus.com) | en | **A** | Madara | y! | challenge |  |
| 42 | [ManhwaClub](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/ManhwaClub) | [manhwaclub.net](https://manhwaclub.net) | en | **D** | Madara | y | yes | Adult-focused. About 564 titles. |
| 43 | [ManhwaRaw](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/ManhwaRaw) | [manhwa-raw.com](https://manhwa-raw.com) | ko | **D** | Madara | y! | challenge | Adult-focused raws. |
| 44 | [ManhwaTop](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/ManhwaTop) | [manhwatop.com](https://manhwatop.com) | en | **A** | Madara | y! | challenge |  |
| 45 | [SamuraiScan](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/SamuraiScan) | [samurai.j5z.xyz](https://samurai.j5z.xyz) | es | **A** | Madara | y | yes | Spanish scanlation. |
| 46 | [SetsuScans](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/SetsuScans) | [setsuscans.com](https://setsuscans.com) | en | **A** | Madara (unverified on new domain) | y | moved → manga.saytsu.com | The new home page is a thin script shell. Whether it still runs Madara is unverified. |
| 47 | [ToonGod](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/ToonGod) | [www.toongod.org](https://www.toongod.org) | en | **D** | Madara | y! | challenge | Adult-only. |
| 48 | [Toonily](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/Toonily) | [toonily.com](https://toonily.com) | en | **D** | Madara | y! | challenge | Paperback rates it ADULT. Mostly mature manhwa; whether it is adult-*only* is unverified. |
| 49 | [UToon](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/UToon) | [utoon.net](https://utoon.net) | en | **C** | Madara | y | **dead** | Domain now serves "UTOON Games — Browser Games". |
| 50 | [WebtoonXYZ](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/WebtoonXYZ) | [www.webtoon.xyz](https://www.webtoon.xyz) | en | **D** | Madara | y! | challenge | Adult-only. |
| 51 | [YaoiScan](https://github.com/inkdex/madara-extensions/tree/0.9/stable/src/YaoiScan) | [yaoiscan.com](https://yaoiscan.com) | en | **D** | Madara | y! | challenge | Adult-only. |
| 52 | [MangaBat](https://github.com/inkdex/mangabox-extensions/tree/0.9/stable/src/MangaBat) | [www.mangabats.com](https://www.mangabats.com) | en | **A** | MangaBox | y | yes | Mirror of the same catalogue as the other three (identical CSS and ad scripts). |
| 53 | [MangaKakalot](https://github.com/inkdex/mangabox-extensions/tree/0.9/stable/src/MangaKakalot) | [www.mangakakalot.gg](https://www.mangakakalot.gg) | en | **A** | MangaBox | y | yes | Large aggregator; rehosts licensed titles. Whether the `.gg` domain is the original operator is unverified. |
| 54 | [MangaNato](https://github.com/inkdex/mangabox-extensions/tree/0.9/stable/src/MangaNato) | [www.manganato.gg](https://www.manganato.gg) | en | **A** | MangaBox | y | yes | Mirror. |
| 55 | [MangaNelo](https://github.com/inkdex/mangabox-extensions/tree/0.9/stable/src/MangaNelo) | [www.nelomanga.net](https://www.nelomanga.net) | en | **A** | MangaBox | y | yes | Mirror. |
| 56 | [DrakeScans](https://github.com/inkdex/mangastream-extensions/tree/0.9/stable/src/DrakeScans) | [drakecomic.org](https://drakecomic.org) | en | **B** | was MangaThemesia | y | moved → drakecomic.net | The new site is a Next.js app with no WordPress markers, so Paperback's MangaStream config is probably stale. |
| 57 | [Hentai20](https://github.com/inkdex/mangastream-extensions/tree/0.9/stable/src/Hentai20) | [hentai20.io](https://hentai20.io) | en | **D** | MangaThemesia | y | yes | Adult-only. |
| 58 | [LelManga](https://github.com/inkdex/mangastream-extensions/tree/0.9/stable/src/LelManga) | [www.lelmanga.com](https://www.lelmanga.com) | fr | **A** | MangaThemesia | y | yes | French aggregator. |
| 59 | [ManhwaX](https://github.com/inkdex/mangastream-extensions/tree/0.9/stable/src/ManhwaX) | [manhwax.top](https://manhwax.top) | en | **D** | MangaThemesia | y | yes | Adult-only. |
| 60 | [RageScans](https://github.com/inkdex/mangastream-extensions/tree/0.9/stable/src/RageScans) | [ragescans.com](https://ragescans.com) | en | **A** | MangaThemesia | y! | challenge | Scanlation. |
| 61 | [SushiScans](https://github.com/inkdex/mangastream-extensions/tree/0.9/stable/src/SushiScans) | [sushiscan.net](https://sushiscan.net) | fr | **A** | MangaThemesia (child theme `sushiscan`) | y | yes | French. `directoryPath: catalogue`; Paperback overrides some selectors. |
| 62 | [Thunderscans](https://github.com/inkdex/mangastream-extensions/tree/0.9/stable/src/Thunderscans) | [en-thunderscans.com](https://en-thunderscans.com) | en | **A** | MangaThemesia (`mangareader` theme) | y | yes | Scanlation. About 1,138 titles. `directoryPath: comics`. |
| 63 | [MangaWorld](https://github.com/inkdex/mangaworld-extensions/tree/0.9/stable/src/MangaWorld) | [www.mangaworld.mx](https://www.mangaworld.mx) | it | **A** | MangaWorld | y | moved → mangaworld.me | Italian aggregator, 3,342 titles (archive page). Paperback sends no Referer for it. |
| 64 | [MangaWorldAdult](https://github.com/inkdex/mangaworld-extensions/tree/0.9/stable/src/MangaWorldAdult) | [www.mangaworldadult.net](https://www.mangaworldadult.net) | it | **D** | MangaWorld | y | moved → .org | Adult-only sibling. |
| 65 | [MangaKoma](https://github.com/inkdex/liliana-extensions/tree/0.9/stable/src/MangaKoma) | [mangakoma.net](https://mangakoma.net) | ja | **A** | Liliana | y | yes | Japanese raws: rips of licensed Japanese releases. |
| 66 | [ManhuaPlus (.org)](https://github.com/inkdex/liliana-extensions/tree/0.9/stable/src/ManhuaPlus) | [manhuaplus.org](https://manhuaplus.org) | en | **A** | Liliana | y | yes | Pages come from a JSON `/ajax/image/list/chap/{id}` call. |
| 67 | [Raw1001](https://github.com/inkdex/liliana-extensions/tree/0.9/stable/src/Raw1001) | [raw1001.net](https://raw1001.net) | ja | **A** | Liliana | y | yes | Japanese raws: rips of licensed Japanese releases. |
| 68 | [AniList](https://github.com/inkdex/tracker-extensions/tree/0.9/stable/src/AniList) | [anilist.co](https://anilist.co) | en | **D** | — | — | not checked | Tracker. |
| 69 | [MangaUpdates](https://github.com/inkdex/tracker-extensions/tree/0.9/stable/src/MangaUpdates) | [www.mangaupdates.com](https://www.mangaupdates.com) | en | **D** | — | — | not checked | Tracker. |
| 70 | [Batcave](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Batcave) | [batcave.biz](https://batcave.biz) | en | **B** | own engine (HTML + POST JSON) | y! | challenge | Western comics rips (licensed DC/Marvel etc.). |
| 71 | [Elftoon](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Elftoon) | [elftoon.com](https://elftoon.com) | en | **B** | own engine | y | moved → elftoon.net | Next.js site; the extension's own description says Cloudflare-protected. |
| 72 | [GodaComic](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/GodaComic) | [manhuascans.org](https://manhuascans.org) | en | **B** | own engine (Keiyoushi has a `goda` theme) | y | yes | Badged Aggregator. JSON-ish `chapter/getcontent` call. |
| 73 | [Hentai2read](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Hentai2read) | [hentai2read.com](https://hentai2read.com) | multi | **D** | — | y! | challenge | Adult-only. |
| 74 | [Hitomi](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Hitomi) | [hitomi.la](https://hitomi.la) | multi | **D** | — | n | yes | Adult-only; development stopped. |
| 75 | [Kenmei](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Kenmei) | [www.kenmei.co](https://www.kenmei.co) | en | **D** | — | — | not checked | Tracker. |
| 76 | [LeagueOfComicGeeks](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/LeagueOfComicGeeks) | [leagueofcomicgeeks.com](https://leagueofcomicgeeks.com) | en | **D** | — | — | not checked | Tracker (Western comics). |
| 77 | [Mangaball](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Mangaball) | [mangaball.net](https://mangaball.net) | multi | **B** | own engine | y | moved → mangaball.com | Paperback rates it ADULT, but its home page advertises general manhwa, so it would be `mixed` (unverified). |
| 78 | [Mangacloud](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Mangacloud) | [mangacloud.org](https://mangacloud.org) | en | **B** | own engine (JSON API `api.mangacloud.org`) | y | yes | Badged Aggregator. Thin single-page app over an API. |
| 79 | [Mangak](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Mangak) | [mangak.io](https://mangak.io) | en | **B** | own engine (JSON API `api.mangak.io`; Keiyoushi has a `mangak` theme) | y | yes | Badged Aggregator. |
| 80 | [NHentai](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/NHentai) | [nhentai.net](https://nhentai.net) | multi | **D** | — | y! | challenge | Adult-only. |
| 81 | [NovelFire](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/NovelFire) | [novelfire.net](https://novelfire.net) | en | **D** | — | y | yes | Novels (text). |
| 82 | [Projectsuki](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Projectsuki) | [projectsuki.com](https://projectsuki.com) | en | **B** | own engine (HTML) | y | yes | Badged Aggregator. Predictable image paths. |
| 83 | [Rawkuma](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/Rawkuma) | [rawkuma.net](https://rawkuma.net) | jp | **B** | own engine (WP, custom `rawkuma` theme) | y | yes | Japanese raws: rips of licensed releases. Uses `admin-ajax` search. About 10,065 titles (WP REST total). |
| 84 | [ReadAllComics](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/ReadAllComics) | [readallcomics.com](https://readallcomics.com) | en | **C** | — | y | **dead** | Domain now shows an unrelated product page ("Pépites Produits"). |
| 85 | [ReadComicsOnline](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/ReadComicsOnline) | [readcomicsonline.ru](https://readcomicsonline.ru) | en | **B** | own engine (HTML) | y! | challenge | Western comics rips. |
| 86 | [ScribbleHub](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/ScribbleHub) | [www.scribblehub.com](https://www.scribblehub.com) | en | **D** | — | y! | challenge ("Attention Required") | Original web fiction (text). |
| 87 | [ZipComic](https://github.com/karrot0/KakarotExtension/tree/0.9/stable/src/ZipComic) | [www.zipcomic.com](https://www.zipcomic.com) | en | **B** | own engine (HTML) | y! | challenge | Western comics rips. |
| 88 | [Paperback (Komga)](https://github.com/Paperback-iOS/extensions-default/tree/0.8/src/Paperback) | your own server | — | **D** | queued compiled Komga/OPDS Source | — | n/a | Paperback's only first-party content extension. |

**Counts:** A = 30, B = 21, C = 10 (5 dead, 5 blocked by a missing capability), D = 27 (16 adult-focused, 2 already built,
4 text/novel, 4 trackers, 1 queued Komga). 88 in all.

### Two findings that apply to almost every row

1. **Every Paperback theme sends a `Referer` on every request, images included.** Madara, MangaThemesia
   and MangaBox all add `referer: <site>/` in their shared request interceptor
   ([Madara](https://github.com/inkdex/madara-extensions/blob/0.9/stable/src/generic/network.ts),
   [MangaThemesia](https://github.com/inkdex/mangastream-extensions/blob/0.9/stable/src/generic/network.ts),
   [MangaBox](https://github.com/inkdex/mangabox-extensions/blob/0.9/stable/src/generic/network.ts)).
   The host can't do that for page images: `Page.headers` must be empty in v1 (Host API §2.5). So
   **whether each site's image CDN refuses requests without a Referer decides bucket A vs C, and it is
   unverified for every site here.** Paperback sends the header by blanket habit, so that is no evidence
   the CDN needs it. WeebCentral's CDNs work without it. The first step of any slice below is to load one
   page image without a Referer.
2. **Paperback's theme config is stale on several live sites.** HiperDex now runs a Vite app. DrakeScans
   moved to `drakecomic.net` and runs Next.js. SetsuScans redirects to a script shell on
   `manga.saytsu.com`. Five domains are dead or hijacked (MangaDot, MangaZin, CoffeeManga, UToon,
   ReadAllComics). That is 8 of 88 broken or drifted in about two months since the theme indexes were built
   (2026-10-06). It matches the churn PR #445 measured on Keiyoushi.

## Theme groups (bucket A)

These are ranked by **live safe-for-work sites × catalogue size**. Only Paperback's sites are counted.
Keiyoushi's Apache-2.0 [`lib-multisrc`](https://github.com/keiyoushi/extensions-source/tree/main/lib-multisrc)
has the same themes (`madara`, `mangathemesia`, `mangabox`, `liliana`, `mangaworld`, `mangataro`) and
more sites on each. Exact per-theme counts there couldn't be measured: GitHub code search hit its rate
limit.

| Rank | Theme | Bucket-A sites (live, no interactive challenge) | Languages | Catalogue | Engine work |
|---|---|---|---|---|---|
| 1 | **Madara** | 16 (10: ArthurScan, GourmetScans, KunManga, LHTranslation, LekManga, LilyManga, Manga3asq, MangaReadOrg, ManhuaPlus.com, SamuraiScan). Another 10 adult rows use the same theme. | en, pt, es, fr, ar | Small per site: measured 22–404 for SFW sites (sitemaps). The aggregators MangaReadOrg and KunManga weren't measured. | New `madaraTheme` engine |
| 2 | **MangaBox** | 4, all live, but **mirrors of one catalogue** (identical CSS bundle `app.css?id=34211bdb…` and the same ad script on MangaBat and MangaKakalot) | en | One large aggregator catalogue (size unverified) | New engine, or a generalised selector engine |
| 3 | **MangaThemesia** | 4 (3: LelManga, SushiScans, Thunderscans). Plus 2 adult rows. | en, fr | Thunderscans about 1,138; the others weren't measured | New `mangaThemesiaTheme` engine |
| 4 | **MangaWorld** | 1 (plus 1 adult sibling) | it | 3,342 ([archive](https://www.mangaworld.me/archive)) | New engine |
| 5 | **Liliana** | 3 (2 are Japanese raws) | en, ja | Not measured | New engine |
| 6 | **MangaPeak** (MangaTaro + Roliascan) | 2 | en | Not measured | New engine; computes an MD5 token |

Why Madara wins even though each site is small: it is the only theme that adds **new languages and many
independent catalogues** at once. MangaBox's four sites give one catalogue four times over. It would rank
first on catalogue size, but it is an aggregator that mainly rehosts licensed releases. PR #445 also
flagged it for merged images and alternate CDNs.

**Why not just configure `htmlSelectorTheme`?** It is WeebCentral-shaped. Its detail extractor finds
author and tag fields by `<strong>` label text. Ids are a single path segment (`idSegment`). It only does
`GET` page loads through `browser.extract`
([engine](https://github.com/proxy-link/mangacarta-sources/blob/main/weebcentral/engine.js), lines
154–213). Madara loads its chapter list with a `POST` (`admin-ajax.php` with
`action=manga_get_chapters`, or `{slug}/ajax/chapters`). MangaThemesia puts its page list in a
`ts_reader.run({...})` script. MangaBox chapter URLs nest two ids (`/manga/{slug}/chapter-N`). None of
those fits v2 as it stands, so no Paperback Source is a pure bucket-A *configuration* today.

## Ranked build list (top 5)

1. **Madara theme engine.** First slice: one site that loads without a challenge, ideally
   [LHTranslation](https://lhtranslation.net) (scanlation group, about 103 titles) or
   [LilyManga](https://lilymanga.net) (yuri, no challenge script at all). The slice needs:
   (a) a check that one page image loads without a Referer;
   (b) a declaration with `baseURL`, `directoryPath` (Paperback varies it: `manga`, `title`, `gl`) and a
       `chapterList` mode (`adminAjax` vs `mangaAjax`, which Paperback calls `chapterEndpoint`);
   (c) chapter list through host `http` `POST` with a form body to the declared site origin. Host API §4.1
       allows `POST` with a text body and a site `Referer`/`Origin` on `http` calls;
   (d) listings, detail and pages through `browser.extract` with Madara's stable selectors
       (`.page-item-detail`, `.wp-manga-chapter`, `.reading-content img`).
   Leave "protected chapters" (GourmetScans: the page list is AES-encrypted in the HTML) for slice 2.
   Reading the WebView-rendered DOM after the site's own script decrypts it may avoid needing crypto in
   the engine (unverified). Then add sites by declaration only.
2. **MangaThemesia theme engine.** First site: [Thunderscans](https://en-thunderscans.com) (EN, about
   1,138 titles, loads without a challenge). The slice needs the Referer check; `directoryPath`
   (`comics` here, `catalogue` on SushiScans); a chapter list read from the detail page; and pages parsed
   from the `ts_reader.run(...)` JSON. Getting that JSON is one `http` GET plus a regex in the engine, or
   a `browser.extract` that returns the reader's own image list. Paperback overrides some selectors per
   site (SushiScans, LelManga), so the declaration needs optional selector overrides.
3. **MangaBox (one engine, one declaration first).** [MangaKakalot](https://www.mangakakalot.gg), then
   the three mirrors as extra declarations if wanted. The pages are server-rendered with no interactive
   challenge, and pages are `div.container-chapter-reader img`. Its first slice could double as **a
   generalised `htmlSelectorTheme` v3**: id templates for nested paths and detail selectors that don't
   depend on labels. That would also help future one-off HTML sites. The catch to say plainly: it is an
   aggregator that mainly rehosts licensed releases, and the Referer risk is highest here.
4. **MangaKatana (single site, bucket B).** It is the only bucket-B site with **no Cloudflare at all**
   ([home](https://mangakatana.com) served without Cloudflare headers). It is server-rendered, and its page
   URLs sit in inline script arrays, readable from `browser.extract` or by regex over an `http` GET. The
   slice needs the Referer check and four selector sets. It is an aggregator that rehosts licensed titles.
5. **MangaWorld (Italian).** One engine for [mangaworld.me](https://www.mangaworld.me) (3,342 titles) and,
   later, its adult sibling as a separate `adultOnly` Source. Paperback sends **no Referer** for this theme
   ([generic source](https://github.com/inkdex/mangaworld-extensions/tree/0.9/stable/src/generic)), which
   makes it the lowest-risk image path in this list. It reads a JSON blob embedded in each page. The slice
   needs a `fixed: ["it"]` declaration. That works today, because a fixed-language Source doesn't depend
   on the host passing a reader language (PR #445).

Near misses: **Flame Comics, HiveToons and QiScans** are scanlation groups' own sites with clean JSON
APIs (bucket B). Their policy posture is better than any aggregator's (they host their own
translations), but each serves one group's small catalogue. Flame is already detailed in PR #445.

## What couldn't be verified

- **Image Referer requirements**, for every site. No images were requested. This is the one fact that
  can move a site from A/B to C.
- **Catalogue sizes** for most sites. Only 9 were measured, from public sitemaps, a WordPress REST
  `X-WP-Total` header (Rawkuma) and MangaWorld's archive count. Sitemap counts can include non-title
  posts.
- **Theme on sites behind an interactive challenge** (DragonTea, MangaOrigines, MangaScantrad, Manhuaus,
  ManhwaTop, RageScans): the theme is taken from Paperback's repository layout, not the live HTML.
- **Whether `browser.extract` can wait for a page's own asynchronous script** (Madara's AJAX chapter
  list, the protected-chapter decryption). Host API §4.2 doesn't say whether the injected script may
  return a promise.
- **Adult-only vs mixed** for Toonily, Mangaball and Mangago: Paperback's `ADULT` rating isn't the same
  thing as `adultOnly`.
- **Which mirror is the original**, for MangaBox (`.gg` domains) and the moved sites (QiScans → qimanga,
  Manga3asq → 3asq.online, MangaWorld → .me).
- **Terms of use and bot policy** of each site: not read, per the owner's 2026-11-30 decision to judge
  on technical fit. "Rehosts licensed releases" is judged from the site's own description, Paperback's
  badges ("Aggregator", "Raw Provider", "Western Comics" in the
  [Kakarot index](https://karrot0.github.io/KakarotExtension/0.9/stable/versioning.json)) and the
  catalogue type. It was not audited title by title.
- **Keiyoushi's per-theme site counts**: GitHub code search rate-limited mid-query.

## Method

- The Source lists come from each repository's published `versioning.json`
  ([general](https://inkdex.github.io/general-extensions/0.9/stable/versioning.json),
  [madara](https://inkdex.github.io/madara-extensions/0.9/stable/versioning.json),
  [mangastream](https://inkdex.github.io/mangastream-extensions/0.9/stable/versioning.json),
  [mangabox](https://inkdex.github.io/mangabox-extensions/0.9/stable/versioning.json),
  [liliana](https://inkdex.github.io/liliana-extensions/0.9/stable/versioning.json),
  [mangaworld](https://inkdex.github.io/mangaworld-extensions/0.9/stable/versioning.json),
  [tracker](https://inkdex.github.io/tracker-extensions/0.9/stable/versioning.json),
  [registry](https://inkdex.github.io/extensions/0.9/stable/versioning.json),
  [Kakarot](https://karrot0.github.io/KakarotExtension/0.9/stable/versioning.json)).
- Source code was read from shallow clones of the public repositories, keyword-scanned (Referer,
  Cloudflare, scramble/canvas/decrypt, sign-in, POST, AJAX, signing), and spot-read where a keyword hit.
  Nothing was built or run.
- Each home page got one GET; nothing else was probed except public sitemaps, one REST total and one
  archive page used for title counts. No account was used, no challenge was solved, and no images were
  requested.
