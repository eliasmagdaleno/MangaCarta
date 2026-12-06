# IMG1 streaming regression evidence

Verified locally on 2026-12-06 against `d3f5622`, including the regression from
`5d59482`, on the leased iPhone 17 Pro / iOS 26.5. This is verification evidence for
the [image transport design](2026-12-01-cubari-open-asset-origins-design.md), not a
change to that design. No production or test-fixture adjustment was needed.

## Result

The reviewed mutation runner at `1169a207cc73a50ca007e5c7f0a7afa3c4c6ff7a`
classified IMG1 as **KILLED**, using actual named test results from xcresult.

| Run | Real tests | Passed | Failed | Skipped | System Failures |
|---|---:|---:|---:|---:|---:|
| Unmodified named-test baseline | 1 | 1 | 0 | 0 | 0 |
| IMG1 mutant | 1 | 0 | 1 | 0 | 0 |
| Restored `ImageCacheNetworkTests` class | 10 | 10 | 0 | 0 | 0 |

The mutant's `testIdentifierString` is
`ImageCacheNetworkTests/realURLSessionEnforcesStreamedImageByteLimit()`.
Its native failure is **`Issue recorded: oversized streamed response unexpectedly
succeeded`**, at `MangaCartaTests/HostCapabilityTests.swift:615`. It ran for
0.035 seconds. The same test passed in the baseline (0.027 seconds) and restored
class (0.058 seconds). There were no runtime warnings in these xcresult summaries.

The runner's exact table:

| id | description | result | killed by |
|---|---|---|---|
| IMG1 | disable streamed response byte enforcement | KILLED | `ImageCacheNetworkTests/realURLSessionEnforcesStreamedImageByteLimit()` |

1 killed, 0 survived, 0 equivalent, 0 error (of 1).

The [committed mutation](image-load-streaming-mutations.json) removes the streamed
byte check alone; the expected-length header check stays active. The loopback fixture
sends nine bytes with no Content-Length and a four-byte cap. Therefore the mutant's
successful fetch reaches the explicit failure above, rather than being rejected by
the unchanged header check. `ImageCache.makeSessionFetcher()` separately supplies
the production 32 MiB cap, covered by `productionFetcherIsByteCapped()`.

## Why earlier launches were invalid

The saved 2026-12-04 native result contains zero real test cases and one synthetic
`System Failures` entry, `MangaCarta encountered an error`. Its SpringBoard `Busy`
error is not a test kill.

Historical unified logs from the named simulator show the concrete launch blocker:

```text
2026-12-04 17:39:17.032 SpringBoard: Non-demoted placeholder for Elias-Magdaleno.Manga-Reader has no associated NSProgress!
2026-12-04 17:39:18.396 SpringBoard: Cannot launch application scene ... while it's application is being updated
2026-12-04 17:39:28.638 SpringBoard: Cannot launch application scene ... while it's application is being updated
2026-12-04 17:39:28.638 SpringBoard: Exhausted retry attempts for opening application: Elias-Magdaleno.Manga-Reader
```

MobileInstallation logged a successful app installation, while SpringBoard still
treated the app as updating. The simulator syslog also shows a reboot between the
old baseline and mutant. This identifies an installation/launch-state blocker;
it does not establish why the update state remained set.

For this run, the original named device started shut down, with no test/build process
running and 22 GiB free. It was explicitly booted and `simctl bootstatus` checked.
Every xcodebuild received **`-parallel-testing-enabled YES`**, and the test logs show
successful launches on `Clone 1 of iPhone 17 Pro`. The old failing launch targeted
the original device directly. These runs establish valid proof through clone
execution; they do not claim to fix the original device's installation behavior.
No simulator was erased, deleted, reset, or uninstalled.

## Commands and checks

The fixed runner was invoked from this worktree, without copying its patch into this
branch:

```sh
PATH="/tmp/mc-image-proof-tools:$PATH" python3 -I \
  /Users/eliasmagdaleno/orca/workspaces/Manga-Reader/mutation-errors/scripts/mutate.py \
  docs/superpowers/specs/image-load-streaming-mutations.json \
  --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  --derived-data "$PWD/.derived-image-proof" --keep-logs \
  --report /tmp/mc-image-proof-img1-table.md
```

The temporary `xcodebuild` wrapper checked free disk before every invocation, refused
to run below 6 GiB, and exec'd `/usr/bin/xcodebuild` with the unchanged arguments plus
`-parallel-testing-enabled YES`. It did not change selectors, builds, source, or
results. Pre-build free space was 20.20 GiB for baseline, 19.00 GiB for mutant, and
19.07 GiB for the restored class. Baseline build/test took 23s/32s; mutant 5s/40s.

Restored verification used the same destination and derived data:

```sh
PATH="/tmp/mc-image-proof-tools:$PATH" xcodebuild -scheme MangaCarta \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -derivedDataPath "$PWD/.derived-image-proof" \
  -resultBundlePath /tmp/mc-image-proof-restored-class.xcresult \
  test -only-testing:MangaCartaTests/ImageCacheNetworkTests
swiftlint lint --config .swiftlint.yml --strict MangaCartaTests/HostCapabilityTests.swift
```

Strict changed-file lint: **0 violations**. The full baseline compile emitted no
warnings for `HostCapabilityTests.swift`; 81 compiler warning diagnostics were in
untouched files. The existing non-exhaustive switch warning in
`URLSessionDataFetcher.swift:157` appears in baseline, mutant, and restored build.
The mutation config also passed `mutate.py --check`, and the fetcher was restored
byte-for-byte to HEAD before the class rerun.

## Retained proof and remaining work

Compact native summary/test JSON for all three runs, the runner transcript/table,
disk checks, guard source, strict-lint output, compiler diagnostics, and launch/log
excerpts are retained locally in `/tmp/mc-image-proof-evidence/`. Raw xcresults,
mutation scratch, and this worktree's derived data were removed after extraction.

The owner's live installed-Source reading check remains outstanding. This proof
uses a hermetic loopback response and does not replace that live check.
