# Offline site fixtures

Captured HTML for the S6 port tests (`WeebCentralPortTests`). Nothing here is fetched at
test time: both the compiled `bundled WeebCentral Source` and the configuration-backed Extension
load these files into a `WKWebView` with every subresource blocked and the page's own
JavaScript disabled, so the DOM under test is exactly the server-rendered markup below.

| Directory | What it is |
|---|---|
| `weebcentral/` | Real WeebCentral responses, captured **2026-09-11** with the host's pinned iOS Safari User-Agent. Listing and chapter-list pages are truncated after the first few `<article>` / chapter rows; nothing else is edited. These are the volatile ones — a WeebCentral redesign means recapturing them. |
| `pagedink/`, `slugcomics/` | Two synthetic sites. They exist to prove the engine is generic (acceptance criterion 1), and are deliberately structured unlike WeebCentral: different markup, different id path segments, different pagination. No such sites exist. |

Fixtures are resolved from `#filePath`, the convention `RecommendationGoldenTests` already
uses, so adding one needs no `project.pbxproj` edit.
| `madara/` | Real LilyManga responses, captured 2026-11-30 with the pinned iOS Safari UA. Search, both feed orders, page two, detail, POST chapter fragment, and chapter page are offline fixtures. |
| `mangathemesia/` | Real Thunderscans pages, captured 2026-12-01 with the pinned iOS Safari UA. Listing, home updates, detail, and reader responses are offline fixtures. |
| `mangakatana/` | Unedited public MangaKatana HTML, captured 2026-12-07 UTC with the pinned iOS Safari UA; URLs, times and SHA-256 values in `provenance.json`. Real-runtime tests use only hermetic HTTP fixtures and never execute site scripts or fetch images. |
| `repository-signing/` | Not a site. `rotation-vector.json` is the rotation vector shared with the engines repository (format 2 plan, section 8.3); its keys come from public bytes and must never sign a real repository. `repositories-format1.json` is a `repositories.json` `RepositoryStore` wrote on 2026-12-09, before any signing field existed, holding made-up records. |
| `opds/suwayomi/`, `opds/komga/`, `opds/kavita/` | Real OPDS 1.2 responses from Suwayomi 2.4.2373, Komga 1.30.3 and Kavita 0.9.1.4, captured 2026-12-09 from servers run on loopback with original generated books. Read by `OPDSFeedParserTests` and `ServerSourceIDsTests`. Each directory has its own `README.md` and `provenance.json`. |
| `opds/synthetic/` | Hand-written OPDS edge cases and hostile documents. No server produced them. |
| `mangagoku/` | Unedited public MangaGoku HTML and chapter-list JSON, captured 2026-12-08/09 UTC with an iOS Safari UA, no cookies; URLs, statuses, times and SHA-256 values in `provenance.json`. Real-runtime tests use only hermetic HTTP fixtures and never execute site scripts or fetch images. |
