# Cubari Source and open asset origins — design

**Status:** proposed, awaiting the owner's choice among the options in §4. No code yet.
**Decision record:** ADR-0003 Amendment 12 (proposed). **Issue:** #445, question 4.

## 1. What Cubari is, verified

Cubari (`cubari.moe`) is a reader and a metadata proxy. It hosts no images. Everything below was
checked on 2026-12-01 against Cubari's server code (`subject-f/cubarimoe`, `proxy/sources/`), the
Keiyoushi Cubari extension, and live requests.

- **One JSON API for every kind of series:** `GET https://cubari.moe/read/api/{kind}/series/{slug}/`.
  `kind` is `gist`, `imgur`, `reddit`, `imgchest`, `catbox`, and others (including `nhentai`).
  A live request for a gist returned `200 application/json` to a plain fetch, with no bot check.
- **A gist is a JSON file on GitHub.** The slug is URL-safe base64 of `raw/<path>` or `gist/<path>`,
  and Cubari fetches only from `raw.githubusercontent.com` or `gist.githubusercontent.com`. The file
  has `title`, `description`, optional `author`, `artist`, `cover`, and `chapters`. Each chapter's
  `groups` maps a group name to **either a list of page URLs or a Cubari proxy path**
  (`/proxy/api/imgur/chapter/{id}/`) that returns a list.
- **Cubari passes gist page URLs through untouched.** It does not check the scheme or the host.
- **The album kinds resolve to fixed CDNs:** imgur → `i.imgur.com`, reddit → `i.redd.it`,
  catbox → `files.catbox.moe`, imgchest → its CDN.
- **There is no catalogue and no search.** Keiyoushi's "popular" and "latest" read the reader's own
  Cubari browser history. A Cubari Source is "paste a link, then follow it".

**Image hosts in real gists.** Five gist files from one public collection (`catgirl-v/cubari`)
referenced 14 distinct page or cover origins: `i.imgur.com`, `i.redd.it`, `preview.redd.it`,
`v.redd.it`, `pbs.twimg.com`, `blogger.googleusercontent.com`, `d30womf5coomej.cloudfront.net`,
`cdn.tinyview.com`, `ruridragon.com`, `pandorastale.com`, a vercel app, and link junk (`t.co`,
`bsky.app`, an empty host). Five files is a small sample, but it is enough to show that a fixed host
list covers the album kinds and roughly half of gists, not gists in general.

## 2. What changes, and what does not

The engine's **requests** never need open origins. Every series, whatever its kind, is read
through one origin, `https://cubari.moe`. So:

| Surface | Today | Cubari |
|---|---|---|
| `host.http` (§4.1) | declared `httpOrigins` | unchanged: `["https://cubari.moe"]` |
| `host.browser` / `webURL` | declared `browserOrigins` | unchanged: `["https://cubari.moe"]` |
| Page and cover URLs (§2.5, §10) | must match `assetOrigins` | **the only thing that opens** |

The engine never reads an image. It returns page URLs, and `ImageCache` fetches them. So opening
asset origins lets a gist author choose which public HTTPS host the **app** sends an image GET to.
It does not let the engine read any response, reach another API, or send a body.

These host checks stay exactly as they are for every asset load, open or not (§10, §10.2):
HTTPS only; no user-info; DNS-resolve-then-refuse private, loopback, link-local and multicast
addresses; system proxies bypassed; the connected peer must be public; no local-cache responses.

**Redirects stay refused.** `ImageCache` uses a redirect handler that returns `nil`, so a 3xx is
never followed and fails the load. That is the right rule for open origins: a followed redirect
would have to be rechecked against nothing. Some hosts redirect (a deleted imgur image redirects
to a placeholder), and those pages fail rather than silently showing the wrong image.

## 3. Threats, and what each option does about them

1. **Private-network reach (SSRF).** Already closed for every asset load by §10.2. Open origins
   do not change it. This is why opening asset origins is tolerable when opening `httpOrigins`
   would not be.
2. **Reading activity goes to hosts nobody vetted.** Each image host learns the reader's IP,
   which image they loaded, and when. Today that is a declared CDN. With open origins, it is any
   host a gist author picks, and the reader cannot see which ones. This is the real cost, and it
   is the reason for disclosure (§5).
3. **Cookies on image loads (found while designing).** `ImageCache.sessionConfiguration()` starts
   from `URLSessionConfiguration.default` and does not turn cookies off, unlike the host HTTP
   client (`httpShouldSetCookies = false`, `httpCookieAcceptPolicy = .never`). So an image host
   appears able to set a cookie that comes back on every later image from that host, from any
   Source. With pinned origins this was minor. With open origins, a host used by many gists can
   track a reader across them. **Fix in every option except A:** cookieless image session.
4. **Resource exhaustion (found while designing).** The image fetch has no byte cap, and decoding
   has no pixel cap. A declared CDN was trusted not to send a 2 GB "image" or a 60000×60000 PNG.
   An arbitrary host is not. **Fix:** a per-image byte cap enforced while streaming (proposed
   32 MiB) and a pixel-count check through `CGImageSource` before full decode (proposed 100
   megapixels; long webtoon strips are tall, so the cap is on area, not height).
5. **Image-decoder attack surface.** ImageIO now parses bytes from hosts nobody declared. The
   reader still chose the series by pasting its link, and ImageIO already parses bytes from every
   Source's CDN. The caps in item 4 narrow it slightly. Nothing else is proposed.
6. **Image-load reports.** A Source with open asset origins **must not declare
   `imageLoadReports`**. Amendment 9 lets a Source report loads only on origins it is already
   allowed to load. "Every origin" would turn reports into a log of every host the reader's
   images came from, sent to the Source's operator. The validator rejects the combination.
7. **The disk cache.** `ImageCache` keys by URL and is shared by all Sources. Open-origin images
   share the same capped, trimmed cache. A hostile gist could churn it and evict other Sources'
   pages, which costs a re-download and leaks nothing. No change.
8. **Adult content.** Cubari also proxies nhentai. The engine allowlists the kinds it reads
   (`gist`, `imgur`, `reddit`, `imgchest`, `catbox`), so `nhentai` is never requested. That is
   engine policy, not a host boundary. A gist can still point its pages anywhere, including at
   adult images, and gists carry no rating. The declaration is `mixed`, and the install sheet
   already names that. The "Show adult content" switch cannot filter an untagged gist.

## 4. Options

### A. Fixed host list — no host change

Declare `assetOrigins` as a fixed list: `i.imgur.com`, `i.redd.it`, `preview.redd.it`,
`files.catbox.moe`, the imgchest CDN, `pbs.twimg.com`, `blogger.googleusercontent.com`.
Album links all work. A gist whose pages live anywhere else fails with a policy error naming
the page. No Host API bump, no ADR change. The list grows by engine update, each host vetted.

### B. Any public HTTPS origin, for pages and covers only — **recommended**

A new optional boolean `network.openAssetOrigins` (Host API 1.4). When `true`, a page or cover URL
that passes every §10 check except the origin match is accepted. `assetOrigins` is still declared
and still used for everything else. `httpOrigins` and `browserOrigins` are untouched. Rules:

- It does not use the wildcard syntax. `"https://*"` in `assetOrigins` stays a validation error,
  so no matcher (reports' covered-by check included) can ever read a pattern as "everything".
- It cannot be combined with `imageLoadReports` (§3.6).
- It requires the install acknowledgement, and an update that turns it on asks again (§5).
- It is generic, not Cubari-only. A host rule naming one site breaks Amendment 6. Any repository's
  Source may declare it, and every reader who installs one is told.
- It ships with the cookie, byte and pixel fixes (§3.3, §3.4). Those apply to every image load,
  so every Source gets them.

### C. Origins approved per series by the reader

The research report's phrasing of question 4. The first time a followed series uses an origin, the
reader is asked to allow it. Rejected as the recommendation: a prompt naming
`d30womf5coomej.cloudfront.net` gives the reader nothing to judge by. Background refresh and page
prefetch cannot prompt. And the reader already made the real choice by pasting the series link.

### D. "Only origins named in a Cubari response"

Sounds narrower than B but is the same rule. The host cannot tell where the engine got a URL.
Every URL it returns came from a response it read. Enforcing provenance would mean the host
parsing Cubari's JSON, which makes the host know a site. Rejected.

### Not considered further

- **Opening `httpOrigins`.** Not needed (§2), and it would let an engine read responses from
  anywhere, which is a different boundary entirely.
- **Routing images through Cubari's image proxy.** It would keep one origin, but it spends
  Cubari's bandwidth on an app that is not their reader, and Cubari publishes no terms for it.

## 5. Disclosure

Under B, the install acknowledgement sheet (ADR-0022 A2; ADR-0003 A10) gains a third reason to
appear, beside age class and image-load reports:

> **This Source loads images from any website a series points to.** Those sites see your IP address
> and which pages you open. MangaCarta checks each address but cannot vet the sites.

It appears on install, and on an update that adds `openAssetOrigins` to a Source whose installed
declaration lacks it, for the same reason Amendment 10 gave for reports. Declining an install adds
nothing. Declining an update keeps the installed version. The sheet asks once per install, not
per series.

**Privacy label:** no change. The hosts are chosen by the series the reader adds, not by the
developer or its partners, and the app already declares Product Interaction as linked.

## 6. The engine (`cubari`, in `proxy-link/mangacarta-sources`)

- **Declaration:** `httpOrigins` and `browserOrigins` `["https://cubari.moe"]`; `assetOrigins`
  `["https://cubari.moe"]` (Cubari's placeholder cover); `openAssetOrigins: true` under B;
  `adult: "mixed"`; `hostAPI.minimum` `1.4` under B, `1.0` under A.
- **search:** if the query is a Cubari reader URL, an imgur or reddit gallery, a catbox or imgchest
  album, or a `raw`/`gist.githubusercontent.com` URL, map it to `{kind, slug}` (the same table as
  Keiyoushi's `parseUrl`) and return that one Listing. Any other query returns an empty, exhausted
  page. Kinds outside the allowlist return nothing.
- **popular ("Featured"):** the host requires one discovery feed, and Cubari has no catalogue. The
  configuration carries a short curated list of series links, and the feed returns them. Under A,
  only series whose pages are on the fixed list are eligible.
- **detail / chapters:** one request to the series API. One chapter per (chapter key, group), with
  the group as the scanlation credit (Host API Amendment 6). `chapterId` encodes
  `{kind, slug, chapterKey, groupKey}`, or the proxy path when the group value is a string.
- **pages:** read the list from the series JSON, or `GET` the proxy path on `cubari.moe`. A page
  entry may be a string or `{src}`. Non-HTTPS entries are the host's to refuse, and the whole page
  list then fails, as §2.5 requires.
- **webURL:** `https://cubari.moe/read/{kind}/{slug}/`.
- **Fixtures:** the live gist used above plus an imgur-proxy chapter, recorded offline, as the
  Madara engine's tests do.

## 7. Host API version

B adds a declaration key, so it is Host API **1.4**. The webtoon reading-mode session also wants
1.4. Two additive features can share 1.4 if they land in one release, or the second takes 1.5.
That is the owner's call, made once for both sessions.

## 8. Slices (after the owner decides)

1. Image transport hardening: cookieless session, byte cap, pixel cap. Independent of Cubari and
   worth landing under A or B. Mutations target each cap and the cookie settings.
2. (B only) Declaration key, validator rules (`openAssetOrigins` ⇒ Host API ≥ 1.4; ⇒ no
   `imageLoadReports`; wildcard `*` alone still refused), and `ExtensionDomainValidator` accepting
   any origin that passes §10 when the flag is set. Mutations target the origin check itself:
   flag ignored, flag applied to `httpOrigins` or `browserOrigins`, scheme check skipped when the
   flag is set, reports-exclusion dropped, version gate dropped.
3. (B only) Install and update disclosure.
4. Engine on a branch in `proxy-link/mangacarta-sources`, unpublished.
