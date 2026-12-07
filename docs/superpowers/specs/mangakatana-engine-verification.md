# MangaKatana engine verification

The unpublished implementation is ready for review with one validation gap: **MK01 remains an infrastructure ERROR**, not a proved mutation kill. Its latest native failure is “Timed out while preparing execution worker”; the earlier attempt failed simulator launch preflight. No further blind retry was run before releasing the lease.

## Candidate and provenance

- App validated code head: `2340d8b01f8589ca5a0604fa99c6d55a8979cd27` (proof/report commit follows).
- Engine: `d481f39c21ad6f3182df00b1441a63e3fb811e3c` at `/Users/eliasmagdaleno/mangacarta-sources-mangakatana`, branch `mangakatana-engine`; author and committer proxy-link `<332702946+proxy-link@users.noreply.github.com>`.
- Script SHA-256: `d0a9b92d13631ee4bc492761e1dc788e5a121c3169b14ba7d8121113cbbc05d7`. Engine/app copies and both candidate index pins match exactly.
- Published engine baseline `524911f9d8da4fd95573b027d11be9a94bf195f8` includes Cubari. Every previous bundle/version/pin and every previous non-index file is preserved byte-for-byte; the root-index diff only appends MangaKatana.
- [Acceptance/implementation brief](mangakatana-engine-worker-spec.md), [exact declaration](../../../MangaCartaTests/__Fixtures__/mangakatana/index.json), [raw HTML provenance](../../../MangaCartaTests/__Fixtures__/mangakatana/provenance.json), [native proof](mangakatana-engine-proof.json).

## Native results

| Gate | Result |
|---|---|
| Initial focused suite | 32 XCTest passed, 0 failed/skipped |
| Full unit target at `b454d4bef290e4b9ae4e2cd4ff66ed383853eb97` | 1,454 XCTest passed + 6 skips; 462 Swift Testing definitions / 493 executions passed; 0 failed |
| Restored focused suite at `2340d8b01f8589ca5a0604fa99c6d55a8979cd27` | 32 XCTest passed, 0 failed/skipped |
| Restored app build | Passed |
| Changed-file strict SwiftLint | 0 violations |
| New compiler warnings | 0 in the added test file; existing unrelated warnings are retained in the artifact audit |
| Mutations | 24 named assertion kills, 0 survivors, 1 unresolved infrastructure ERROR |

Framework counts come from saved native Test Case and Arguments nodes, matched to XCTestCase inheritance or declarations in `import Testing` source files; zero cases are unclassified. The aggregate full-unit summary reports 1,916 passed definitions and six skips. Parameterized Swift Testing adds 31 executions. The full gate precedes later test-only assertion strengthening and the published-index snapshot update; all changed tests and final snapshot are covered by the restored 32-test gate. The engine bytes are unchanged across those gates.

The [mutation table](mangakatana-engine-mutations.md) and native proof retain both attempts. The first run reported eight detections and 17 launch ERRORs; audit accepted seven explicit assertion kills and retained one caught HTTP exception. Retrying with explicitly enabled parallel testing proved 17 additional cases, including MK10 with an explicit assertion, and left MK01's worker-preparation timeout unresolved. All 18 infrastructure failures are preserved and excluded from the kill count.

The repository mutation CLI was used unchanged. A retained local xcodebuild wrapper adds `-parallel-testing-enabled YES`, records the effective command and fresh available disk before each build, and refuses to build below 6 GiB. All destinations are exactly `platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5`; no UI or live suites, image downloads or page-script execution ran. Preserved failure details distinguish assertions from launch failures.

## Remaining and cleanup

MK01 needs a genuine named assertion kill on a healthy runner before claiming every mutation is proved. The candidate stays unpublished; app PR review and the owner's exact engine path/hash publication gate remain with the coordinator/main session.

Compact native summaries, raw test trees, framework/source classification, mutation details and infrastructure logs are retained at `/tmp/mc-mangakatana-proof/compact`, with a compressed archive beside it. Cleanup/disk/process evidence is recorded there and in the proof JSON after removing this worker's raw validation, derived data, mutation scratch and copied Secrets.xcconfig. No simulator, worktree or other worker output was removed.

Cleanup verified 18 GiB available and no xcodebuild, mutation or xctest processes. Both worktrees are clean after the proof commit; completion mail releases the exclusive lease. The archive SHA-256 is recorded in the proof JSON.
