# Task: inventory Paperback's Sources and sort them by fit to MangaCarta's engines (read-only, one Markdown report)

You are a research worker. **Write no code, change no file except the report, commit nothing, push nothing.**

## Context
Read first, in `/Users/eliasmagdaleno/Manga-Reader`:
- `docs/research/2026-11-30-source-candidates.md` (on branch `docs/source-candidates-research`, PR #445; read it with
  `git show origin/docs/source-candidates-research:docs/research/2026-11-30-source-candidates.md`). It covers the
  host's limits and many candidates already. Don't repeat its per-site work: link to it and add what's new.
- `docs/superpowers/specs/2026-09-02-host-api-design.md`: what an engine can do (host `http`, the WebView for
  Cloudflare and HTML extraction via injected JS, storage, rate limits). Engines are a bundle script plus a
  `SourceDeclaration`; WeebCentral is an HTML/WebView engine and MangaDex is a JSON engine. Both live in the public
  `proxy-link/mangacarta-sources` repository.
- **Owner decision 2026-11-30: unlicensed scanlation sites are acceptable.** Judge on technical fit, stability and
  usage policy. Still say plainly when a site exists mainly to rehost licensed releases.

## Question
List every Source in Paperback's current extension repositories. Start at `inkdex/general-extensions` and
`karrot0/KakarotExtension` on GitHub, and find the current official Paperback repositories from Paperback's own site or
docs. For each Source, put it in exactly one bucket:
- **A. A new configuration of an existing engine:** same site family or template as WeebCentral/MangaDex, or a
  "theme" (e.g. Madara, MangaStream/MangaThemesia, or another shared WordPress manga theme) that one engine could serve with
  per-site settings.
- **B. A new engine that fits today's host:** plain HTTP or the WebView, no image transforms, no sign-in.
- **C. Blocked:** image descrambling or decryption, a required sign-in, request signing the WebView can't do, or a
  dead site. Name the missing capability.
- **D. Out of scope:** already built, queued elsewhere (Komga/OPDS), adult-only (needs `adultOnly`; list it but don't
  rank it), or a tracker rather than a content Source.

## Report
Write `/Users/eliasmagdaleno/Manga-Reader/docs/research/2026-11-30-paperback-catalog.md` with:
- one table of all Sources: name, domain, language, bucket, the theme or engine it would share, Cloudflare (y/n/?),
  site alive today (checked with a plain GET of the home page; never solve a challenge), and a one-line note;
- **theme groups**: which bucket-A themes cover the most sites. One theme engine serving N sites is the biggest win, so
  rank the groups by sites covered times catalogue size;
- a **ranked build list of the top 5** (themes or single sites) with, for each, what the first engine slice needs;
- what you couldn't verify.

## Rules
- Read public pages and public GitHub only. No accounts or sign-ins, never solve or bypass a CAPTCHA or Cloudflare
  challenge, download or run nothing, and send no personal or project details anywhere.
- Paperback's code is a **reference for technique only**: quote no code, and note each repository's licence.
- Cite a URL for every factual claim and mark anything unverified. Write plainly for a new-grad developer.

When done, report the file path, the top 5 in order, and the bucket counts.
