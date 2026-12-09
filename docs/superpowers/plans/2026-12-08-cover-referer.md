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

## Mutations (first run)
10 KILLED, 0 SURVIVED, 4 ERROR (C7, C9, C11, C14: "test runner infrastructure failure", not
results). Manifest: `docs/superpowers/specs/cover-referer-mutations.json`.

| id | result | killed by |
|---|---|---|
| C1 | KILLED | CoverRefererPolicyTests/testCoverPolicyExistsOnlyWhenSourceOptedCoversIn +3 |
| C2 | KILLED | SourceDeclarationValidatorTests/testRefererCoversOptInRequiresExplicitMinimumAndSelected17 |
| C3 | KILLED | SourceDeclarationValidatorTests/testRefererCoversMustBeBooleanAndCannotWidenOpenAssets |
| C4 | KILLED | SourceDeclarationValidatorTests/testRefererCoversOptInRequiresExplicitMinimumAndSelected17 |
| C5 | KILLED | CoverRefererPolicyTests/testCoverPolicyExistsOnlyWhenSourceOptedCoversIn +1 |
| C6 | KILLED | CoverRefererPolicyTests/testCoversFlagIsPartOfIdentityButUnoptedPolicyKeepsV1Identity |
| C7 | ERROR | infrastructure |
| C8 | KILLED | CoverRefererPolicyTests/testCoverPolicyExistsOnlyWhenSourceOptedCoversIn +1 |
| C9 | ERROR | infrastructure |
| C10 | KILLED | CoverRefererRenderTests/testRailCoversCarryRefererOnlyForOptedSource |
| C11 | ERROR | infrastructure |
| C12 | KILLED | RepositorySettingsViewModelTests/testRefererDisclosureSaysCoversAreIncludedOnlyWhenOptedIn |
| C13 | KILLED | ExtensionInstallerTests/testTogglingCoversAsksAndDeclineKeepsWholeOldBundle |
| C14 | ERROR | infrastructure |

## Left (next session, needs the build lease)
1. Copy Secrets.xcconfig, `df -h /`, rerun `python3 -I scripts/mutate.py docs/superpowers/specs/cover-referer-mutations.json --only C7,C9,C11,C14 --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' --derived-data "$PWD/.superpowers/cover/DerivedData"`
   (boot the seeded sim first if preflight fails).
2. Full `MangaCartaTests` gate + `MangaCartaUITests/RepositorySettingsUITests` and
   `ImageRefererReaderUITests` (parallel testing, own derivedData).
3. Open the PR (do NOT merge): counts, full mutation table, cover-path list above, ending
   "🤖 Generated with [Claude Code](https://claude.com/claude-code)". Get CI (Xcode 16.4) green.
4. Delete DerivedData and the Secrets copy, release the lease, worker_done.
