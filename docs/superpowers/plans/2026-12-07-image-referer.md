# Bounded image Referer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. No helpers are authorized. Steps use checkbox syntax for tracking.

**Goal:** Implement the bounded page-image capability approved by the owner on 2026-12-07 (`msg_5a7b0aea4d40`).

**Architecture:** A validated declaration policy becomes an immutable Source-qualified page policy passed through reader rendering and prefetch into the graph-owned image cache. Central request eligibility and full cache identity keep covers/local files/reporting separate. Existing page URLs and vector references remain unchanged.

**Tech Stack:** Swift 6.0-compatible Foundation/SwiftUI/UIKit, XCTest/Swift Testing; no dependencies.

**Spec:** `docs/superpowers/specs/2026-12-07-image-referer-capability-proposal.md` at `27c6a14`, approved by the dispatch's binding contract. ADR-0003 Amendment 15 and Host API Amendment 9 will own decisions and wire rules respectively.

## Global Constraints

- Host API 1.6, explicit minimum at least 1.6, `Page.headers` remains reserved.
- One HTTPS origin-only Referer ending in `/`, already an exact declared HTTP/browser origin; separate exact nonempty asset-covered destinations. No open-asset combination or redirects.
- Pages only; covers, local/vector paths and image reports unchanged. Cookieless, streamed 32 MiB, predecode 100 MP and public DNS/peer checks remain mandatory.
- Ask on install and normalized policy change before persistence; reorder/removal do not ask. Decline retains the complete old bundle.
- No native execution until explicit lease; write tests first but defer native red/green proof per dispatch. No push, PR, engine or live checks.

## Review Focus

- A same-URL policy change must restart the rendered task and paged zoom content, not merely miss disk.
- A policy passed to local files must still use original file identity and bypass all network/report work.
- Policy reordering/default port normalization must neither reprompt nor fragment cache identity.
- A bundle with multiple installed Sources must retain every prior script/record/registration on one decline.
- Production prefetch must use the injected cache and the same immutable policy as both reader modes.

### Task 1: Declaration contract and acknowledgement

**Files:** Amend `docs/adr/0003-extension-substrate.md`, owning Host API design and proposal status; modify `MangaCarta/Models/{SourceDeclaration,SourceDeclarationValidator,HostAPIVersion}.swift`, `Services/ExtensionInstaller.swift`, `Models/RepositorySettingsViewModel.swift`, `Views/SettingsView.swift`; extend their existing test files.

**Interfaces:** `ImageRefererPolicy(origin: String, destinations: [String])` is a normalized validated value with restricted construction in the declaration validator file. `NetworkPolicy.imageReferer: ImageRefererPolicy?` defaults absent. `AdultInstallAcknowledgement.imageReferer` carries the policy for disclosure.

- [x] Write declaration tests: valid canonical origin/default port/reordering; malformed raw controls/whitespace/percent escapes, keys/types/path/query/credentials, destination coverage/subdomains/wildcards, empty list, open assets and both selected/explicit minimum version gates; legacy behavior and Page.headers rejection at 1.6.
- [x] Write installer/settings tests: install decline, added/changed policy, equivalent reorder/removal, combined adult copy with exact origin/destinations; bundle-wide state/scripts/registry retention and restore.
- [x] Record accepted owning amendments and proposal status/link without copying the new owning contract into the proposal.
- [x] Implement bounded parser, typed policy, version support and precommit acknowledgement delta. Native tests remain pending lease; later run red against preimplementation production snapshot, green against implementation.
- [x] Commit this cohesive slice after static parse/lint review; do not claim native completion.

### Task 2: Explicit image request identity and transport

**Files:** Create synchronized `MangaCarta/Models/PageImagePolicy.swift`; modify `Services/ImageCache.swift`; create `MangaCartaTests/ImageRefererTests.swift` with xcp.

**Interfaces:** `PageImagePolicy(sourceID: QualifiedSourceID, referer: ImageRefererPolicy)` exposes `referer(for: URL) -> String?` and `cacheIdentity(for: URL) -> String`. `ImageCache` load/peek/key/prefetch APIs add `pagePolicy: PageImagePolicy? = nil`. File URLs always ignore policy. Existing raw URL fetch override stays compatible; URLRequest-aware `sessionFetcher` proves headers.

- [x] Write request-aware tests for exact header eligibility, unmatched/subdomain/ports, no Cookie/Origin/auth, reports unchanged, policy removal, DNS/private/missing-peer/redirect refusal and byte/pixel caps retained.
- [x] Write same-URL memory, offline disk, peek and prefetch isolation tests across Sources and full policy changes, including equivalent normalization and legacy no-fallback; cover/file URL-only behavior.
- [x] Implement centralized request identity and sole Referer construction while preserving existing transport and cache order. Use the same identity for every cache lookup/skip/write.
- [x] Static parse/lint, commit; preserve native red/green/mutation work for lease.

### Task 3: Source and reader production wiring

**Files:** Modify `Models/{MangaSource,ExtensionSource,ReaderViewModel}.swift`, `Views/ReaderView.swift`, `Views/Components/CachedAsyncImage.swift`; extend adapter/pipeline/VM tests and request-aware view integration tests.

**Interfaces:** `MangaSource.pageImagePolicy: PageImagePolicy?` defaults nil; ExtensionSource builds it from its validated declaration. `ReaderViewModel.pageImagePolicy` is captured at initialization; its prefetch closure accepts `([URL], Int, ImageLoadReportTarget?, PageImagePolicy?)`. `CachedAsyncImage` adds default-nil policy and uses full identity for `.task` plus cancellation-safe phase assignment. Both reader modes pass it; paged content identity includes it.

- [x] Write source/lifecycle/restore exposure and actual injected-cache VM prefetch tests; update existing closure signatures without dropping assertions.
- [x] Add hosted rendered-image tests that exercise paged/webtoon loading and retry via URLRequest-aware cache seam; assert same-URL policy change reloads; covers/local/vector/report paths remain unaffected.
- [x] Implement full wiring and task/content/retry identities without changing page URLs, vector providers, progress or cover consumers.
- [x] Static parse/lint and whole production diff self-review; commit and report checkpoint/readiness to coordinator, then ask for lease and end turn.

### Task 4: Native evidence and mutation proof (explicit lease required)

**Files:** Add `docs/superpowers/specs/image-referer-mutations.json` and verification report; update this checklist/checkpoint and CLAUDE implementation state only after completion.

- [x] Copy ignored secret without printing; fresh disk check each build, pause below 6 GiB/stop below 4 GiB. Use own derivedData; required iPhone 17 Pro iOS 26.5 destination and parallel testing YES on every invocation.
- [x] Establish native red/green behavior for each new contract branch, focused suites then full unit target and relevant hermetic disclosure/reader UI. Keep summaries/test trees/details/counts/screenshots before deleting raw outputs.
- [x] Run independent behavioral mutations using `scripts/mutate.py --keep-logs`: policy parsing/version/open-assets, exact eligible request header, cache Source/policy/legacy isolation, each production reader/prefetch context edge, disclosure update delta/atomic decline and existing transport/report safeguards. Require named assertions/nonzero tests; infrastructure failure is ERROR.
- [x] Restore and run final gates/build/lint; review warnings/diff; record exact framework counts, mutation table, evidence paths and limitations.
- [x] Remove only own raw outputs/copied secret after compact proof preserved; show disk/no-own-test-process proof, release lease to coordinator, send one worker_done. No main handoff edits or unrelated cleanup.

## Self-review and execution record

2026-12-07: Checked all approved proposal sections against tasks 1–4; no contract gaps found. Shared interfaces above use one optional PageImagePolicy consistently, with nil defaults preserving covers and old Sources. Native verification is deliberately pending the exclusive lease, not waived. Execution is inline as explicitly requested; coordinator reviews the plan and entire production diff.

Implementation draft: `0f4f6de` (28 files, production + tests + owning amendments); syntax parse of all 23 changed Swift files exits 0, lint exits 0 with six warnings in unchanged routines, and all 26 mutation targets pass `mutate.py --check` on the committed tree. None of the task completion boxes above implies native proof: **no build or test has run**, and no native lease or copied secret exists yet. The scoped execution/checkpoint ledger is `.superpowers/sdd/2026-12-07-image-referer/progress.md`.

After a grant, use the following command shapes from this worktree, with a fresh result path each run and disk checks first. The focused gate selects `ImageRefererTests`, `ImageRefererReaderTests`, `SourceDeclarationValidatorTests`, `ExtensionDomainSchemaTests`, `ExtensionSourceTests`, `ExtensionInstallerTests`, `RepositorySettingsViewModelTests`, `ReaderPagePipelineTests`, `ReaderViewModelTests`, `ImageCacheNetworkTests`, `ImageLoadReportCacheTests`, `ImageLoadReporterTests`, `LocalImageCacheTests` and `PDFPageCanvasTests` via repeated `-only-testing:MangaCartaTests/<suite>` arguments. Expected green: nonzero executed tests, zero failures; preserve native summary and tree rather than infer counts from source annotations.

```sh
# Run only after the explicit lease, copying ignored Secrets.xcconfig first.
xcodebuild -scheme MangaCarta -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -parallel-testing-enabled YES -derivedDataPath "$PWD/.superpowers/sdd/2026-12-07-image-referer/DerivedData" \
  -resultBundlePath "$PWD/.superpowers/sdd/2026-12-07-image-referer/native/full-unit.xcresult" \
  test -only-testing:MangaCartaTests

python3 -I scripts/mutate.py docs/superpowers/specs/image-referer-mutations.json --keep-logs \
  --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  --derived-data "$PWD/.superpowers/sdd/2026-12-07-image-referer/DerivedData" \
  --report docs/superpowers/specs/image-referer-mutations.md

# Same xcodebuild flags/own paths, fresh result bundle; focused hermetic UI:
# test -only-testing:MangaCartaUITests/RepositorySettingsUITests
```

For deferred red proof, use compilation-valid behavioral reversions from the mutation manifest against the new tests, then restore and rerun; do not count absence-of-new-type compiler errors as red tests. The retry regression presently exercises the real recreated CachedAsyncImage pipeline; direct retry-button interaction remains an item to check during native validation. Hosted reader tests isolate rendering from preload using two cold injected caches to expose either dropped policy; the application's one graph-owned cache remains unchanged.

2026-12-08 completion: native proof, the 39-row mutation table (39 KILLED on named assertions; the original ERROR/SURVIVED outcomes are kept in its history) and the final gates are recorded in [the verification report](../specs/image-referer-verification.md). The final combined gate is **not fully green**. Units are 1983 passed, 6 skipped and 0 failed. The long AX5 disclosure UI case fails at the XCTest audit's screenshot render whenever a second UI class shares the simulator through a parallel clone, and passes when its suite runs alone, which matches how CI runs it (serially). The report explains this; it is not waived. The scratch ledger in `.superpowers/` is not committed.
