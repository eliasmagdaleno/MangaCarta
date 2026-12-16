# Komga / OPDS slices 4–5 Implementation Plan

**Goal:** Add, test, edit and remove the reader's servers in Settings and prove the complete reading flow hermetically.

**Architecture:** One composition-owned `ServerSettingsViewModel` shares its store and credentials with image authorization and a `ServerSourceRegistrar`. Registration restores non-secret discovered capabilities without a launch-time network probe. The add sheet probes through an injected transport factory; credentials remain in memory until explicit save, then move to Keychain.

**Tech stack:** SwiftUI, Foundation, Security, Swift Testing and XCTest UI automation; iOS 17.5 and Swift 6.0 compatibility.

**Spec:** [Komga / OPDS design](../specs/2026-11-09-komga-opds-source-design.md), §§3.3–3.7, 5–7, AC 13/17/18; ADR-0029 and its amendments; slice 2 and slice 3 plans.

## Constraints and provisional owner choices

- No adult classification/filtering change, native ratings, REST progress, entitlement or signing change.
- Source id plus exact scheme/host/effective port remains the image authorization boundary. No secret in persistence, cache identity, reports or diagnostics.
- All native commands await the coordinator's lease. Tests are written first; native red/green runs are deferred until that lease by the dispatch's explicit instruction.
- Five choices await the owner, provisionally authorized by coordinator message `msg_9eaa6e05662d`: scheme-less LAN addresses use HTTP and other addresses HTTPS; successful Test and save saves and dismisses with feed-title default; native Form with Add/Edit server, Cancel, visible Edit/Remove; offline state Can't reach, successful state Reachable, unauthorized Sign in again; hide search without OpenSearch (also ADR-0029 A1).
- Condition `msg_ad6a4b275659`: show the full resolved address including scheme before saving, never silently downgrade HTTPS. Keep copy centralized and normalization separately tested.

## Files and interfaces

| File | Responsibility |
|---|---|
| `Models/ServerSettingsViewModel.swift` | Published records, draft fields, inline result/error, save-anyway eligibility, test/save/edit/remove and exact design copy |
| `Models/ServerAddress.swift` | Normalization, deterministic probe candidates, key extraction and redacted address |
| `Services/ServerStore.swift` | Optional non-secret catalog capabilities on a record; redacted descriptions |
| `Models/ServerCatalog.swift`, `ServerOpenSearch.swift` | Codable capability snapshot, key-free persisted links/templates |
| `Services/ServerConnectionState.swift` | Observable row state, shared feed/image sign-in callback |
| `Services/ServerSourceRegistrar.swift` | Existing registrar reused; no Library/History deletion |
| `Services/AppComposition.swift`, `MangaCartaApp.swift` | Shared graph construction, restore task and environment injection |
| `Views/Components/ServerSettingsSection.swift` | Branded Settings section, native add/edit Form, visible and swipe remove, announcement and recovery |
| `Views/SearchView.swift`, `Models/SearchViewModel.swift` | Hide unavailable search and prevent a hidden control from dispatching it |
| `Services/ServerSourceUITestFixture.swift` | DEBUG path-to-XML transport and image stub injected into the real graph |
| `MangaCartaTests/ServerSettingsViewModelTests.swift` | Draft lifecycle, normalization/probe order, errors, persistence and registration proof |
| `MangaCartaUITests/ServerSourceUITests.swift` | AC 18 with screenshots; fixture supplied by test, no socket |
| `.github/workflows/ci.yml` | Add suite exactly once to shard 2 |
| `docs/superpowers/specs/komga-opds-slice4-mutations.json` | Exact mutations naming declared Swift suite types |

## Review focus

1. A failed probe must not save credentials or configuration; Save anyway must require that same unchanged draft to have failed.
2. Kavita keys in the address and discovered search/latest URLs must become `{key}` before persistence; errors never interpolate an underlying URL.
3. Editing retains identity, and removal leaves Listings, Library and History unavailable after extension synchronization and relaunch.
4. A saved offline server restores without a permission-triggering launch probe; corrupt server storage cannot break the other graph segments.
5. Async probe completion must not save a changed/cancelled draft or dismiss a different sheet.

## Tasks

### 1. Add-flow and lifecycle tests first

- [ ] Add `ServerSettingsViewModelTests`, register via xcp, covering `normalizesAddressesAndProbeCandidates`, `refusesCleartextToPublicHost`, `probeOrderAndErrorMessages`, `failedProbeRequiresExplicitUnchangedSaveAnyway`, `editPreservesIdentityAndRemoveKeepsReadingData`, `kavitaSecretsNeverPersist`, `restoreDoesNotProbeAndCorruptStoreIsIsolated`, and cancellation/stale-draft protection.
- [ ] Implement `ServerAddress.normalized(_:)`, `candidates(_:)`, and key-free record creation; implement model `load()`, `beginAdd()`, `beginEdit(_:)`, `testAndSave()`, `saveAnyway()`, `remove(_:)`, `cancel()`.
- [ ] Shared state accepts successes and sign-in failures from both feed and image transports; restored rows remain conservative until a successful request.

### 2. Production graph and Settings

- [ ] Build the model/store/credential/state/registrar together in AppComposition; use the same store and credential actor for image authorization. Registrar makes immutable Sources from persisted capabilities without networking; root capabilities are probed only in the explicit add/edit flow.
- [ ] Add Settings section above repositories with exact design header, warning, errors, local-network hint and removal confirmation. Use semantic type, Form reflow, accessible word states and native controls. Show the resolved URL before Test and save; clear plaintext draft secrets on dismissal.
- [ ] Consume supportsSearch in search presentation and dispatch, keeping unsupported sources selectable for browsing. Source stamp already uses registry name and normal-case accessibility; verify that behavior through the fixture.

### 3. Hermetic reading proof

- [ ] DEBUG `-uitest-server-fixture komga` reads JSON path → body from `MANGACARTA_UI_SERVER_FIXTURE_BASE64`; UI runner inputs use `TEST_RUNNER_` prefix. Isolated stores, credentials and image fetcher; no bundled release fixtures or listener.
- [ ] `ServerSourceUITests.testAddBrowseReadRemove` adds through production Settings, selects Home Source, saves/opens series, reads to end, removes, then proves Library preservation/unavailability. Attach screenshots at each stage and add suite to CI shard 2.

### 4. Verification and delivery

- [ ] Before lease: Swift parse/static checks, SwiftLint error output empty, xcp registration, manifest `--check`, commit and push.
- [ ] Ask coordinator for lease and end turn. After grant copy ignored Secrets.xcconfig, boot specified simulator, check disk before each run (stop below 6 GiB), use `.derivedData`, exact iPhone 17 Pro OS 26.5 destination and parallel testing.
- [ ] Run focused unit suites (nonzero), new UI suite, RepositorySettings UI suite, full MangaCartaTests, then `python3 -I scripts/mutate.py ... --keep-logs --report ...`.
- [ ] Mutation list: probe order/stop, public HTTP rejection, failed-probe save gate, unchanged-draft gate, key redaction, identity preservation, removal unregister, launch snapshot, search capability. No ERROR counts as KILLED.
- [ ] Inspect project churn before staging, commit/push with required co-author, draft PR with counts/table/deviations/Awaiting owner/device checks, delete own derived data and release lease. No merge or auto-merge.

## Definition of done

AC 13 unit half, 17 and 18 pass with actual nonzero counts; focused regressions and full units pass; mutation report records every outcome and SwiftLint reports no errors. PR remains draft and lists provisional UX decisions and the owner's physical-device ATS/local-network checks. No claim of device proof from a simulator.
