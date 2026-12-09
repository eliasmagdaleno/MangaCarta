# Cover Referer opt-in — checkpoint (2026-12-08)

Owner approval 2026-12-08 ("merge 476, option b, mixed, yes build it"); MangaGoku cover gate passed
(`3da9688` on `eliasmagdaleno/mangabox-recon`). Decision: ADR-0003 Amendment 16; wire: Host API
design Amendment 10.

## Done
- Production + tests committed (`b0dbeae`): `imageReferer.covers` (Host API 1.7, explicit minimum),
  `PageImagePolicy.coverPolicy`, `MangaSource.coverImagePolicy`, `SourceRegistry.coverImagePolicy(for:)`
  (exact id, no active fallback), covers flag in cache identity (unopted keeps v1), disclosure says
  "pages and covers". Installer needed no change: policy equality already includes the flag.
- Focused native gate: 180 passed, 0 failed (8 suites incl. new `CoverRefererPolicyTests`,
  `CoverRefererRenderTests`).
- Amendments and CLAUDE.md state line written.

## Cover load paths routed (Source Listings)
MangaCoverCard (via MangaRail, PagedMangaGrid [browse/search], CategoryGridView, RecommendationRail,
BookmarksView [library]); MangaDetailView hero; HistoryView; WorkUpdateRow; UpdatesView group header;
AddSourceSheet rows; MALHubPreviewView chooser rows; LibraryMigrateSheet rows. Deliberately unchanged:
MAL candidate covers (MALHubCandidateRail card + preview hero: MAL images, no Source) and the MAL
account avatar. No widgets or notification attachments exist. Only MangaRail and MangaCoverCard are
covered by a rendered test; the other call-site lines are covered by review only.

## Mutations
First run: 10 KILLED, 0 SURVIVED, 4 ERROR (C7, C9, C11, C14: "test runner infrastructure failure", not
results). Manifest: `docs/superpowers/specs/cover-referer-mutations.json`.

Rerun 2026-12-08 (`--only C7,C9,C11,C14 --keep-logs`, after `simctl boot` of the seeded
iPhone 17 Pro iOS 26.5 device): baseline green, 4 KILLED, 0 SURVIVED, 0 ERROR. Every kill is a
named XCTest assertion failure in the kept logs, not a crash. **Final: 14 KILLED, 0 SURVIVED, 0 ERROR.**
"ERROR → KILLED" below keeps the first run's infrastructure ERROR in the history.

| id | result | killed by |
|---|---|---|
| C1 | KILLED | CoverRefererPolicyTests/testCoverPolicyExistsOnlyWhenSourceOptedCoversIn +3 |
| C2 | KILLED | SourceDeclarationValidatorTests/testRefererCoversOptInRequiresExplicitMinimumAndSelected17 |
| C3 | KILLED | SourceDeclarationValidatorTests/testRefererCoversMustBeBooleanAndCannotWidenOpenAssets |
| C4 | KILLED | SourceDeclarationValidatorTests/testRefererCoversOptInRequiresExplicitMinimumAndSelected17 |
| C5 | KILLED | CoverRefererPolicyTests/testCoverPolicyExistsOnlyWhenSourceOptedCoversIn +1 |
| C6 | KILLED | CoverRefererPolicyTests/testCoversFlagIsPartOfIdentityButUnoptedPolicyKeepsV1Identity |
| C7 | ERROR → KILLED | CoverRefererPolicyTests/testCoversFlagIsPartOfIdentityButUnoptedPolicyKeepsV1Identity |
| C8 | KILLED | CoverRefererPolicyTests/testCoverPolicyExistsOnlyWhenSourceOptedCoversIn +1 |
| C9 | ERROR → KILLED | CoverRefererPolicyTests/testRegistryResolvesCoverPolicyByExactSourceIdNeverActiveFallback +1 (CoverRefererRenderTests/testRailCoversCarryRefererOnlyForOptedSource) |
| C10 | KILLED | CoverRefererRenderTests/testRailCoversCarryRefererOnlyForOptedSource |
| C11 | ERROR → KILLED | CoverRefererRenderTests/testRailCoversCarryRefererOnlyForOptedSource |
| C12 | KILLED | RepositorySettingsViewModelTests/testRefererDisclosureSaysCoversAreIncludedOnlyWhenOptedIn |
| C13 | KILLED | ExtensionInstallerTests/testTogglingCoversAsksAndDeclineKeepsWholeOldBundle |
| C14 | ERROR → KILLED | ExtensionInstallerTests/testCoverOptInInstallAsksBeforePersistenceAndDisclosesCovers |

## Final local gates (2026-12-08, iPhone 17 Pro iOS 26.5, parallel testing)
- `MangaCartaTests`: 1999 tests, 1993 passed, 0 failed, 6 skipped.
- The 13 hermetic UI suites from `ci.yml`: 82 tests, 81 passed, 1 failed. The failure is
  `RepositorySettingsUITests/testLongCombinedRefererDisclosureAtAX5CanBeReadDeclinedAndAccepted`, and XCTest raised it
  inside `performAccessibilityAudit` ("Failed to get screenshot … Rendering screen failed"). It is not
  one of the test's assertions. #476 recorded the same failure on parallel simulator clones before this
  branch existed. The class rerun alone still ran on "Clone 1" and failed the same way, 6/7.
  This branch does not change that screen for an unopted Source, and CI runs UI classes serially.

## Left
1. Open the PR (do NOT merge) and get CI (Xcode 16.4) green on the final head.
2. Delete DerivedData and the Secrets copy, release the lease, worker_done.
