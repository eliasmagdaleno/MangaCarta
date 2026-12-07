# Image Referer capability — approved proposal

Approved by the owner on 2026-12-07 (`msg_5a7b0aea4d40`), originally reviewed at `27c6a14`.
The original proposal remains in that commit. This document retains its investigation evidence;
accepted decisions now belong to [ADR-0003 Amendment 15](../../adr/0003-extension-substrate.md#amendment-15--a-source-may-declare-a-bounded-page-image-referer-2026-12-07),
and the exact wire/version/validation contract belongs to [Host API Amendment 9](2026-09-02-host-api-design.md#amendment-9--bounded-page-image-referer-host-api-16-2026-12-07).
Implementation and proof are tracked in [the implementation plan](../plans/2026-12-07-image-referer.md).

## Investigation evidence (2026-12-07)

All code locations below refer to `f6790a9e472b4ec9b854ff7d549dfe2f07cd9007`, before implementation.
No live image download, site script execution or copied extension code formed part of this research.
The targeted live handoff read was `origin/main:docs/superpowers/handoff/2026-12-06-coordinator-running.md`,
lines 74–96 and 269–277; its current queue is not owned by this document.

**MangaBox need, with limits.** Existing catalogue research describes four mirrors of one catalogue,
not four independent catalogues (`docs/research/2026-11-30-paperback-catalog.md:139`, `:209`). Its
recorded interceptor observation is `referer: <site>/` (`:182`), and the proposed first Source was
MangaKakalot (`:250`). That research explicitly had not downloaded images (`:273`). The later live
handoff entry above records MangaBat and SushiScans returning 403 without Referer, and owner
authorization to design this capability. It does **not** record a reproducible successful root-only
request, exact CDN list, cover requirement, or a check of every MangaBox mirror. Thus root-only is
an evidence-aligned recommendation, not a claim that all mirrors are verified compatible. No live
images or site scripts were fetched/executed in this investigation, and no extension code copied.
The next MangaBox slice must first preserve that missing evidence; if a root Referer fails, stop
and return the requirement instead of silently widening the capability.

Primary protocol reference consulted: [RFC 9110 §10.1.3](https://www.rfc-editor.org/rfc/rfc9110.html#section-10.1.3)
permits truncation to the referring origin and forbids userinfo/fragments;
[§17.9](https://www.rfc-editor.org/rfc/rfc9110.html#section-17.9) explains browsing-context/URI
disclosure. This supports minimizing the value; it establishes no MangaBox-specific requirement.
These are the only external documentation URLs fetched for this proposal.


## Actual production path and smallest proposed seam

| Stage | Evidence in investigation checkout |
|---|---|
| Declaration and version | `SourceDeclarationValidator.swift:250` selects the highest intersection before parsing `network`; `:442` rejects unknown network keys and gates reports/open assets. `NetworkPolicy` is in `SourceDeclaration.swift:122`; `HostAPISupport.v1` advertises 1.0–1.5 at `HostAPIVersion.swift:88`. All paths here are under `MangaCarta/Models/`. |
| Runtime and result schema | `MangaCarta/Services/ExtensionRuntime.swift:173` captures selected version and network policy per invocation. `MangaCarta/Models/ExtensionDomainSchemas.swift:157` has URL-only `ExtensionPage`; `:371` rejects nonempty headers and maps all items atomically; `:544` checks declared/open asset policy. |
| Adapter/source boundary | `ExtensionSource.swift:169` captures validated declaration/validator; `:346` maps page results to `[URL]`; `:357` checks lifecycle before invocation. `MangaSource.swift:59` returns URLs and `:92` already carries a separate reporting target, with nil default at `:133` (all under `MangaCarta/Models/`). |
| Reader model and preload | `MangaCarta/Models/ReaderPage.swift:3` distinguishes `.image(URL)` / `.pdf`; `ReaderViewModel.swift:74` captures reporting context/cache, `:163` commits pages then prefetches image URLs, and `:193` selects vector provider or URL adapter. |
| Paged and webtoon | `MangaCarta/Views/ReaderView.swift:114` builds the VM with the graph cache; `:512` passes report target to `ZoomablePage`; `:576` passes it to `WebtoonPage`. Paged load/retry is `:779`/`:795`, vertical load/retry `:842`. |
| Shared view/cache entry | `MangaCarta/Views/Components/CachedAsyncImage.swift:29` receives URL/report target, reads `\.imageCache`, and keys its task only by URL (`:46`). `MangaCarta/Services/ImageCache.swift:220` peeks by URL, `:228` loads memory → file → disk → network, `:311`/`:319` prefetch by URL and memory-check first. |
| Network and redirects | `MangaCarta/Services/ImageCache.swift:174` builds a bare request, checks public connected peer/nonlocal response/exact URL/status; `:198` disables cookies/proxy/system cache; `:241` checks DNS first. `:272` uses capped `URLSessionDataFetcher`; its `:34` refuses redirects, `:112` caps accumulated bytes, `:131` rejects oversized declared lengths. Pixel inspection is `ImageCache.swift:279`. |
| Reports | `ImageCache.swift:247` selects covered report target; `:253` reports network retrieval before decode, `:259` handles attempts, `:291` builds report. `MangaCarta/Services/ImageLoadReporter.swift:73` uses a fresh jar and Content-Type only; `:94` fixes its five-field payload. |

Filenames in compact cells are relative to the directory explicitly named in that cell; all line
numbers refer to the investigation commit above.
