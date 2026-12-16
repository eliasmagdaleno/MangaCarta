# Komga / OPDS slices 4–5 verification

Verified 2026-12-15 on production/test head `a53427b` with Xcode 27.3, iPhone 17 Pro on iOS 26.5, parallel testing enabled, and worktree `.derivedData`. Documentation-only proof commit follows this head. CI's Xcode 16.4 / Swift 6.0 build result is tracked in PR #507; the local results do not establish that toolchain's compatibility.

## Final native gates

| Gate | Result |
|---|---|
| Focused units: ServerSettingsViewModelTests, ServerSourceTests, ServerSourceRegistrarTests, ServerImageAuthorizationTests, ServerTransportTests, ServerStoreTests | 53 passed, 0 failed |
| ServerSourceUITests | 2 passed, 0 failed |
| RepositorySettingsUITests | 8 passed, 0 failed |
| Full MangaCartaTests | 2312 passed, 6 skipped, 0 failed |
| SwiftLint | Zero error output |
| Manifest validation | All 16 definitions valid |

The long combined Referer disclosure test at AX5 passed in the repository UI suite. `MALHubResolutionTests.testDeadlineCutsOffSlowSearchWithoutChallenge` passed in the full unit suite (1.711 seconds); neither known failure was assumed or hidden.

Commands used the scheme MangaCarta, destination `platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5`, `-derivedDataPath .derivedData`, and `-parallel-testing-enabled YES`. The focused run selected the six named suites; UI runs selected their respective suite; the full run selected MangaCartaTests. Every run executed nonzero tests. Battery and disk were checked before each long run and remained above the dispatch thresholds.

## Reds found and corrected

The first focused run on `0141412` passed 49 tests and failed these three new tests:

- `normalizesAddressesAndProbeCandidates`: Foundation URL.path returned `/proxy` while the assertion expected `/proxy/`. Corrected the path assertion; URL construction behavior is unchanged.
- `noneAuthDeletesOldPassword`: `.none` on an optional enum comparison resolved to Optional.none. Named `ServerAuthMode.none` explicitly.
- `editPreservesIdentityAndRemoveKeepsReadingData`: the reopen assertion ran before HistoryStore's throttled write. Added the existing explicit `history.flush()` before reopening.

The initial server UI run on `7dff9cd` passed 1 and failed `testAddBrowseReadRemove` at the final unavailable-state assertion. Its accessibility tree showed the retained Library title and the existing message “Chapters couldn't load. No source is available for this title.” The test expected the nonexistent “Source unavailable” text. Corrected only the assertion; both UI cases then passed on `a53427b`.

## Mutation execution and infrastructure errors

Ran `python3 -I scripts/mutate.py docs/superpowers/specs/komga-opds-slice4-mutations.json --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' --derived-data .derivedData --keep-logs --report docs/superpowers/specs/komga-opds-slice4-mutation-report.md`.

The first attempt had a green baseline, S4-01/S4-02/S4-03 ERROR, and S4-04 KILLED. All three errors were simulator launch failures: SBMainWorkspace Busy, “Application failed preflight checks”; no named test assertion ran in those error results. Stopped cleanly during S4-05 (no result), verified file restoration and no remaining xcodebuild, and restarted only the leased simulator ADDAB2F8-38C7-4D44-97EA-4E98281CF691. The fresh full run had a green baseline and the results below. The earlier ERRORs are not counted as kills.

Initial logs: `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-53kbmwle`. Native log/summary files use `/tmp/komga507-*`; successful UI screenshots and accessibility trees were exported to `/tmp/komga507-server-ui-artifacts` before DerivedData cleanup. Mutation raw logs and xcresults were retained with --keep-logs.

| id | description | result | killed by |
|---|---|---|---|
| S4-01 | scheme-less public addresses use cleartext | KILLED | `ServerSettingsViewModelTests/normalizesAddressesAndProbeCandidates()` |
| S4-02 | probe fallback order reversed | KILLED | `ServerSettingsViewModelTests/failedProbeRequiresExplicitUnchangedSaveAnyway()` +2 more |
| S4-03 | allow save-anyway after changing failed draft | KILLED | `ServerSettingsViewModelTests/failedProbeRequiresExplicitUnchangedSaveAnyway()` |
| S4-04 | persist discovered secret URLs | KILLED | `ServerSettingsViewModelTests/restoredSearchCapabilityAndKeyFreeTemplateSurviveRelaunch()` +1 more |
| S4-05 | edit mints new server identity | KILLED | `ServerSettingsViewModelTests/noneAuthDeletesOldPassword()` +1 more |
| S4-06 | remove fails to unregister | KILLED | `ServerSettingsViewModelTests/editPreservesIdentityAndRemoveKeepsReadingData()` |
| S4-07 | restoration forgets discovered capabilities | KILLED | `ServerSettingsViewModelTests/probeOrderAndErrorMessages()` +1 more |
| S4-08 | Kavita address keeps raw key | KILLED | `ServerSettingsViewModelTests/kavitaSecretsNeverPersist()` +1 more |
| S4-09 | search ignores capability | KILLED | `ServerSettingsViewModelTests/noSearchCannotDispatchFromViewModel()` |
| S4-10 | image sign-in state fails to reach Settings | KILLED | `ServerSettingsViewModelTests/productionGraphSharesAuthorizationAndSignInState()` |
| S4-11 | composition authorizer reads another configuration | KILLED | `ServerSettingsViewModelTests/productionGraphSharesAuthorizationAndSignInState()` |
| S4-12 | stale probe saves after draft cancellation | KILLED | `ServerSettingsViewModelTests/staleProbeCannotSaveChangedOrCancelledDraft()` |
| S4-13 | public cleartext validation omitted | KILLED | `ServerSettingsViewModelTests/refusesCleartextToPublicHost()` +1 more |
| S4-14 | probe sign-in failure presented as unreachable | KILLED | `ServerSettingsViewModelTests/unauthorizedNeverGetsLocalNetworkHint()` +1 more |
| S4-15 | None authentication retains previous password | KILLED | `ServerSettingsViewModelTests/noneAuthDeletesOldPassword()` |
| S4-16 | cancelled successful probe still saves credentials and registers server | KILLED | `ServerSettingsViewModelTests/cancelDuringProbeSavesNothing()` +1 more |

16 killed, 0 survived, 0 equivalent, 0 error (of 16).

## Follow-up changes and limits

The Swift 6.0 overlapping optional access was split into a local read followed by assignment. Scanned the whole Swift branch diff for other overlapping optional/inout reads and writes; found no others.

The approved additional fix keeps Cancel and swipe dismissal available while probing, stores and cancels the probe task, and invalidates the draft on dismissal. A late response cannot save a cancelled draft. Once persistence begins, an independent task finishes credential, record, and registry writes; cancellation does not interrupt that sequence. No product copy changed. The new cancellation test and S4-16 guard this behavior.

Owner's physical-device private-IPv4 HTTP/ATS behavior, public-host cleartext refusal, Local Network prompt/denial/recovery, and public-domain App Review demo hosting remain owed. See the design and ADR-0029 for their ownership and scope. No entitlement, signing, capability, adult-filtering, or native-rating change was made.
