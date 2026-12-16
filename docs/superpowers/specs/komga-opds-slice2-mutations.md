# Komga / OPDS slice 2 verification

Code tested: `0c272e0748593bfa05c9f96099ce3353c1bc176f` (the subsequent proof commit changes this report only).

- Native focused suites: 170 passed, 0 skipped, 0 failed (199 parameterized invocations).
- Additional server acceptance suites: 13 passed, 0 skipped, 0 failed.
- Final full `MangaCartaTests`: 2,150 passed, 6 skipped, 0 failed.
- Destination: iPhone 17 Pro, iOS 26.5; parallel testing enabled, local Xcode 27.2 / Swift 6.4.
- SwiftLint error output and `git diff --check`: empty.

An earlier full run failed the existing `MALHubResolutionTests.testDeadlineCutsOffSlowSearchWithoutChallenge`
wall-clock assertion at 2.01256 seconds against 2 seconds. With no code or threshold changes, the
whole 17-test suite passed (that test took 0.273 seconds), followed by the green full run above.
A first single-method retry selected zero tests and is not counted as proof.

Mutation command:

```sh
caffeinate -is python3 -I scripts/mutate.py docs/superpowers/specs/komga-opds-slice2-mutations.json \
  --keep-logs --destination "platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5" \
  --derived-data ./DerivedData --report docs/superpowers/specs/komga-opds-slice2-mutations.md
```

S2-M2 first hit a simulator launch/preflight `Busy` infrastructure error. Its one permitted
retry (`--only S2-M2`) passed the clean baseline and was KILLED by the composed privacy test.
The table below incorporates that retry; no unresolved ERROR or unexpected survivor remains.

| id | description | result | killed by |
|---|---|---|---|
| S2-ST1 | ST1 regression | KILLED | `ServerStoreTests/roundTripsAndRefusesUnknownVersion()` |
| S2-ST2 | Removal erases the retained server identity | KILLED | `ServerStoreTests/removalRetainsOnlyKnownIdentity()` |
| S2-K1 | K1 regression | KILLED | `ServerCredentialStoreTests/productionAdapterUsesDeviceOnlyAttributes()` |
| S2-K2 | K2 regression | KILLED | `ServerCredentialStoreTests/reinstallClearsAllServerSecretsBeforeMarkingInstallation()` |
| S2-T1 | T1 regression | KILLED | `ServerTransportTests/sameOriginRedirectsOnly()` |
| S2-T2 | T2 regression | KILLED | `ServerTransportTests/basicAndNoneAuth()` +1 more |
| S2-T3 | T3 regression | KILLED | `ServerTransportTests/pathAndQueryKeysSubstitutedOnlyInRequest()` |
| S2-C1 | C1 regression | KILLED | `ServerSourceTests/pageURLsSurviveAddressChange()` |
| S2-C2 | C2 regression | KILLED | `ServerSourceTests/chapterPaginationStopsAtFiftyAndReportsIncomplete()` |
| S2-C3 | C3 regression | KILLED | `ServerSourceTests/suwayomiBookDetailsSupplyStreams()` +1 more |
| S2-C4 | C4 regression | KILLED | `ServerSourceTests/allConversionPathsStampIdentityAndRedactKeys()` |
| S2-C5 | C5 regression | KILLED | `ServerSourceTests/chaptersPaginateAndNumber()` |
| S2-O1 | O1 regression | KILLED | `ServerSourceTests/noSearchDispatchesThroughExistential()` |
| S2-O2 | O2 regression | KILLED | `ServerOpenSearchTests/recordedTemplatesEncodeTerms()` |
| S2-R1 | R1 regression | KILLED | `SourceRegistryTests/serverSourcesSurviveInstalledSourceChanges()` |
| S2-R2 | R2 regression | KILLED | `SourceRegistryTests/serverSourcesSurviveInstalledSourceChanges()` |
| S2-M1 | M1 regression | SURVIVED (equivalent: With an explicit metadataEligibility closure the first listingParticipates closure is not consumed: it only supplies the queues default eligibility. Both production closures are still changed; the active metadataEligibility path is guarded by M2.) |  |
| S2-M2 | M2 regression | KILLED | `MetadataUpgradeQueueTests/testComposedServerMatchingGateFailsClosedAfterRemoval()` |
| S2-A1 | A1 regression | KILLED | `ServerSourceTests/adultSwitchFiltersDiscoveryOnly()` +1 more |
| S2-A2 | A2 regression | SURVIVED (equivalent: The owner chose OPDS-only evidence; no documented field/value mapping exists in the recorded dialects. Both forms return unknown; native-API mapping is deferred.) |  |
| S2-A3 | A3 regression | KILLED | `ServerSourceTests/allConversionPathsStampIdentityAndRedactKeys()` +1 more |
| S2-M3 | Dormant non-server metadata eligibility lost | KILLED | `SourceRegistryTests/unregisteredNonServerStillParticipatesInExternalMatching()` |
| S2-M4 | Removed server becomes metadata eligible | KILLED | `SourceRegistryTests/unregisteredKnownServerDoesNotParticipateInExternalMatching()` |

21 killed, 0 survived, 2 equivalent, 0 error (of 23).
