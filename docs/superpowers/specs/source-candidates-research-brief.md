# Task: research which content Sources MangaCarta should add next (read-only research, one Markdown report)

You are a research worker. **Write no code, change no file except the report, commit nothing, push nothing.**

## Context (read these first, in the main checkout `/Users/eliasmagdaleno/Manga-Reader`)
- `CLAUDE.md` — "Current state", especially **Extension runtime**, **Phase 4**, and "No remote content Source ships in
  the app". Sources are **engines**: a bundle script plus a `SourceDeclaration`, run by `ExtensionRuntime` in
  JavaScriptCore, published in a separate public repository the reader adds by URL. The app links to none.
- `docs/superpowers/specs/2026-09-02-host-api-design.md` — what an engine can do: host `http`, the WebView primitive
  (Cloudflare challenges, HTML extraction via injected JS), storage, rate limits, Host API 1.3 image-load reports.
- `docs/superpowers/specs/2026-09-11-repository-format-design.md` and `2026-11-09-repository-format-2-design.md`.
- `docs/adr/0003-extension-substrate.md` (with amendments) and `docs/adr/0022-no-adult-source-in-the-release-build.md`
  (the `mixed` / `adultOnly` content classes and the declared-age sheet).
- `docs/research/2026-09-22-mangadex-engine.md` — the shape of a good prior report (host fit + usage-policy duties).
- Already built: **MangaDex** (JSON API) and **WeebCentral** (HTML + WebView). Already queued as their own features,
  so out of scope except as a comparison: **Komga/OPDS** (self-hosted servers) and local files (CBZ/PDF; CBR/EPUB).
  Shelved: **comix.to** — scrambled page images need a byte-level descrambler the host doesn't have.

## Question
Which 5–10 content Sources are most worth adding next, and in what order? Consider at least: official/licensed
services with public APIs or free chapters, scanlation aggregators, other JSON-API sites like MangaDex, and
self-hosted/open protocols beyond Komga/OPDS (e.g. Kavita, Suwayomi). Include non-English options if strong.

## For each candidate, report
1. **What it offers:** catalogue size and languages, freshness of new chapters, image quality.
2. **Technical fit to the current Host API:** public API vs HTML scraping; Cloudflare or other bot protection;
   login required?; image scrambling/DRM/signed URLs; pagination; anything the host lacks (name the missing capability
   and how big it would be). Say whether it fits as a **configuration of an existing engine** or needs a new engine.
3. **Policy and legal posture:** licensed/official vs unlicensed aggregator; terms of service or API usage policy on
   third-party clients (quote ≤15 words, link the page); rate limits; whether it would need the `mixed`/`adultOnly`
   class. Flag App Store review risk plainly.
4. **Stability:** how long it has been up, domain changes, API breakage history (cite sources).
5. **Evidence quality:** what you verified from a primary source vs inferred.

## Rules
- **Primary sources first:** the site's own API docs, terms and status pages; then reputable reporting. Cite a URL for
  every factual claim. Mark anything you could not verify as unverified.
- **Read public pages only.** Never create accounts, sign in, solve or bypass CAPTCHAs/Cloudflare challenges, or
  download/run files. Send no personal or project details to any site.
- **Other readers' extension repositories** (Paperback, Aidoku, Tachiyomi/Mihon/Keiyoushi, Suwayomi) are useful
  evidence of how a site is accessed and how often it breaks. Read them as references only, quote no code, and note
  their licences.
- Don't recommend anything whose main purpose is piracy without saying so plainly; the owner decides.

## Deliverable
One file: `/Users/eliasmagdaleno/Manga-Reader/docs/research/2026-11-30-source-candidates.md`, containing:
- a summary table (candidate, kind, fit: existing engine / new engine / blocked, policy risk, recommendation);
- a ranked shortlist with a one-paragraph reason each, and what the first slice for the top pick would be;
- the per-candidate sections above;
- "Rejected and why" for anything you looked at and dropped;
- open questions for the owner.
Keep it readable for a new-grad developer: plain sentences, explain any jargon once.

When done, report the file path, the shortlist in order, and anything you could not verify.
