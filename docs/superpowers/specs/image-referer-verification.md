# Bounded image Referer verification (2026-12-08)

The implementation follows the owner's 2026-12-07 approval `msg_5a7b0aea4d40` of proposal `27c6a14`. Decisions belong to [ADR-0003 Amendment 15](../../adr/0003-extension-substrate.md#amendment-15--a-source-may-declare-a-bounded-page-image-referer-2026-12-07); the exact declaration/version/failure contract belongs to [Host API Amendment 9](2026-09-02-host-api-design.md#amendment-9--bounded-page-image-referer-host-api-16-2026-12-07). This report owns implementation verification, not new capability decisions.

## Production review

| Boundary | Reviewed production wiring |
|---|---|
| Declaration/version | `SourceDeclarationValidator.swift:502` validates before constructing the restricted `ImageRefererPolicy`; raw malformed characters, overflow ports and invalid IPv6 are refused before normalization erases evidence. `HostAPIVersion.swift` advertises 1.6. The page schema is unchanged: nonempty `Page.headers` still rejects the entire result under 1.6. |
| Source/lifecycle | `ExtensionSource.swift:199` exposes only its qualified declaration's typed policy through `MangaSource.pageImagePolicy`; old Sources default to nil. Install/restore still revalidates raw declarations. No global host map or active-source lookup supplies authority. |
| Reader/preload | `ReaderViewModel.swift:86` captures immutable policy and its production closure uses the injected graph cache; `:176` preloads image URLs only. `ReaderView.swift:515` and `:579` carry the same policy through paged/webtoon rendering. Paged content identity at `:784` and shared `CachedAsyncImage.swift:48` task identity include policy; existing reload-token Retry actions remain production actions. |
| Cache/request | `ImageCache.swift:216` supplies one Source/full-policy/URL identity to memory, disk SHA, peek and both prefetch entry points. `:281` constructs the sole eligible Referer after public DNS validation; the URLRequest-aware transport retains peer, response, caps and redirect checks. No URL-only legacy fallback exists for opted-in requests. Files explicitly keep URL identity. |
| Install/update/disclosure | `ExtensionInstaller.swift:385` asks before install persistence; `:461` compares revalidated normalized policies and `:520` asks before committing a staged whole-bundle update. Decline retains every old script/record/registration; removal/reordering do not ask. `SettingsView.swift:495` has scrolling exact-origin rows with fixed reachable actions at large type, preserving adult/report copy. |
| Unaffected paths | Covers have no policy argument. Local files and PDF/vector providers retain their paths and URLs. Image reports use their separate fixed payload/transport with no Referer. Cookieless streaming limits, public DNS/connected-peer checks, redirects refused, proxy/system-cache bypass remain production gates. |

Swift paths in this table are under `MangaCarta/Models`, `MangaCarta/Services` or `MangaCarta/Views` as appropriate; names are unique. No engine or dependency changed. Cache entries under the old URL namespace remain usable only by unopted loads and may age out; no preference, Listing or history migration is needed.

## Native proof

Final combined gate at `99921f3` (branch merged with `origin/main` at #474/#475), one invocation of the whole `MangaCartaTests` target plus `RepositorySettingsUITests` and `ImageRefererReaderUITests`, with parallel testing enabled ([summary](image-referer-evidence/final-gates/restored-final/summary.json)):

| Target | Test Case nodes | Passed | Failed | Skipped |
|---|---|---|---|---|
| `MangaCartaTests` (XCTest + Swift Testing) | 1989 | 1983 | 0 | 6 |
| `MangaCartaUITests` (two suites) | 9 | 8 | **1** | 0 |

**The combined run is red.** The red case is `testLongCombinedRefererDisclosureAtAX5CanBeReadDeclinedAndAccepted`. It fails inside `auditDisclosure`'s stable-layout `performAccessibilityAudit` with XCTest's own "Failed to get screenshot … Rendering screen failed", not a named assertion. A rerun of both UI suites without rebuilding failed the same way at the same step (8/9). Both failures happened on "Clone 2" while the other UI class ran on a sibling clone. `RepositorySettingsUITests` alone (the only UI class running) passed 7/7, including this case, which completed all first/last-host, audit, decline and accept steps in 242 s ([solo summary](image-referer-evidence/final-gates/restored-final-repo-solo/summary.json)). The disclosure mutation baseline at `28d4e4e` also passed it on the base device. CI runs the hermetic UI suites with `-parallel-testing-enabled NO`, so CI never has two UI classes sharing the simulator. This is recorded as reproducible contention under parallel clones, not waived. The failure activities of both red runs are in the full archive (see below).

The earlier integrated run at `90f7d0d` recorded 1519 XCTest passed, 6 skipped and 464 Swift Testing definitions (495 argument executions); this run's 1989 unit nodes match that total.

All native invocations used the exclusive lease, own DerivedData and `platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5`, with parallel testing enabled. Fresh disk checks were recorded before each invocation; no build was launched below 6 GiB. Native Test Case nodes and Swift Testing argument executions are separate measurements; framework mapping uses actual native trees plus source suite declarations/inheritance, never annotation totals or name punctuation.

The final reader UI cases activate the real visible Retry action in **both** modes after uncached preload/render failure; only an additional correctly headed graph-cache request can produce success. IR27 removes that production Retry action, and IR28 breaks the webtoon reload identity: both fail the named third-request assertion. Recreating a root view alone is supplemental coverage and is not counted as actual Retry proof.

The long combined mixed-adult/report/Referer case uses AX5 and 32 exact hosts. It reads and asserts the first and last host labels inside the visible scroll viewport, runs **all** audit types in stable-layout and Dynamic Type calls, declines, verifies cancellation, reopens and accepts. Contrast/textClipped remain enabled and no finding filters were added. IR29 removes scrolling and fails `RepositorySettingsUITests.swift:203` because the Install action is unreachable; [the retained frame](image-referer-evidence/screenshots/IR29-mutant-overflow-no-actions.png) shows the overflowing host list without actions.

## Mutation evidence and honest history

[The 39-row table](image-referer-mutations.md) links through [the evidence index](image-referer-evidence/index.json.gz) to exact edits/source hashes, actual nonzero native counts, named failures and source locations. Final selection: **39 distinct KILLED, 0 SURVIVED, 0 ERROR**. Every execution used `scripts/mutate.py --keep-logs`; no build, launch, SystemFailures or unreadable-result error is called a kill.

The initial 34-mutant run reported 31 KILLED, IR22/IR32 SURVIVED and IR08 ERROR. Those outcomes remain preserved. IR22 exposed missing general-content install acknowledgement proof; a direct persistence assertion closes it. IR32 exposed invalid original PNG metadata; the corrected complete BMP is independently measured as 10001×10001 before testing both opted/unopted pixel rejection without huge decode. IR08 has a clean fresh rerun; later readability never retroactively changes its original ERROR. Initial IR29 failed unrelated Settings setup and is excluded. Three later disclosure baselines failed before mutation (combined native audit, reopen setup, scroll overshoot); all remain retained and none counts as red proof. IR39 initially survived because an oversized malformed DNS label was refused before the byte guard; a normalizable long zero-padded 443 authority now exercises the intended guard.

The separate raw-origin red probe accepted overflow origin/destination ports and malformed IPv6 before the narrow parser correction; all three failures are preserved. Followup mutants independently break raw characters, port/IPv6 validation, destination count and raw byte limit. Unaffected prior mutation executions were not repeated solely for upstream merges; historical run heads and variant hashes remain explicit.

## Static checks and build

The final run built the app and both test targets without errors. Of the 15 distinct compiler warnings, the only one in a changed file is `ReaderViewModelTests.swift:142`, on a line this branch does not touch: no new warnings ([list](image-referer-evidence/final-gates/compiler-warnings.txt)). `swiftlint lint` with the repository config reports 0 errors. The six warnings in changed files are identical to `origin/main`'s output for the same files, up to line shifts ([list](image-referer-evidence/final-gates/swiftlint-changed-files.txt)). The diff uses no Swift 6.2-only constructs (isolated conformances, `nonisolated(nonsending)`, `@concurrent`, `Task.immediate`), which CI's Xcode 16.4 / Swift 6.0 would reject.

## Evidence preservation

The repository keeps compact text proof in [`image-referer-evidence/`](image-referer-evidence/), about 1.3 MiB in total. For each run or mutant, that is its native summary, run and source heads, framework definition/execution counts, executed cases, mutation source hashes, per-test failure details with source locations and the original runner reports. The final gates' summaries, warnings and lint lists are under `final-gates/`. Three screenshots are kept in `screenshots/`: the green AX5 baseline at the first and the last host, and the IR29 mutant's overflowing host list with no reachable actions. Text files are gzip-compressed. [`index.json.gz`](image-referer-evidence/index.json.gz) records the original and retained SHA-256 of all 1389 harvested artifacts, including the ones moved out.

The full 25 MB evidence set is archived **outside the repository** (2026-12-08): `/tmp/mc-image-referer-proof/image-referer-evidence-full.tar.gz`, 18 MB, SHA-256 `d4668492c9f9248d38e6358bd4b5d49969152bab00ea0b60ea8bea33da6b76c0`. It holds what was removed from the branch: full native logs, test trees, Swift Testing argument leaves, every UI attachment and video frame, the long AX5 failure activities and the harvesting logs. `/tmp` is not durable. Copy the archive somewhere permanent if it must outlive this machine's next cleanup; the hashes in `index.json.gz` verify it. The full set was also committed in `0c65dda` before being removed, so `git show 0c65dda:<path>` recovers any file.

## Cleanup

After the compact proof above was written, the task's own DerivedData, raw `.xcresult` bundles, `scripts/mutate.py` scratch directories and the copied, git-ignored `Secrets.xcconfig` were removed. The worktree, simulators and other sessions' files were left alone.

## Remaining owner pass

No live Source image download, account or device check, or engine change or publication occurred. Root-only MangaBox compatibility is not claimed; if it proves insufficient later, the approved contract requires returning to the owner. Final installed-Source/device/VoiceOver checks and App Store submission review remain the owner's last pass.

The current privacy manifest already declares Product Interaction linked, not tracking, with App Functionality (and Analytics). [Apple's primary documentation](https://developer.apple.com/app-store/app-privacy-details/) was checked on 2026-12-07. The review recommendation is to retain those stricter flags and describe Source-origin disclosure under App Functionality; this is an inference for the owner's submission review, not an accepted new category decision or a claim about third-party retention. A proposed Sources-policy paragraph is preserved in the evidence `privacy-review-draft.md`; no public policy, App Store Connect record or manifest was published/changed by this task.
