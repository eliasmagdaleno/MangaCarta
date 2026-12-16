# Repository format 2 slice 3 verification

Native code tested at `f71b25d` (the preceding full 24-mutation run used `6ac179d`). The final report/availability commits preserve those tested production bytes. Xcode 27.3, iOS 26.5, iPhone 17 Pro; parallel testing enabled, worktree `.derivedData`.

| Gate | Observed result |
| --- | --- |
| Focused installer, consent, coordinator, scheduler, trust and rotation | 109 passed, 0 failed, 0 skipped |
| RepositorySettingsUITests | **RED:** 7 passed, 1 failed |
| Isolated UI failure retry | **RED:** 0 passed, 1 failed; same screenshot rendering error |
| Full MangaCartaTests, before cleanup follow-up | **RED:** 2331 passed, 1 failed, 6 skipped; 2338 total |
| Full MangaCartaTests, final cleanup follow-up | **RED:** 2331 passed, 1 failed, 6 skipped; 2338 total |
| MALHubResolutionTests isolated suite | 17 passed, 0 failed, 0 skipped |
| Original mutation run | 24 KILLED, 0 SURVIVED, 0 ERROR |
| Final cleanup mutation run | T4 and added T4b KILLED; 25 unique kills across both runs |
| Mutation manifest check | 25 definitions valid |
| SwiftLint error gate / git diff check | No errors |

The UI failure is `RepositorySettingsUITests.testLongCombinedRefererDisclosureAtAX5CanBeReadDeclinedAndAccepted`: screenshot creation fails with “Rendering screen failed.” It reproduced once in isolation; the test was not edited. The full-suite failure is `MALHubResolutionTests.testDeadlineCutsOffSlowSearchWithoutChallenge`: its `< 2` seconds assertion observed 2.178 seconds in the first run and 2.312 seconds in the final run. Its declared suite passed all 17 tests in isolation. A prior method-selector retry executed zero tests and is not counted as a pass.

An initial mutation baseline stopped with simulator runner launch “Busy / Application failed preflight checks” before any mutation. Booting the designated device preceded the successful green-baseline runs. The initial Xcode 27.3 component mismatch was resolved by the owner; this worker did not repair the shared toolchain.

[Mutation manifest](repository-format-2-slice3-mutations.json), [all mutation results](repository-format-2-slice3-mutations.md), [cleanup rerun](repository-format-2-slice3-cleanup-mutations.md).

Commands used the exact destination `platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5`; test invocations included `-parallel-testing-enabled YES -derivedDataPath .derivedData`. Mutation execution used `python3 -I scripts/mutate.py` with `--keep-logs`, the exact destination and `--derived-data .derivedData`; the final cleanup rerun selected `--only T4,T4b`. Disk space stayed above 43 GiB. Compact counts and failures above are retained; this worker’s derived data and raw result bundles were removed after recording them.

Existing tests changed: `ExtensionInstallerTests.testTwoSourcesFromOneBundleShareOneScriptFile` now expects the digest-named filename; the single last assertion in `RepositoryTrustTests.testBoundRepositoryRefusesFormat1OnRefreshChangeURLAndReAdd` was removed with coordinator approval because it encoded the add-as-new key inheritance prohibited by #500. Existing acknowledgement tests remain unedited. `UpdateSchedulerTests` gained the planned order/budget cases.

The owner approved the per-bundle status rows and classification-changed sheet copy on 2026-12-15. No publication-window, release, engines-repository, new UI-suite or CI-shard work was included.
