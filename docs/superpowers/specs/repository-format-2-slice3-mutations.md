| id | description | result | killed by |
|---|---|---|---|
| C1 | Ignore automatic update switch | KILLED | `AutomaticSourceUpdateTests/testSkipsFormat1EqualVersionMissingSourceAndSwitchOff()` |
| C2 | Ignore signing key binding | KILLED | `AutomaticSourceUpdateTests/testUnboundOrMismatchedSigningKeyNeverApplies()` |
| C3 | Ignore rotation acknowledgement | KILLED | `AutomaticSourceUpdateTests/testKeyNoticePausesAutomaticButNotManualUpdates()` |
| C4 | Ignore newer bundle version gate | KILLED | `AutomaticSourceUpdateTests/testSkipsFormat1EqualVersionMissingSourceAndSwitchOff()` |
| C5 | Allow installed Sources missing from the offered bundle | KILLED | `AutomaticSourceUpdateTests/testSkipsFormat1EqualVersionMissingSourceAndSwitchOff()` |
| C6 | Skip declaration validation and update rules | KILLED | `ExtensionInstallerRollbackTests/testDeclarationRefusalKeepsEverything()` +1 more |
| C7 | Ignore held disclosures | KILLED | `AutomaticSourceUpdateConsentTests/testAcceptingShowsTheSheetAndApplies()` +4 more |
| C8 | Ignore repository operation exclusion | KILLED | `AutomaticSourceUpdateTests/testBusyAutomaticSkipsAndManualReportsBusy()` |
| D1 | Do not disclose adult reclassification | KILLED | `AutomaticSourceUpdateConsentTests/testAcceptingShowsTheSheetAndApplies()` +4 more |
| D2 | Do not disclose open origins | KILLED | `AutomaticSourceUpdateConsentTests/testEachDisclosureIsHeldAndNeverPrompts()` +1 more |
| D3 | Do not disclose Referer changes including covers | KILLED | `AutomaticSourceUpdateConsentTests/testEachDisclosureIsHeldAndNeverPrompts()` |
| D4 | Do not hold changed image-load reports | KILLED | `AutomaticSourceUpdateConsentTests/testEachDisclosureIsHeldAndNeverPrompts()` |
| V1 | Accept equal automatic bundle version | KILLED | `AutomaticSourceUpdateTests/testSkipsFormat1EqualVersionMissingSourceAndSwitchOff()` |
| T1 | Persist before preparing registry transitions | KILLED | `ExtensionInstallerRollbackTests/testRegistryRefusalSavesNothing()` |
| T2 | Skip staged record recheck after download | KILLED | `ExtensionInstallerRollbackTests/testUninstallDuringDownloadAbandonsTheUpdate()` |
| T3 | Read corrupt digest-named script | KILLED | `ExtensionInstallerRollbackTests/testDigestCheckAndMissingReplacementKeepBackup()` |
| T4 | Clean scripts after unreadable store | KILLED | `ExtensionInstallerRollbackTests/testUnreadableStoreNeverCleansUpScripts()` |
| T5 | Count cooldown only after success | KILLED | `AutomaticSourceUpdateTests/testCooldownCountsFailedAttempts()` |
| T6 | Download a held script before consent decision | KILLED | `AutomaticSourceUpdateConsentTests/testEachDisclosureIsHeldAndNeverPrompts()` +2 more |
| T7 | Prompt during automatic checks | KILLED | `AutomaticSourceUpdateConsentTests/testAcceptingShowsTheSheetAndApplies()` +2 more |
| T8 | Run repositories before notifications | KILLED | `UpdateSchedulerTests/testSignedHigherVersionAppliesThroughTheScheduler()` |
| G5 | Allow different script digest at same version | KILLED | `ExtensionInstallerRollbackTests/testSameVersionWithDifferentScriptIsRefused()` |
| I500A | Inherit removed key when adding as new | KILLED | `ExtensionInstallerRollbackTests/testAddAsNewDoesNotInheritRemovedKey()` |
| I500B | Choose removed record before active record sharing URL | KILLED | `ExtensionInstallerRollbackTests/testAlreadyAddedFindsActiveEvenWhenRemovedSharesURL()` |
| T4b | Treat missing store after quarantine as a successful load | KILLED | `ExtensionInstallerRollbackTests/testUnreadableStoreNeverCleansUpScripts()` |

25 unique mutations killed, 0 survived, 0 equivalent, 0 mutation errors.

The original 24 ran at 6ac179d. After the cleanup guard was strengthened at f71b25d, T4 was rerun and T4b was added; both were killed by the two-launch unreadable-store test. See [cleanup rerun](repository-format-2-slice3-cleanup-mutations.md). The other 23 mutations and their guarded behavior were unchanged.

An initial baseline attempt stopped with a simulator Busy/preflight launch infrastructure ERROR before any mutation executed. After booting the designated simulator, both successful runs had green baselines.

