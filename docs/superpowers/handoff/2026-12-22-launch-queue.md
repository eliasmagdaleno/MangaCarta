# Handoff: widgets done, launch work started (2026-12-22)

This is the one live handoff. It supersedes `archive/2026-12-21-widgets-and-komga-ratings.md`. State, Next, Owner steps and Standing instructions were
rewritten on 2026-12-22; everything else is carried over and was not rechecked. Recheck GitHub, Orca, power and disk before acting.
Local notes (git-ignored, main checkout): the last START HERE in `.remember/main-session-2026-12-15.md`.

**How to read this:** everything down to "Reference" is current state and open work. "Reference" is lessons and operating notes, for looking things up.

## State

The goal is the first App Store release. Merged since the last handoff:

- **#538** (widgets slice 2): the app publishes the snapshot the widgets read.
- **#541** (testing pace): the rule is in `CLAUDE.md`, "Testing pace until launch".
- **#540** (widgets slice 3): merged as 05bb8ab7. CI on `main` was green, UI suites included (run 51166809321). Installed on the owner's phone.
- **#542** (de1bd4dc) large text in repository settings and the empty Home. **#543** (6395e311) App Attest, app side; **#549** (af249b37) its entitlement.
- **#546** (ebab7c39) App Store submission copy. **#547** (4574ff78) README and PRODUCT.
- **#550** (455faca4) privacy manifest reasons and the Public Suffix List notice. **#551** (295d1793) the two site logos are gone; letters replace them.

- **#544** (6f58af2e) keeps the focused Updates title clear of the navigation bar, and keeps the reader's place after Back. All three UI groups passed.
- **#552** (73bc050a) the App Attest capture from the owner's iPhone, and a fix to the test that makes it. **#554** the manual pass checklist for a real iPhone and iPad.
- **#545** (10b30fb0) privacy policy, now **published**: it names the EU, the restore history (up to 30 days) and the rights of readers in Europe.

The Apple Developer Program membership is **active** (2026-12-22), on the same team id the project already used. So App Attest, TestFlight and
CloudKit are no longer blocked by enrollment.

- **#553** (4b0c4e72) ignores `.wrangler/`. **#555** (2a25253c) and **#556** (a447c815): the delete dialog and the submission copy match the published
  policy (30 days of restore history).
- **iPad fixes:** **#557** (65bf92a9) reader and import banner, **#558** (e448432f) Settings, **#559** (8ebb66c8) cover grid.
- **#561** (574e67c2) lets the source letter and the unread badge follow the text size. #559 had capped both, which failed three accessibility audits.
- **#560** (6e07edab) adds the "Report a problem" email link and the notice before every Source install (ADR-0003 Amendment 18).

Not merged:

- No PR, on a local branch in `~/orca/workspaces/Manga-Reader/`: `store-art-1222` (original sample comics for the screenshots, committed at c49fe443;
  not pushed here, but every file is backed up in the private repository `eliasmagdaleno/etoki-sample-comics`). The other three branches once
  listed here were deleted on 2026-12-31: the report design (#560) and the [export answers](../../app-store/export-compliance.md) are on `main`, and the iPad pass had checked nothing.
- **Not fixed on `main`:** tapping a `.cbz` in Files can unzip it when another comic app has claimed the type (device check 1 below).

## Version 1 list: three questions decided by the owner on 2026-12-22

**In, and already built:** importing CBZ, ZIP, CBR, RAR, image EPUB and PDF, plus a watched folder; Library, History, collections and Updates;
the reader in three modes, remembered per title; read marks and unread counts; new-chapter checks in the background, with notifications;
Home Screen widgets; the reader's own OPDS servers; repositories and installed Sources with signed updates and the age gate; optional
MyAnimeList sync; For You and More Like This; light and dark.

**In, decided by the owner on 2026-12-22:** usage analytics, only with the reader's consent
([analytics design, Amendment 7](../specs/2026-11-09-analytics-design.md)). The app side is built; the steps left are under "Analytics: what is left".

**Added by the owner on 2026-12-31, in this order, before the freeze:**

1. **iPhone Duo layout:** two pages on the fold, a page clear of the camera, a centred vertical strip, and the reader's place kept when the phone opens or closes.
   Done: #620 (02b58983). Not checked: two apps side by side, and a real phone.
2. **Closed-book view:** closing the phone while reading shows the cover, title and page on the outer screen; a tap continues. Switched in the reader's menu, off at first.
   Done: #621 (6adcd254). Not checked on a real phone, including that it sleeps.
3. **Background downloads** with progress in the Dynamic Island (`BGContinuedProcessingTask`, iOS 26 and later; older iOS keeps today's behaviour).
   Built on `feat/background-downloads` (ADR-0034, Amendment 1). The simulator cannot run it, so it needs a real iPhone.

**Must be finished first:** the privacy policy; the submission copy; sample file, art and
screenshots; one full UI run; one manual pass on a phone and an iPad.

**Later, not in version 1:** cross-device sync, Komga API key and two-way progress, per-Source refresh times, image transforms.

**Decided by the owner on 2026-12-22** (details in the [submission copy](../../app-store/submission-copy.md)):

1. **Plug-ins are in version 1.** The owner decided on 2026-12-22 that version 1 gets a "Report a problem" email
   link and a one-sentence notice with a confirm button on every Source install. Built and merged in #560. Still to check on a real phone: the email draft, because a simulator has no mail account.
2. **iPhone and iPad.** An iPad layout pass, its fixes and iPad screenshots are version 1 items.
3. **France is left out of version 1** for now; see [export compliance](../../app-store/export-compliance.md).

**Cloudflare logging:** the owner confirmed on 2026-12-22 that Workers Logs, Traces and Preview URLs are off and that there are no Logpush jobs.

## Analytics: what is left

Done on 2026-12-22, with the owner's OK: the EU database and the Worker (`mangacarta-analytics`) are live and passed the smoke test. On the owner's
iPhone, a signed build got its key confirmed by Apple and sent events that arrived with `attested=1`. Turning analytics off removed every row.
`ANALYTICS_HOST` is in `Secrets.xcconfig` on the owner's Mac. The database id is not committed: `wrangler.toml` keeps its placeholder, so a new deploy
must fill in the id first (`wrangler d1 list` shows it).

Every step marked **owner** needs the owner's OK by name, even where an agent can type the commands.

1. Done: #552 is merged.
2. Done: #553 is merged. Running wrangler leaves a `.wrangler/` cache folder that holds the account's name, so it stays ignored.
3. Done: the owner confirmed that logging is off (above). The policy's "Your IP address is not stored" depends on it staying off.
4. Done: the policy (#545) is merged and published.
5. **Owner:** enter the privacy answers in App Store Connect (submission copy, section 5).
6. In the archive that will be uploaded, check that `AnalyticsHost` in the app's `Info.plist` holds the real host.

## UI overhaul: before the freeze (owner, 2026-12-22)

The owner plans a large UI overhaul and polish session, and it is **part of version 1**. It starts only once all feature work is done, because features may still
change a lot. Order: features, UI overhaul, freeze, screenshots and iPad pass, full UI run, manual pass, submit. The UI is not final, and the ink-and-paper look itself may
change; that is undecided, so ask before building on it. Until it is done, hold the App Store screenshots, the rest of the iPad pass, the feature
freeze and the final manual pass: they would have to be done twice. The sample comics were drawn to match the current look, so compare them
with the final one before taking screenshots.

## Next

1. **Finish the version 1 items above** (the email draft check on a phone, iPad, encryption form), do the UI overhaul, then freeze features, run the full UI suites once, do one manual pass, fix, and submit.
2. **Full CI run on `main`: passed.** Run 51219173660 on 6e07edab, with the unit tests and all three UI groups green, covers the iPad fixes, #560 and #561. The run before it, 51197012501 on 65bf92a9, failed on three accessibility audits; #561 fixed them.
   A merge to `main` can cancel a run in progress there, so merge nothing while one is going.
3. **Finish the iPad pass.** Done on a 13-inch simulator: empty Home, Library, title page, paged reader, Settings, History; portrait, landscape, a narrow window. Not
   checked: iPad mini, dark mode, Home with a Source, Search, Updates, the vertical reader, sheets, server setup, two apps side by side, keyboard and pointer.
   Then the iPhone and iPad App Store screenshots, from the sample comics in `store-art-1222`, backed up in the private repository `eliasmagdaleno/etoki-sample-comics`.
4. **Engines repository half of format 2** (plan section 8). The release workflow was rebuilt on that repository's current `main` and dry-run locally with a
   throwaway key; nothing is pushed. Bundle and report: `.remember/research/format2-engines/release-workflow-2026-12-22.md`. It replaces the held-back half of
   the old local branch `tooling/format-2`, whose site files would have been unreadable to Pages. `.nojekyll` is no longer needed. Next are the owner's OK to
   push, the owner's section 8.4 steps, and a trial on a test repository (8.5). The live index is still format 1.
5. **Cross-device sync** (ADR-0028): possible now. Suggested for after launch; the owner hasn't decided. It must carry `removedListings` and
   `handLinkedListings`. **Komga's optional slice 6** (API key, chapter numbers, two-way progress) comes after v1 has been used on a real server.
6. **Small fixes, not started:** `AppComposition.swift` was seen to warn (main-actor `EntityResolutionStore.shared` as an `EnvironmentKey` default). Check
   CI's Swift 6.0 if fixing it.
7. **Per-Source refresh cadence:** blocked on measured device data. Don't guess.

## Published engines

Thunderscans (`mangathemesia`) is version 2 since 2026-12-21, engines `main` `93ce94a`. Owner-approved rule: Hentai and Pornographic rate as pornographic;
Adult, Erotica, Smut and Manhwa Hot as erotica; Ecchi and Mature as suggestive; any other tag as safe; no tags as unrated. Titles tagged Lolicon or
Shotacon are refused for details and chapters, whatever the adult switch says. Browse cards carry no tags, so such a card can still appear in a list; the site had
no titles with those tags on 2026-12-21. The other engines don't have that refusal: whether they should is the owner's call.

**When publishing an engine:** released bundles never change, so a fix is a new version with its own `bundles/<id>/<version>/` copy as well as the old path.

## Open issues

- **#519:** a UI test taps a Library title or cover and the detail page never opens. Three CI failures on 2026-12-16, **cause unknown, not reproduced**: 0 of
  303 local first taps, 0 of 330 on the real CI runner, 0 of 272 runs of the real suites on CI. Not tried: the full shard in its real order. The next
  natural failure's artifact holds the result bundle and `navigation.log`: read whether the push never started, or opened and popped, before changing
  anything. No tap retry, no longer timeout.
- **#514:** done by #532, still open on GitHub. Closing it needs the owner's OK.
- **#516:** only item 3 is left, a device check (below).
- **#442:** stays open. #475's rule prevents the flaky combination but doesn't prove that its cause is gone.
- **#90:** the manual VoiceOver pass (below).

## Owner's device checks

The older list is under "Testing and owner checks".

- **Widgets:** checked on the simulator Home Screen in light, dark and tinted, with taps from a closed and a running app. Not checked: StandBy, which needs a
  real phone. Screenshots show real titles and covers and this repository is public, so ask before posting any.
- **With "Show adult content" off,** every title from a Source that declares adult titles shows in a widget as "A followed title", with no name or cover. That
  is the approved rule (design section 6, same as notifications), but a MangaDex reader sees almost nothing else. Whether to change it is the owner's call.
- **Trust sheet (#528, merged without these):** VoiceOver order, where focus goes after it closes, swipe to dismiss. Problems go in a follow-up.
- **Watched folders (#526):** iCloud files still waiting to download, access after a reboot, an offline third-party provider, real EPUBs, VoiceOver, and an
  old-style `.name.icloud` placeholder under `/private` (#516 item 3).
- **Also deferred:** live reads on installed Sources (Cubari, MangaKatana, MangaGoku, Thunderscans), Referer reading, Komga over the local network (ATS), MAL
  sign-in after the rename, and CBR on a device.

## Owner steps

- Change the app's name to Etoki in the MyAnimeList account settings (name only: keep the client ID and redirect address), and use it in the icon brief.
- **App Review demo server:** decided (ADR-0029 Amendment 1); hosting and cost are open. Ask before anything is set up or paid for.

## Still the owner's call

- Image transforms (#445 question 3: the research says no); making **Worker tests** a required check (today: Build & unit tests, SwiftLint, Hermetic UI
  tests); a plain Pages theme (the current one loads `anchor.min.js` from cdnjs).
- **#477's named gaps** (the owner declined installing a RAR creator): no real-archive fixture for image CBRs, solid archives or link entries. Worst-case
  decoder memory is documented but not proved by a test.
- **Cleanup, only with an OK:**
  - Merged worktrees under `.claude/worktrees/`: `etoki-plan`, `handoff-1215-late`, `installed-source-display-fixes-5c4d5f`, `source-reading-mode-hint`,
    `project-skills`. Check first: `handoff-away` (one unmerged commit) and `local-matching-slice6-29b743` (three docs commits with no PR of their own).
  - About 120 remote-tracking branches, for example the merged `docs/handoff-migrate-slice3`.
  - Simulators `LANG`, `LM6` and `MTS iPhone 17 Pro`. While they exist, name-based destinations can be ambiguous.
  - Archiving a retired session deletes its worktree.
- **Keep** (owner, 2026-12-16): Orca worktrees `image-followup`, `lm6-turn1` and `mangabox-recon`; they hold unmerged commits. The last has the MangaBox,
  MangaKakalot and MangaGoku research. Leave `.worktrees/device-build` alone too (device check 1 below).
- `/tmp/sources-*` are clones and worktrees of the engines repository from this session; `/tmp` can be wiped, and everything needed is in the backups above.
- `stash@{0}` and `stash@{1}` are old Xcode churn and safe to drop. If `Etoki/Info.plist` ever shows an uncommitted rewrite that drops
  `LSSupportsOpeningDocumentsInPlace` (#294), never commit it.

## Standing owner instructions

- **Features first, testing last** (2026-11-09). Don't start the deferred checks unprompted.
- **Context:** keep a session under 250k tokens; start the handoff around 225k.
- **Speed to launch** (2026-12-22): one review round per change; don't wait for `main`'s CI between merges; one full manual pass at the end. Checks per change
  are in `CLAUDE.md`. There is no attorney step.
- **Registering anything in the Apple developer account** (ids, capabilities, devices) needs the owner's OK each time.
- **Builds may run on battery** (2026-12-14). Pause under 20% battery and under 6 GiB free; stop under 4 GiB. At most two `xcodebuild` at once (2026-12-22). Workers delete
  only their own build output.
- **The Referer contract goes no wider than ADR-0003 Amendments 15 and 16.** If a Source needs more, stop and ask.
- **Ask first** for: merging any app PR, by name; publishing any engine, given its path and hash; content ratings; product or UX choices the design docs
  don't settle; anything that needs the paid membership; deleting simulators, worktrees, sessions or remote branches.
- **Merging:** `--squash --match-head-commit`, after checking that every check really ran and is green. On a docs-only PR the UI test matrix shows as skipped,
  as expected. Check `state == MERGED` before deleting a branch.
- **Engines** are pushed fast-forward only, with that repository's own SSH alias and commit identity (local memory `proxy-link-engines-repo`). Then verify the live index and script hashes.

## Orca

- Mail terminal `term_dbe18467-9e2c-480a-984a-8022daf77ede` ("Main mail"), run `run_8a54d286f1c2`. After an Orca restart, create a terminal and run
  `orca orchestration run-use --id <run> --from <terminal>`.
- Use Codex `gpt-6.1-sol` at medium effort for implementation: `gpt-6-luna` quit five times on format 2 slice 4 and again on 2026-12-22; `gpt-6.2-sol` exists now and was used that day. Split a large slice into parts, one worker at
  a time. Orca's automatic "decide it yourself" fallback is not owner approval.
- Wait for mail with `check --peek --wait --types worker_done,question,escalation --terminal … --run … --json | grep -v _keepalive`. It returns an empty list
  after about two minutes, so loop it, then consume with a plain `check`.
- To watch CI, poll `gh run view` until `completed`; `gh run watch` quit early twice.

## Known test noise

- `UpdatesUITests.testDeliveredNotificationMarkReadAction` passes on the seeded simulator again (2026-12-22, one run on `main`). It had failed at line 176, which
  looks for one Home Screen icon named "Etoki": two Etoki widgets on that Home Screen matched the same name. They were removed before the passing run. Don't
  leave Etoki widgets on the seeded simulator.
- `RepositorySettingsUITests.testLongCombinedRefererDisclosureAtAX5…` fails locally on `main` too ("Failed to create screenshot").
- Seen once each on 2026-12-16, green on rerun or elsewhere: `LibraryMigrateUITests.testCancelDuringSearchChangesNothing`,
  `MALHubUITests.testUnavailableCardIsLabeledWithoutSources`, `AccessibilityAuditUITests.testCoreScreensPassTheAccessibilityAudit` (reader slow to open).
- `LocalPDFReaderUITests.testPagedZoomKeepsThePageAndTurns` failed once on CI.
- `Timed out waiting for AX loaded notification` fails a UI run before any test executes, so it proves nothing either way.
- The Hermetic UI job can wait in GitHub's queue for an hour or more when several PRs run at once.

## Known and accepted

- A notification tap while Updates is open from the Library chip pushes a second Updates on top.
- An unreadable or future-version `local-matches.json` reads as empty and is overwritten on the next save.
- Unmatch: a ready progress row that was merged with the other Work's own row stays queued.
- A notification whose Source needs a Cloudflare challenge, or is slow, does nothing on Mark Read, by design.
- `TitleSourcesUITests` taps rows by title text. The hub fetches MAL alternative titles even with no Source installed.
- A Work merged into one that already has a MAL id, by a path other than `MetadataUpgradeQueue`, fires no `workMetadataChanged`. File it only with evidence.
- `WorkStore.link`'s removed-Listing guard can't be reached today. If a new caller appears, add a test through it.
- MAL-hub adult filtering option A (a per-card `nsfw` fetch) is a recorded follow-up in the design.
- LilyManga uses plain HTTP requests only. If Cloudflare starts challenging it, readers get a failed request, not the challenge sheet.

## Testing and owner checks — deferred to the end

**The owner's instruction (2026-11-09): features first; all of this waits until the feature queue
is done.** Don't start any of it unprompted. Nothing here is lost by waiting.



0. **App Attest on a device** (membership active since 2026-12-22) (App Attest design Amendment 2): enable the App Attest
   capability for `Elias-Magdaleno.Manga-Reader`, add `com.apple.developer.devicecheck.appattest-environment` and
   `CODE_SIGN_ENTITLEMENTS` back, run `AppAttestCaptureTests` on the iPhone once, and check the Worker accepts that
   attestation. Until then, the app's real attestation and the Worker accepting one from this App ID are unproven.

1. **#294's device checks — partly run 2026-10-08, and they found a bug.** On the owner's
   iPhone 16 Pro, tapping a `.cbz` in Files **unzips it into a folder** instead of opening
   MangaCarta, though Files lists MangaCarta as "Default" and "Always Open With". Cause: **Aidoku**
   (installed on that phone) *exports* `vnd.comicbook-zip` ("Comic Book Zip Archive") for `.cbz`,
   which beats MangaCarta's *imported* `com.mangacarta.cbz`; Aidoku claims it only at `Default`
   with no in-place support, so nothing qualifies to open it and Files expands it. Get Info's
   "Kind" on the phone confirmed the type. **The fix is uncommitted** in the worktree
   `.worktrees/device-build`, branch `fix/cbz-claim-shared-uti`: one line in `Info.plist` adding
   `vnd.comicbook-zip` to the `Owner` document type's `LSItemContentTypes`. It is built and
   installed on the phone but **not yet retried**. To finish: retry the tap (restart the phone if
   it still unzips), and if it opens MangaCarta, commit, PR, and carry on with the rest of the
   check. The test file is `Device Check 01.cbz` at the top of the owner's iCloud Drive (4 pages,
   ComicInfo series "Device Check"); delete the extracted "Device Check" folder beside it first.
   Other `.cbz` claimants on that phone: Panels, Paperback, an Unzip app, VLC — check what each
   declares if the fix doesn't hold. Still to check after that: an iCloud `.cbz` not yet
   downloaded imports with title and cover and stays in iCloud Drive; Open With lists MangaCarta.
2. **VoiceOver device pass (#90).** `scripts/voiceover-pass.sh` walks the 8 checklist sections and
   writes `docs/accessibility/voiceover-results-<date>.md`. Close #90 when every row has a verdict.
   **Add one check (from #396):** on a title with More Like This, select "Similar", then swipe through the cards
   with VoiceOver to the last one. After a segment switch, XCUITest cannot scroll an off-screen rail card into view
   (bisected: the pane switch alone causes it; fixture, picker, page height and a full-width frame ruled out), so
   the UI tests swipe the rail. A finger scroll works. VoiceOver drives the same scroll-to-visible, so this is where
   a real user problem would show. If VoiceOver can't reach the later cards, file it against the detail view.
3. **#361 on a fresh install:** install the app on a simulator that has never granted it
   notifications, save one title, and confirm the explainer and then the system prompt appear.
4. **Eyeball #302's MAL avatar** in Settings; it was not confirmed during the MAL check.
5. **App icon:** the final icon is in (2026-12-31, `docs/design/etoki/`). Look at it on a real iPhone in the
   light, dark and tinted Home Screen styles.
6. **A real image-load report reaching MangaDex**: blocked on MangaDex. Recheck the endpoint with
   `curl -s -o /dev/null -w "%{http_code}\n" -X POST -H "Content-Type: application/json" --data '{}' https://api.mangadex.network/report`.
   While it returns 522 there's nothing to test. Once it doesn't, read a chapter on the seeded
   simulator (already on v3) and confirm no `Image-load report dropped` lines appear in
   `log stream --level debug --predicate 'process == "Etoki" AND category == "ImageLoadReporter"'`.
   Success is silent, so also check that the endpoint answers a POST with 2xx.
7. **App Store prep** (`docs/app-store/submission-copy.md`): not until the owner says so.
   - the owner's sample and screenshot art, a sample URL or attachment, and contact placeholders;
     recheck every claim against the build that ships, §5 included;
   - accept or drop the three candidate bullets #325 lists (per-title direction, ComicInfo +
     series, Open in);
   - decide whether third-party site logos belong in a no-content build (`SourceLogo-mangadex` and
     `SourceLogo-weebcentral` match only legacy ids, not installed Sources' qualified ids).
8. **Notification action from a cold launch (manual).** A UI test can't reach this (Amendment 1 item 6). On the
   seeded simulator with notification permission granted: push an `.apns` file with `"Simulator Target Bundle":
   "Elias-Magdaleno.Manga-Reader"`, an `aps.alert`, `"aps": {"category": "library-update-actions"}`, a top-level
   `"workId"` from `works.json` for a saved title with new chapters, and `"discoveredOrdinals": ["<n>"]`;
   `simctl terminate` the app, then `xcrun simctl push <udid> Elias-Magdaleno.Manga-Reader <file>`. Long-press the
   banner, tap "Mark Read", and confirm (after opening the app) that chapter n is read and the others are still new.
   Repeat with "Mute" and check the row says "Muted".
9. **Vector PDF slice 5 (after the flip in slice 4):** on the iPhone 17 Pro simulator, check Files open-in-place
   and Share-to-app imports of a PDF, a duplicate import, delete, low-memory tile redraw, a rotated page, and R→L
   (design §"Implementation slices" 5).
10. **Bare 429s (optional):** a 429 with no retry header does not pause (Amendment 8, on purpose).
   Revisit only with evidence of a Source that sends bare 429s.

## Seeded simulator: changed 2026-10-07 and 2026-10-08 (carried from the previous handoff)

- Backup before the 2026-10-07 changes: `~/Manga-Reader-sim-backup-2026-10-07-pre-notif`
  (Application Support + Preferences). No new backup was taken on 2026-10-08.
- **The installed build is `main` at `67b4015`** (#364), from the serial live MAL run on
  2026-10-08. That run reinstalled the app with data kept.
- **Signed into MAL as Proxylink** (user 10146880), sync on. The "iPhone 16 Pro (CI repro)"
  simulator is signed in too.
- Horimiya ch. 124 is **read** in history again (re-read by the 2026-10-08 live run). Mark it
  unread before the next live run.
- Notification permission is **granted**. `settings.declaredAgeOver18` is **true**.
  `settings.showAdultSources` is still false.
- The MangaDex Source is on **bundle v3** (declares image-load reports). WeebCentral is unchanged.
- History gained Dorohedoro ch. 2, read to page 4 of 26.
- The leftover `Luna-*` worker simulators were gone by 2026-11-19, but `PDF2 iPhone 17 Pro` and
  `AN2 iPhone 17 Pro` are still iPhone 17 Pros, so **name-based destinations are ambiguous**. Target the
  seeded simulator by id.

## Watch list

- `AccessibilityAuditUITests.testUpdatesScreenPassesTheAccessibilityAudit` failed once on CI (#438, 2026-11-27,
  `[updates-scrolled] Potentially inaccessible text: no element`, `AccessibilityAuditUITests.swift:140`) on a PR touching
  no UI; a rerun passed. It reads as the audit sampling mid-scroll. If it recurs, pull the `a11y-updates-scrolled`
  attachment and find the element, or settle the scroll before auditing.
- `LibraryMigrateUITests.testCancelDuringSearchChangesNothing` failed once on CI (#437, 2026-11-27, "Failed to not
  hittable: Button … 'Find titles on Source B'", `LibraryMigrateUITests.swift:69`, after ~30s) on a PR touching no UI;
  a rerun of the failed job passed. A second occurrence is a pattern: reproduce it locally on the seeded simulator.
- `UpdatesUITests.testDeliveredNotificationMarkReadAction` failed once on CI (#434, 2026-11-26, "the scheduled
  notification is delivered", `UpdatesUITests.swift:127`) on a PR touching no UI; a plain rerun passed. If it fails
  again, give the delivery wait more time or a retry rather than rerunning by habit.
- `LocalImportUITests.testImportReadAndDelete` should be fixed by #263. If it goes red again,
  suspect the test's own launch timeout.
- The loopback test retries and logs. If it recurs, search the CI log for `[loopback-flake]` (#289).
- `@Sendable` on `AdultContentSetting.current` is **not** redundant: the target is Swift 5 mode
  without `InferSendableFromCaptures`. Keep it.

# Reference

Carried word for word from the last handoff. Dates and "this session" refer to when each note was written.

## Lessons

- **A worker's "build succeeded" can hide a Swift 6 error-in-waiting.** Slice 5 turn 3 called an actor-isolated method
  from a sync actor `init`; the project builds in Swift 5 mode, so it was only a warning. Grep the newest
  `DerivedData/*/Logs/Build/*.xcactivitylog` (`gunzip -c | strings | grep '<File>.swift.*warning'`) for each changed
  file, and require "zero warnings in these files" in the brief.
- **Asked to fix one warning, Luna fixed others too** (an `EnvironmentKey` default made optional and its getter
  `@MainActor`). Revert unrequested edits to files outside the slice; a `@MainActor` environment getter is CI risk.
- **Verify a research worker's load-bearing claim before relaying it.** The "app hard-codes en" claim checked out in
  one grep.


- **Green suites and all-killed mutations kept hiding real bugs; review is where they surface.** Slice 2's first round
  passed 12/12 and held four bugs: alias-recorded progress surviving Unmatch, ids (and so a merge) written before a
  link check that could fail, Unmatch deleting the incumbent's pre-existing Listing, and an unconditional id clear.
  Slice 3's round held two: a `?? true` → `== true` change that silently stopped upgrades for unregistered Sources,
  and a lost eligibility for Local + remote Works with no record. Read every changed predicate against the design's
  "unchanged" clauses, and against old data shapes, not only new ones.
- **A worker editing an existing test to stay green is the signal.** Slice 3 registered a fake `mangadex` Source in
  `AppCompositionTests` so the `== true` change passed. `git diff main -- EtokiTests/` on files the slice
  shouldn't need to touch catches it; require existing tests "pass unmodified" in the brief.
- **Base the next slice on the previous slice's branch, not a stacked PR.** Slice 3 started from slice 2's branch while
  #437 waited for CI, and merged `origin/main` once the squash landed. The add/add conflicts resolve with `--ours` (the
  branch already contains the squash's content). Check `git log <old-main>..origin/main` holds only that squash first,
  and confirm `git diff <pre-merge> HEAD` is empty.
- **Orca restarts itself mid-run** (1.4.279 this time), and the background `check --wait` dies with
  `runtime_unavailable`. The worker keeps going. Retry `orca status` for ~30s, `request-show` the interrupted request
  (`connectionLost`, 0 messages means nothing was lost), then start a fresh wait.
- **Orca's repo setup reports "Setup failed" (`pnpm: command not found`) on new worktrees.** Harmless for iOS work;
  the worker still starts. Check `worker-show` before treating it as a failed start.
- **"merge it" while a required check is pending:** enabling auto-merge (`ccd_pr set_auto_merge`) at the owner's word
  worked. The skipped-checks memory matters only when "Detect code changes" was starved; check it passed first.

- **Releasing an Orca worker closes its chat;** the next slice needs a fresh brief. Decide reuse-or-release before
  cleanup, not after. `orca worktree rm --worktree path:<wt>` removes an Orca worktree; delete the copied
  `Secrets.xcconfig` first.

- **Orca does not wake a Claude desktop session.** Outside an Orca terminal, `worker-start` needs
  `--from <coordinator terminal>` (`orca terminal create --worktree path:<repo>`), and the worker's `worker_done` lands in
  that terminal's mailbox, not this chat: slice 1 sat finished for an unknown time. Check with
  `orca orchestration worker-show --dispatch <id>` and consume with `check --terminal <coordinator> --run <run> --full`.
- **A new Orca worktree has no `Secrets.xcconfig`** (git-ignored), so `xcodebuild` fails at project load ("Unable to
  open base configuration reference file"). `mutate.py`'s baseline caught it. Copy it from the main checkout and confirm
  `git check-ignore -v Secrets.xcconfig` before building.
- **Green tests and 12/12 mutations hid a decision split.** The new candidate list judged ambiguity differently from
  `bestMatch`; no test put a rival just under the threshold. When a spec says "share one decision", check the old path
  actually calls the new helper — a parallel helper with a similar name is the failure.
- **The owner's "merged" can be a merge that didn't go through.** Gating cleanup on `state == MERGED` caught #433 still
  open (memory `gate-cleanup-on-merged-state`).

- **Read the newest handoff on an open PR, not only `main`'s.** At session start `main`'s handoff was a day old; the
  current one was in unmerged #430. `gh pr list` before summarizing.
- **A survivor that can't be constructed is equivalent, not a gap.** Dropping `equal(intermediate.issuer, root.subject)`
  survived, but the intermediate's signature is still verified against the pinned root, so no test input can reach it.
  Record it with `"equivalent"` rather than writing a test that forges Apple's key.
- **Run your own mutations in a detached worktree** (`git worktree add --detach <scratch> <sha>`) when the feature
  session is still editing its own; `mutate.py` refuses dirty files, and two sessions mutating one tree would collide.
- **The #326 hit-area mistake recurred** in slice 3's Library chip (`.frame(minHeight: 44)` on a `.plain`
  `NavigationLink`). Grep new `.buttonStyle(.plain)` controls for a frame outside the label in every UI review.
- **A focus-scroll test needs a target that starts off screen.** Slice 3's R5 (no `scrollTo`) survived until the fixture
  notified a Work below the fold.
- **A behaviour change that contradicts an ADR gets its amendment in the same PR,** not a follow-up (ADR-0021
  Amendment 1 rode with #432).

- **A mutation that survives the whole suite is worth more than one the brief listed.** Proving the shared
  `mutate.py` on arbitrary code found `RECHECK_DAYS` untested; the feature sessions' own lists never aimed there.
- **A green worker report hid an async bug a read of the state machine found.** Updates slice 2's 15 mutations were
  all killed, yet a fetch in flight across a refresh was silently accepted. Review concurrency by asking what each
  state does when an event arrives mid-flight, not by counting killed mutations.
- **Xcode updates change what `-destination name=` resolves to.** Pin the OS of the seeded device.
- **An entitlement the owner's team can't sign breaks device builds, not CI** (simulator builds sign ad hoc). Check
  capabilities against the owner's account before merging them.

- **Don't start a session whose base PR is still open.** The App Attest brief said to stop if #422 wasn't merged, and it did;
  the card was clickable before it could do anything.
- **Read the compiler's line, not the function that looks complicated.** #422's "unable to type-check" was a one-line `?:` of integer products; a rewrite
  of `candidates` was done first and reverted.
- **A failed `gh pr checks` line can name a head you have replaced.** Compare the SHA before acting on an Auto-fix event.

- **A fix proven against a simulated cause can still be the wrong fix.** #418's lost-scroll simulation failed before and
  passed after, and CI still failed. Check the simulation reproduces *every* observed fact: the button said
  "Continue · p.3", so the position was saved and then replaced. Read what the failing run shows before simulating.
- **`AppComposition` is a struct the app discards.** A subscription kept only there ends at launch. Hold only the
  surviving object in the test.
- **"Checked" is not "known".** A table that records that a question was asked doesn't record that it was answered.
- **Two PR merges in a row cancel the first one's run on `main`.**
- **Luna reports `failed` when it skips mutations; run them yourself.** Four of 46 app mutations survived its tests or mine.
- **A script started by Python's `subprocess` needs a shebang.**

- **A CI-only UI failure can be a real race.** #418's resume test failed only on CI, and CPU load (350) did not
  reproduce it. What did: print the frames in the failure message, then simulate the suspected condition in app code
  (ignore scrolls for 0.8 s). The simulation also showed my first fix did nothing, and a trace then found the cause.
- **`git diff` after a scripted mutation.** A `sed` with the wrong case changed nothing and the run "survived".
- **macOS's `python3` here rejects a backslash inside an f-string;** `python3 -m py_compile` a script before
  backgrounding it.

- **A label query can match the wrong element.** The paged PDF test looked for "Page 1 of 6" and got the 75 pt page
  indicator, which carries the same label, so it never looked at a page. Check an element's frame or exclude the twin
  by identifier.
- **A zoomed view's accessibility frame is clipped to the screen** (402 pt before and after). Assert zoom from
  screenshot pixels.
- **Probe before amending a claim.** Forty canvases measured with and without `contents = nil` settled in minutes what
  two reviews had argued about, and a surviving mutation (M3) showed a design premise was wrong.
- **`/private/tmp` scratch and the harness's working directory can move mid-session.** Use absolute paths for every
  command that writes.

- **`Timed out while synthesizing event` points at the simulator or machine, but does not prove it.** MALHub tests
  took 6–70 minutes each under a load average near 45, and two still failed after a reboot. I blamed an Android
  emulator; that emulator was still running on 2026-11-25 at load 2. Cause unknown. Compare against `main`.
- **Check `uptime` before a long UI run,** and don't record a suite as passed until it passes.
- **An idle worker with no report is not a dead worker.** I finished and committed Piece C in a live worker's
  worktree, then called it unresponsive. It reported success at 19:38 on 2026-11-19; no wait was running by then.
  Release or stop a worker before touching its worktree, and check the Orca inbox before writing it off.
- **Reviewing a test means finding the edit that turns it red.** I accepted the zoom test and the tile test without
  doing that; both can pass with the behaviour missing.
- **A spec can ask a test to read UI that doesn't exist.** Mine had the webtoon restore test read the page
  indicator, which webtoon never shows; the worker asked instead of adding one to production, which was right.
  Grep for each element a UI test step names before writing the spec.

- **A seam that every test replaces leaves the real thing untested.** Slice 3's drawing tests all injected a
  recording `PDFPageRendering`, so the production renderer, including its y-axis flip, never ran in a test:
  deleting the flip left the suite green with every page upside down. `testPageDrawsRightSideUp` draws through
  the default renderer into a `UIGraphicsImageRenderer` (y-down, like a layer's context) and checks a top band
  lands at the top. When a worker adds an injectable seam, ask which test runs the default implementation. For
  slice 4's webtoon rows, draw through the real renderer too.
- **A shell loop over `"a b"` pairs doesn't split in zsh.** `for pair in "415 branch"; do set -- $pair` left `$1` as
  the whole string; the merged-state gate failed closed and nothing was deleted. Pass the values as separate
  function arguments instead.

- **A UI test can fail before it tests anything.** #408's CI failed `AccessibilityAuditUITests` at
  `app.launch()` with "Failed to get background assertion … Timed out": the first launch on a cold CI simulator.
  The next test in the same suite launched fine, and a `gh run rerun <id> --failed` passed. Read *where* a test
  failed before blaming the branch; one launch timeout on the first test of a run is infrastructure.
- **Ask how the drawing threads work before picking a drawing API.** The PDF design said `CATiledLayer` +
  `PDFPage.draw`; `CATiledLayer` draws tiles on several background threads at once, and PDFKit's page isn't
  documented as safe there. Amendment 3 switches to `CGPDFPage`, as Apple's tiled-PDF sample does.
- **A slice-2 placeholder can still drop accessibility.** Luna's `.pdf` placeholder had no "Page n of total" label
  and no chrome tap, and a hard-coded unstyled string. Unreachable in production, but fixed in review so the dark
  path doesn't regress VoiceOver. Check every new leaf view for the label and tap the old one had.
- **A test view model built without a stub prefetch reaches the network.** Two `ReaderViewModel`s in
  `ReaderPagePipelineTests` used the default prefetch, which would have fetched `https://fixture.test/…`. Grep new
  tests for `ReaderViewModel(` without `prefetch:`.
- **GitHub Pages' `/docs` source publishes every spec and handoff.** The policy is served by a workflow that copies
  one file into an empty staging folder; keep it that way.
- **Merges by the owner's request worked from here this session** (`gh pr merge --squash`, `--auto` when CI is
  pending), each gated on all four checks and "Detect code changes" having passed.

Carried from the 2026-11-12 night session:


- **Codex model ids changed:** the owner asked for `gpt-6-luna` instead of `gpt-5.6-luna`, and `gpt-6.1-sol` when
  Opus-level work is needed (`codex debug models` lists the slugs). Memory `model-routing-fable-hard-tasks` has it.
- **Luna 6 added an unasked behaviour change mid-round** (rows whose only results were removed or owned elsewhere →
  "Not found"), committed under a `fix:` title, and edited its own test to match. Read each commit's test diff for
  changed *expectations*, not only added tests.
- **Five of 24 first-pass tests passed with their own rule deleted**, all the same way: the fixture's result was
  already graded `differentEntry`/`ungraded`, so the row was never Ready regardless. For a "never Ready" test, the
  fixture must be a result that *would* be Ready without the rule.
- **A cancel handler that hops to the main actor can run late.** `withTaskCancellationHandler { … } onCancel: { Task
  { @MainActor in cancel() } }` lets work start before the hop lands; also check `Task.isCancelled` where work is
  launched. A nested local func in a `withTaskGroup` body is nonisolated, so do the check at its call sites.

- **A worker's "mutation survived" can be a broken mutation run.** On Migrate slice 1 the worker reported M4 (remove
  before add) and M7 (re-point after removal) as surviving. Re-run by me, both were red, M7 exactly on the cover
  Amendment 1 item 3 protects. Re-run every reported survivor yourself before calling a test weak.
- **First-pass worker tests can be unable to fail.** Migrate slice 1's first pass had a refresh-queue test that never
  ran a refresh, a no-network test with no Sources registered, a nil-cover test comparing nil to nil, and two tests
  missing the assertion the design named. Ask of each test: "what edit to the code turns this red?"; for the network
  test, prove it by swapping in the fetching path.
- **One simulator per concurrent worker** let three test runs go side by side (two full UI runs and a unit-heavy
  build) without killing each other. `xcrun simctl create "<name> iPhone 17 Pro" …iPhone-17-Pro …iOS-26-5`, name it in
  the spec, and forbid every other id. Delete it after the PR merges.
- **Branches that each add a test file conflict in `project.pbxproj`**, at the end of the `EtokiTests` group and
  of the Sources phase. Keep both sides' lines, `plutil -lint`, run the affected suites, push. This happened three
  times as #402–#404 landed one after another.
- **A handoff PR first makes the build PRs' handoff edits conflict-free.** Merging #401 before the builds' PRs meant
  each branch only edited its own section of the same file, and git merged the handoff text on its own every time.

- **A design's slice 1 can be unshippable on its own.** The PDF design's slice 1 stopped writing page JPEGs, but
  nothing could draw a PDF until slices 3–4; shipped alone, every new PDF import would have opened to "no pages".
  Ask "what does a user see if only this slice ships?" when rechecking a design. Here the fix was an option that
  defaults to the old behaviour, plus a test pinning the default.
- **`PDFDocument.write` is not safe from two tests at once.** With a second PDF suite running in parallel, the
  fixture writes (rotate a page, add a password) intermittently returned `false`, and the *existing* suite went red
  with nonsense pixel and "nothing thrown" failures. Alone, each suite passed. All fixture writes now go through
  `PDFFixtureWriter` (in `PDFVectorImportTests.swift`); use it for any new PDF fixture.
- **Luna's honest `failed` again.** It wrote correct app code but crammed each test onto one line (the lint
  failure) and three tests passed silently through `guard … else { return }`. It also added an unasked
  "/Encrypt bytes means locked" fallback that read the whole PDF into memory. Grep a worker's tests for bare
  `return` in a guard, and its code for behaviour the spec didn't ask for.
- **A `-only-testing` run can die at launch** ("Test crashed with signal kill before establishing connection")
  when another session is testing on the seeded simulator. Nothing ran; re-run it.

- **Recheck the design again; it found five problems this time.** `MangaSource.manga(id:)` returns `nil` by
  default, so the design's "fetch the Manga" would have made Mark Read a no-op on most Sources. The delegate was
  built before `fulfillment` existed. `UpdateNotifier` was falling back to `SourceRegistry.shared`. Unmute had no
  reachable surface once a title was opened. And XCUITest can't run `simctl push`, while a cold background launch
  ignores `-uitest-` arguments. All in Amendment 1 before code.
- **A delegate closure's `[weak handler]` is a silent no-op when nothing else holds the handler.**
  `AppComposition` is a struct and `EtokiApp` keeps only selected fields, so the worker's weak capture would
  have dropped every action *and* never called the system completion. Unit tests that keep the composition alive
  can't see it; `testNotificationActionSurvivesWithOnlyTheDelegateHeld` holds only the delegate.
- **`.accessibilityElement(children: .ignore)` + `.accessibilityLabel` on a `NavigationLink` is ignored.** The
  link's button reads its children. Put them on the link's *content*. `WorkUpdateRow` had this bug on `main`: "Muted"
  and the new-chapter count were never spoken. Check other rows built the same way.
- **XCUITest's `app.state` says `runningForeground` after the system wakes the app in the background** for a
  notification action, while the home screen is showing. Judge foreground by the screen
  (`springboard.icons["Etoki"].isHittable`) and attach a screenshot.
- **A SpringBoard notification banner is reachable from XCUITest on iOS 26.5:** query
  `springboard.descendants(matching: .any)` by `label CONTAINS "<body text>"` (its element type is
  `BannerNotification`, label "MANGACARTA, now, <title>, <body>"), `press(forDuration: 1.5)`, then tap
  `springboard.buttons["<action title>"]`. Schedule the notification when the app *backgrounds*, not on a timer from
  launch, or it fires while the app is still in front.
- **Give a UI-heavy session its own simulator when another session shares the seeded one.** Two sessions' UI runs on
  `ADDAB2F8` killed each other's runners ("Restarting after unexpected exit"). Hermetic suites don't need the seeded
  data; a fresh iPhone 17 Pro on iOS 26.5 also exercises CI's never-asked notification permission path.
- **Luna committed code that did not compile and called it "lint clean".** Build before every commit, including
  the coordinator's own commits of a worker's diff. Its tests also checked outcomes, not effects (no read-mark
  assertions, one failure case of eleven); I rewrote the suite.
- **Check a mutation script's revert.** Mine used `$2` after `shift`, so `git checkout` reverted nothing and four
  mutations stacked. Revert by the file variable, and `git status` after every mutation.

- **Recheck a design's "Current code" table before building; it found four real problems here.** Saving had three
  paths, not one. For You reasons are free text, and one kind ("Because you read <title>") carries a title, so a
  kind derived from the string could leak one. `TagVocabularyStore` is an actor that a synchronous recorder can't
  ask. And UI tests share the seeded simulator's `UserDefaults`, so a new Home card would have shown up in every UI
  test. All four went into Amendment 1 before any code.
- **`JSONSerialization` turns a Bool into an `NSNumber`, and `NSNumber(true) as? Int` is `1`.** The worker's
  envelope encoder checked `as? Int` first, so `"on": true` went out as `1`. The next launch failed to decode it,
  and the buffer silently started empty: one Settings toggle would have wiped every buffered event. The worker's
  round-trip test passed because its event list had no `.on(...)` value. Encode with `Codable` straight through,
  and make a fixture list exhaustive with a `switch`.
- **"Unit tests mint first" hides a production path that never mints.** `forYouOpened` and `mltOpened` required a
  Work. Opening a card, a detail page or a preview mints nothing, so in the app those events would almost never
  fire, while every test (which minted first) passed. Ask what state the real caller is in.
- **A worker can quiet lint with blanket disables.** Its first pass added `swiftlint:disable blanket_disable_command`
  plus four rules to three files and reported "0 violations". Grep for `swiftlint:disable` in the diff, and say
  "no disables" in the spec.
- **Stale escalations arrive first.** After each follow-up, the first `check --wait` returned the *previous* turn's
  `escalation` (the worker had sent `status`, not `worker_done`). Check `git log`, then restart the wait. A message
  to an idle worker also needed an `orca terminal send` nudge.

Carried from the 2026-11-12 afternoon session:

- **Bisect from a known-good layout instead of guessing.** Two hypotheses (a full-width frame, page height) each cost a
  worker turn and were wrong. Starting from `main`'s layout and adding one change at a time found the cause (the pane
  switch) in one turn. When a worker's proposed fix is a guess, ask for "passes with it, fails without it" first.
- **A worker's "restored" can be false.** After the bisect, `MangaDetailView.swift` still held an experiment with
  comments stripped. Check `git status` and diff app files yourself after any experiment turn.
- **A negative UI assertion needs a positive control.** `XCTAssertFalse(segmentedControls[id].exists)` proves nothing
  unless the same query finds the control when it should exist.

- **An observed store that never publishes looks like a view bug.** A UI test went red only after a page-wide `.id`
  was removed; the cause was `WorkStore` sending no `objectWillChange`, not the view. When a redraw is missing,
  check the store publishes before adding observers. Pull a frame from the xcresult's screen recording with
  `AVAssetImageGenerator` (no ffmpeg here) to see the failing screen.
- **Workers keep committing while you review.** Slice 3's worker committed mutation pairs between two of my reads;
  the rebase took 12 commits, not 3. Confirm a worker is idle (`worker_done`, or no CPU) before rebasing its branch.

- **Every one of four Luna pieces passed its own tests and mutations, and review still found real bugs in each.**
  A: a force-unwrap that crashes the hub if a Source is uninstalled mid-search. B: Combine failing when the
  conflicting Work owns only the copy's MAL id; the empty message beside results; counts going to likely rows before
  same-entry rows. C: the "Read from" checkmark removed. Slice 3: the slice 2 menu silently regressed. Read the diff
  against the design, not the report.
- **A later slice can undo an earlier one and its own tests won't notice.** Slice 3 re-gated the menu on
  `offersAChoice`; its "no Remove with one copy" test then passed because the menu was gone. When a slice touches a
  previous slice's code, add an assertion for the previous slice's behaviour to the new tests.
- **A worker's unit count can be one framework only.** Piece A reported 369 (Swift Testing); the suite is 1,129
  XCTest + 369 Swift Testing. Ask for both counts by name in the spec.
- **Orca updated itself mid-run (1.4.256 → 1.4.257)** and the background `check --wait` died with
  `runtime_unavailable`. The worker was fine; a fresh `check --wait` worked. Same as the 2026-10-04 note.
- **A `check --wait` can time out (50 min) while the worker is still busy** on a UI-heavy task. Look at the worktree's
  file mtimes and `/private/tmp` result bundles before assuming a stall; restart the wait.
- **`makeTestDefaults` is an `XCTestCase` extension**, unusable in Swift Testing. There, hold a `TestDefaults` in a
  `final class` suite and remove it in `deinit`.
- **Auto-merge was safe once "Detect code changes" had passed**, because the required jobs then run rather than skip.
  Check that job before `gh pr merge --auto`.

Carried from earlier sessions:

- **A test can pass for the wrong reason even after review.** The `setExternalIds` removal test recorded MAL id 9,
  which nobody owned, so it passed with the filter deleted. My own mutation found it; the worker's three mutations
  (picked from the spec) didn't touch it. **Run a mutation of your own on the line you found the bug in during
  review**, not only on the lines the spec named.
- **Luna's scoping pattern held up again.** Slice 1 took four turns: code (reported `failed`, honestly: no tests),
  review fixes plus WorkStore tests, history and coordinator tests, mutations. Each came back in 3–6 minutes. Review
  between turns found three real bugs: an inverted `setExternalIds` filter, `addListing` able to merge the on-screen
  Work away through MAL-id ownership, and `combine` merging Library items when the Works didn't merge.
- **Outside an Orca terminal, a background `check --wait` is the wake-up.** Start it with the harness's background
  mode right after every `worker-start` or `send`, and parse it with `raw_decode` in a loop. It worked every round.

- **Hermetic fixtures must not depend on a live service answering.** The MAL-hub UI tests passed locally and failed
  on CI because a Library row with no MAL id asks the live MAL search first; locally MAL answered, but on CI (no real
  client id) it threw and no rail rendered. The fixture now seeds `EntityResolutionStore`. **To reproduce CI
  locally,** replace `MAL_CLIENT_ID` in `Secrets.xcconfig` with CI's `ci-placeholder` (back the real file up to
  scratch first, and restore it). Don't move the file away: it is the base configuration and the build breaks.
- **iOS 26.2 can't scroll a visible toolbar menu button into view.** `.tap()` on the preview's "Source" menu failed
  on CI with `kAXErrorCannotComplete`; on 26.5 it passes. Tap it by coordinate
  (`coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()`). This is the same quirk as the
  close-a-menu note below, on the button before the menu opens.
- **A cache that lives in the real Caches directory leaks across UI-test runs.** Every chooser row read "0 chapters"
  until the fixture got its own count directory. Give every on-disk store a fixture-scoped directory.
- **`Text("\(someInt)")` is localized** and shows "1,600". Use `String(_:)` for ids.
- **Review found real bugs in the worker's slice 3 code even after it reported tests green:** a production fallback
  that hard-coded the fixture's MAL id 1000, `ListingCountCache` written off the main actor, counts keyed by manga id
  alone, a challenge sheet that could never appear over the preview, "Try again" replacing every group, and vacuous
  tests. Read the code, not the report.
- **Codex Luna stops early on big turns.** Slices 2 and 3 each reported `failed` 2–3 times with the code written but
  the tests or evidence missing, and slice 3's worker finally went idle without `worker_done`. What worked: one
  narrowly scoped piece per follow-up, mutations in their own turn, a review between pieces, and finishing it
  yourself when what's left is mostly running and fixing tests.
- **Check a screenshot's clock.** A worker re-reported a screenshot with the same status-bar time as the previous
  round; it had not been retaken. For UI evidence, use XCUITest attachments.
- **`MyAnimeListMangaDetail` silently dropped `alternative_titles`** although `mangaDetail` requested it (fixed in
  #384). Grep a DTO before trusting that a requested field is decoded.
- **Outside an Orca terminal**, `orchestration send` needs `--from <coordinator terminal handle>`, or it fails with
  `no_active_sender_terminal`.
- **Deleting a remote branch is classifier-blocked** until the owner says yes in chat. Ask once and name the branches.
  Worktree removals and local branch deletes go through.
- Carried: a stale derived-data path segfaults a synthesized `init(from:)`; a Swift Testing count is not the whole
  suite; `weak let` is Swift 6.2; a mutation that "ran 0 tests" is not a result; previous-run Orca workers can't be
  messaged; auto-merge can lag after green.

## Operating notes

- **Orca's Claude workers need Orca's own Claude sign-in.** On 2026-11-09 two starts failed at
  `dispatch_input` with `notSignedIn`; the owner signed in (Orca's Claude Accounts settings) and
  later starts worked. Release a failed start, then `worker-start --task <t> --retry-of <old>`.
  A Claude worker can also stop mid-task on its session limit (an `escalation` with
  `failureKind: usageLimitReached`); its worktree may hold nothing — check before assuming.
- **Outside an Orca terminal, nothing wakes you when a worker reports.** Run
  `orca orchestration check --terminal <coordinator> --run <run> --wait --timeout-ms 3000000 --json > <file>`
  in the harness's background mode, read the file when it exits, restart it. The file holds several
  JSON objects (`_keepalive` heartbeats, then the delivery): parse with `json.JSONDecoder().raw_decode`
  in a loop, not `json.loads`.
- **Old workers can't all be released, and needn't be.** `worker-release` on prior sessions'
  workers returns `retained` (`user_takeover`) or `release_unknown` (terminal gone). Neither has a
  live process; leave them. Workers started in a `new-top-level` worktree are kept open — release
  them once their branch is merged or abandoned.
- **Diff every revision a spec worker reports.** One revision went past the owner's decision (it
  removed existing mark-seen hooks the owner had kept). Specs were also confidently wrong about the
  code three times (MAL sync on manual marks, an "existing" mute menu, an "existing" CI package
  cache) — grep the claim before accepting it.
- **`git stash pop` of Xcode churn can conflict with a real `project.pbxproj` change on `main`.**
  Keep `main`'s file (`git checkout HEAD -- Etoki.xcodeproj/project.pbxproj`); the stash entry
  survives a conflicted pop.

- **Plans written here can be wrong about the code; the worker is the first to find out.** #290's
  plan was self-reviewed and still missed three things (above). What worked: a spec per task that
  said "report succeeded ONLY if every acceptance item holds", and ruling promptly when the worker
  escalated. Grep a plan's claims ("only call site", "the helper") before dispatching.
- **A Codex worker can ask the same question twice** — once as an `escalation`, then again as a
  blocking `question` before it has read the reply. Answer the `question` with `orchestration reply
  --id <msg>`; that unblocks it. Nudge an idle worker with `orca terminal send … --enter`.
- **Reusing one worker terminal across tasks works:** `worker-start --spec … --terminal <worker>
  --from <coordinator>`. A receipt of `outcome_unknown` / `turn_start_unobserved` still delivered the
  task here — read the terminal (`orca terminal read`) before retrying anything.
- **Close a menu in a UI test by tapping one of its entries, never the button behind it.** On CI's
  iOS 26.2 the menu's own button is unreachable while its menu is open (`kAXErrorCannotComplete`
  on scroll-to-visible); on 26.5 it happens to work. That, not reopening the reader, is what failed
  #307's CI — see "Completed" below.
- **SwiftLint on changed files, in zsh:** `git diff --name-only main...HEAD | grep '\.swift$' |
  xargs swiftlint lint`. `swiftlint lint $F` does not word-split in zsh, so it lints the whole repo
  and the existing warnings look like yours.
- **Testing that a read is coordinated:** register an `NSFilePresenter` on the file and implement
  `relinquishPresentedItem(toReader:)`; only coordinated reads call it (#309's test). Its
  `@Sendable` signature is newer-SDK, but a mismatch only warns and still matches, so it holds on
  CI's Xcode 16.4.
- **Check a mutation actually landed** (`git diff` after the edit) before trusting its result. A
  `sed` against a line that had since been reformatted matched nothing, and the "mutation" run
  passed — which reads exactly like a test that can't detect the mutation.
- **Never background a `check --wait` with `&` inside a tool call.** It survives as an orphan waiter,
  and the next `check --wait` fails with `waiter_exists`. Use the harness's background mode.

- **a parallel test run leaves nothing in the seeded container.** It executes on
  cloned simulators whose containers are discarded. A parallel full run showed 0 leftover plists
  where the serial run of the same code showed 66. Keep parallel on for pass/fail, but pass
  `-parallel-testing-enabled NO` for any check that inspects the seeded container afterwards.
- **`xcp add-file` fails on `/private/tmp/...` paths** ("Group not found in the
  project"). Use the `/tmp/...` spelling of the same worktree path; it then writes a clean
  4-line change.
- **Luna's `failed` can be the honest answer.** On #296 it reported `failed` because its
  own no-leftovers check did not hold, and that was correct: it had found the cfprefsd write-back.
  Read the summary before discarding a `failed`.
- **undoing a mutation with `git checkout -- <file>` reverts to the last commit,** not to
  your uncommitted edit, and silently throws that edit away. It happened here. Commit before a
  mutation, or undo it with the inverse `sed`.
- **Luna's "succeeded" is not evidence.** On slice 6 the first pass reported `succeeded` while its own
  summary said most acceptance tests were missing. What worked: a spec that mapped every acceptance
  item to a named test, named the mutations to run, and said "report succeeded ONLY if every item
  above is done". Keep reading each test against its acceptance item.
- **A branch's unit tests run its launch migrations on the seeded fixture.** Unit tests are hosted in
  the app, so `xcodebuild test` installs and launches that branch's build on `ADDAB2F8-…`. A migration
  under test is not reversible by switching back to `main`; back up the container first.
- **Reading a `check --wait` result.** The consumed output is pretty-printed JSON across many lines
  after the dropped `_keepalive` lines, so parse from the first `{`, not the last line. A
  `worker_done`'s task, dispatch and outcome live in the message's `payload` string.
- **Swift Testing and actors.** `#expect(... store.root ...)` on an actor's `let` fails to compile
  inside the macro expansion. Hold the value in a local before the `#expect`.
- **Merging.** The owner asks for merges by PR number (#292–#294, #297–#302, #309, #311, #341, #349–#355, #357–#359, #361, #386 so far; 2026-10-07's four were asked for together, as "merge all four"). Treat each
  request as covering the PRs it names, not as a standing permission. Use
  `gh pr merge <n> --squash` once all four checks pass, or `--squash --auto` to wait for CI; gate
  branch cleanup on `state == MERGED`.
- **How Files decides who opens a document (iOS 26.5).** "Open With" lists only apps with
  `LSSupportsOpeningDocumentsInPlace = true`, and a tap opens the app only at `Owner` rank. Launch
  Services lists every claimant regardless. Spec decision 14 has the full table.
- **A probe app for Launch Services questions.** A 60-line UIKit app built with
  `xcrun -sdk iphonesimulator swiftc -target arm64-apple-ios17.0-simulator`, a hand-written
  `Info.plist`, `codesign -s -`, then `simctl install` and `simctl launch --console-pty`. Vary one
  Info.plist key per install and check Files by hand. Not in the repo.
- **A probe test for runtime questions.** Append a temporary `@Test` to a Swift Testing file that
  already imports `Testing` (e.g. `AdultContentFilterTests.swift`; add `import Foundation`), run it
  alone with `-only-testing:'EtokiTests/<name>()'`, and `print("PROBE …")`. Both of today's
  root causes were found this way in minutes. `EtokiTests.swift` cannot take one: adding
  `import Testing` there makes `Tag` ambiguous.
- **Putting files into the simulator's Files app.** Copy them into the
  `group.com.apple.FileProvider.LocalStorage` app group's `File Provider Storage` directory; they
  appear under On My iPhone. Tapping a `.cbz` there opens Etoki and imports it.
- **Device Hub click hazard.** Dismissing a Files context menu by clicking where a menu item sits
  runs that item. Dismiss by clicking well outside the menu.
- **Orca and Codex:** verified 2026-09-30 — Orca **1.4.217** runs Codex without the temporary
  readiness wrapper; launch with `--agent codex --model gpt-5.6-luna --effort medium`. If
  `agent_readiness` timeouts return, the owner's wrapper may still be at
  `~/.local/share/orca-codex-compat/codex`; check versions, then fall back to it. Don't delete it
  unasked. Three failures on one Task fail it permanently; stop after two.
- **Orca from outside an Orca terminal:** `orca terminal create --worktree path:<wt> --json` (the
  selector needs the `/private/tmp/...` spelling; `/tmp/...` gives `selector_not_found`) and pass
  that handle as `--from` to `run-create` / `worker-start`; `--worktree path:<wt>` works for an
  existing non-Orca worktree. A consuming `check` takes `--terminal <handle>`. `worker-release` takes
  neither. Never pipe `check --wait` into `head`. Close the coordinator terminal when done
  (`orca terminal close --terminal <handle>`).
- **Messages do not wake an idle Codex worker.** Prompt it with
  `orca terminal send --terminal <handle> --text "<instruction>" --enter --wait-submit 20 --json`.
- **Worker claims need checking.** Review the diff against the acceptance list, run
  `swiftlint lint` yourself on the changed files (a bare `swiftlint lint` with an empty file list
  lints the whole repo, whose existing warnings look like yours), and re-run a mutation of your own.
- **A merge-when-green script must fail closed.** Require exactly the expected number of `pass`
  lines (4 today) and treat a `gh` error as "do not merge".
- **Boot the seeded simulator before testing.** A cold boot by `xcodebuild` can fail with
  `Busy ("Application failed preflight checks")`.
  `xcrun simctl boot ADDAB2F8-38C7-4D44-97EA-4E98281CF691 && xcrun simctl bootstatus <udid>`.
- **A test that awaits a condition needs a deadline.** A wait with no deadline hung a whole run once.
- **Swift Testing and `-test-iterations`.** It *does* repeat Swift Testing tests. To reproduce a
  scheduling flake, force the bad order instead.
- **URLSession retries a lost connection on its own** (three attempts before -1005).
- **The seeded simulator** `ADDAB2F8-38C7-4D44-97EA-4E98281CF691`, iPhone 17 Pro, iOS 26.5:
  MangaDex active (`5e2ac712-83cb-492d-8961-f1b8236bd0c7:mangadex`). Read `settings.showAdultSources`
  before relying on it. **Changed 2026-09-29/30:**
  - `Library/Preferences` went from 16,778 files (66 MB) to 9: the app's own plist (byte-identical
    before and after) plus the app-created `*-ui-test*` suites. Backup of the folder:
    `~/Manga-Reader-sim-backup-2026-09-29-pre-296-prefs`.
  - `tmp/` went from 47,743 entries (3.7 GB) to 17: the Files inbox, fixed-name UI-test folders,
    WebKit folders, `deflated.cbz`. Not backed up (download scratch and test fixtures only).
  - Library still holds the three local test series ("Trilogy Check", "Open In Check",
    "In Place Check"); Files still holds the test `.cbz`/`.zip`/`.pdf` files.
  - `tmp/` holds 18 known entries plus `EtokiTests/` (the #303 sweep's folder) after the
    2026-09-30 cleanup.
  - Which build is installed: see "Seeded simulator: changed 2026-10-07" above.
  - Older backups: `~/Manga-Reader-sim-backup-2026-09-29-pre-openin/` and
    `~/Manga-Reader-sim-backup-2026-09-27-post-smoke/`.
- **The app's data container moves on every reinstall, and every test run reinstalls.** Look it up
  with `xcrun simctl get_app_container <udid> Elias-Magdaleno.Manga-Reader data` right before use
  while booted, then edit plists with PlistBuddy while shut down. Never use
  `simctl spawn … defaults write`. Read the app's settings from
  `Library/Preferences/Elias-Magdaleno.Manga-Reader.plist` only.
- **Name-based `xcodebuild` destinations fail.** Use the simulator id above, and keep parallel testing
  on for pass/fail runs.
- **Keep build products out of the repo.** `build/` is not ignored; use a `-derivedDataPath` under
  session scratch.
- **`/private/tmp` can be wiped between sessions**, so push work before ending one.
- **The simulator GUI is Device Hub.** Live UI tests run by name on clones; see the header of
  `EtokiUITests.swift`.
- **Temporary directories in tests (#303):** use `makeTestDirectory("<prefix>")` in XCTest, or
  `TestDirectory("<prefix>")` + `defer { dir.remove() }` in Swift Testing. A fixture class holds its
  `TestDirectory` and removes it in `deinit`. A Swift Testing suite that needs several directories
  per test is a `final class` with one root per test, removed in `deinit` (Swift Testing makes a
  fresh instance per test). Everything lives under `tmp/EtokiTests/`, swept after ten minutes.
- **A computed property can't be read in a class `init`** before every stored property is set. Take
  a local (`let directory = testDirectory.url`) at the top of the `init` instead.
- **Grep the whole call path before telling the owner something doesn't exist.** On 2026-09-30 a
  grep limited to `Local*` files missed that local import mints its Work through
  `LibraryStore.toggle`; the claim went to the owner and had to be corrected.
- **To replace this handoff,** `git mv` it into `archive/` and carry every still-open item forward.

- **Publishing an engine has a short window where installs fail.** `raw.githubusercontent.com` serves
  the new `engine.js` at once, while GitHub Pages serves the old `index.json` (old hash) for a few
  minutes. An install in that window fails the hash check. Confirm the Pages index carries the new
  hash before calling a publish done.
- **Engine-supplied numbers never go straight into `Int(_:)`.** It traps on huge, infinite or NaN
  doubles. Range-check first (#316).

- **Parallel workers must not run UI suites at the same time.** Two workers sharing the seeded
  simulator both got signal-killed hermetic UI runs on 2026-10-01 (#317's worker reported `failed`
  for it). Run alone, the same suites passed 19/19. Have parallel workers run unit tests only, then
  run the 6 CI-gated hermetic suites yourself, one branch at a time:
  `-only-testing:EtokiUITests/UpdatesUITests -only-testing:EtokiUITests/SourcePreferenceUITests -only-testing:EtokiUITests/RepositorySettingsUITests -only-testing:EtokiUITests/LocalImportUITests -only-testing:EtokiUITests/AccessibilityAuditUITests -only-testing:EtokiUITests/MALHubUITests` (`.github/workflows/ci.yml` is the source of truth).
- **`Secrets.xcconfig` is not in a fresh worktree.** It is gitignored (it holds `MAL_CLIENT_ID`, read into `MALClientID`) and is
  the target's base configuration. #318's worker copied it in from the main checkout to build;
  builds in the #315 worktree passed without it. If a worktree build complains about it, copy it in
  and never commit it.
- **Check a worker's stated exceptions, not just its diff.** #317's worker left one test on the
  standard domain "deliberately"; that test already held an isolated suite, and the exception was
  wrong.
- **A single-test `xcodebuild` run can hang after the result prints** (seen with a Swift Testing
  `-only-testing:'Suite/test()'` selector). Read the output file; if the verdict is there, kill the
  process instead of waiting.

- **Reading an accessibility audit.** `performAccessibilityAudit`'s issue handler gets the element;
  print `elementType.rawValue` (9 button, 43 image, 48 static text), label and identifier, and return
  `true` to collect rather than fail. Judge every finding against a screenshot: here contrast fired
  on text under the tab bar's blur, and text-clipped on labels that render whole.
- **A `.plain` button's hit region is its label.** A frame, padding or fill applied to the `Button`
  itself is drawn but not tappable; put them inside the label and end with `.contentShape(...)`
  *after* the padding (#326).
- **Viewing a UI test's screenshots:** run with `-resultBundlePath <scratch>/x.xcresult`, then
  `xcrun xcresulttool export attachments --path <it> --output-path <dir>`; `manifest.json` maps
  attachment names to files.

- **Orca can update and restart itself mid-run** (1.4.218 → 1.4.220 on 2026-10-04). A pending
  `check --wait` then returns `runtime_unavailable` / `outcome_unknown`, and the worker shows
  `unverifiable` / `restored_unconfirmed`. The worker survived. Prove it with
  `lsof -a -p <codex pid> -d cwd` pointing at the worktree. **`--retry-request <id>` only replays the
  cancelled result** (`connectionLost: true`, no messages); start a fresh `check --wait` instead.
- **`LocalImportUITests` ran ~27 min for one test locally** during #334's hermetic run (passed; CI
  took the normal ~12 min for the whole job). Likely simulator state, not code. If it recurs, look at
  the seeded simulator before the test.
- **The UI-test two-listing fixture can't catch wrong-Source reads**: both fixture sources return `[]`
  from `pageURLs` for any chapter id. Test Listing routing at the view-model seam
  (`MangaDetailRetargetTests`), not through UI tests.

- **"No Work → unchanged" needs a same-Listing test.** #332's first version put the opened
  `manga.id` into the listing set even with no Work, which quietly turned on ordinal matching
  *within* one Listing (two groups' chapter 7 shared a resume marker; unread on one cleared the
  other). A cross-Listing no-Work test can't see that. `testWithoutWorkSameListingOrdinalDoesNotMatch`
  now guards it.
- **Two PRs squash-merged back to back never ran CI together.** #336 and #337 both edited
  `HistoryStore` and merged within a minute. Run the full unit suite on the resulting `main` (done
  here, green) before building on it.
- **A worker's unit-test run can kill your UI run.** Two `RepositorySettingsUITests` failures on
  #329's branch happened while the #330 worker was testing on the same simulator; alone the suite
  passed 5/5. Run the hermetic UI suites only when no worker is mid-test.
- **A worker's "mutation run hung" is not a result.** #332's worker applied its third mutation but
  the run hung on launch; it said so honestly. Re-run that mutation yourself before opening the PR.
- **Small fixes don't need a worker.** #331 was ~15 lines over an existing lookup; writing the spec
  would have cost more than the change. Dispatch when there is real implementation to delegate.

- **Sweep method that worked (2026-10-04, 2026-10-05).** Two read-only workers on different
  providers, split by area (Sources+reader / Library+history+tracking+launch); spec forbids edits
  and requires file:line plus a user repro per finding; workers write reports to the ignored
  `.worktrees/`; the coordinator verifies each against `main` before filing. 7 of 7 held up.
- **Workers' tests miss the case the fix is for, and their own mutations don't show it.** Twice
  today (#347, #348) the worker's mutation was real but a *different* mutation of the same fix
  survived — the tests parked the stale load on the wrong await, or used different manga ids. Run
  a mutation of your own on the line the issue is about, not the one the worker picked.
- **Parallel workers starve each other's mutation runs.** Three workers on one simulator: two
  reported `failed` only because their mutation/full-suite runs couldn't launch. The specs now
  say to retry launch failures 5× at 60s. Plan to run the mutation and full suite yourself.
- **`Timed out waiting for AX loaded notification`** fails a UI run before any test executes.
  `xcrun simctl shutdown` + `boot` the seeded simulator and rerun; it passed 20/20 after.
- **Swift Testing suites are selected by struct name**, not file name
  (`-only-testing:EtokiTests/MALAccountStoreLifecycleTests`). A wrong selector runs 0 tests
  and reports success — check the count before trusting a "mutation survived".
- **`LegacySourceID.unattributed` is `"mangadex"`.** A Library item or Manga with no `sourceId`
  keys as legacy MangaDex, not as local — don't fall back to it for local items.
- **zsh arrays are 1-indexed.** A `T=("" …)` / `${T[$i]}` loop written for bash shifted every
  issue title by one; feed titles through `while read` instead.
- **Stale PR CI after a sibling merges.** When two PRs touch one file and one merges, run
  `gh pr update-branch <n>` on the other so CI runs on the combined code (done for #353).

- **Tapping a real notification on the simulator (2026-10-07).** Write an `.apns` file with
  `"Simulator Target Bundle": "Elias-Magdaleno.Manga-Reader"`, an `aps.alert`, and a top-level
  `"workId": "<a WorkID UUID from works.json>"` (`UpdateNotifier.workIdUserInfoKey`). Send it with
  `xcrun simctl push <udid> Elias-Magdaleno.Manga-Reader <file>`. It reaches the same
  `UpdateNotificationDelegate.didReceive` a local notification does. The app must have permission
  first (see #356). For a cold-launch tap, `simctl terminate` before pushing.
- **Drive the simulator with the iOS Simulator control tool, and name the device on every call.**
  After a desktop-app restart it silently defaulted to the also-booted "iPhone 16 Pro (CI repro)",
  and a tap landed there. Separately, clicking around Device Hub with computer-use brought up
  "Remove iPhone 16 Pro (CI repro)?", which Escape didn't dismiss. Avoid Device Hub clicks for
  simulator work.
- **Watching an app's network calls on the simulator:** `xcrun simctl spawn <udid> log stream --level
  debug --predicate 'process == "Etoki" AND (...)'`. The
  `com.apple.networkextension` `ne_tracker_check_is_hostname_blocked` lines name every host the app
  resolves, which shows a request was attempted. `lsof` on the app's pid showed no TCP sockets, so
  don't rely on it. macOS has no `timeout`; background the stream and `kill` it.
- **`ImageLoadReporter` logs only failures, and only in DEBUG** (`Image-load report dropped: …`).
  A silent log isn't proof of delivery; probe the endpoint directly as well.
- **Codex can generate images** (`codex features list` shows `image_generation stable true`, CLI
  0.160.1). Driven through Orca like any worker, it made both icon rounds. What worked: generate
  only the light variant, derive dark and tinted from its pixels (so the composition can't drift),
  and have it check any kanji. Verify `sips -g hasAlpha` and the sizes yourself.
- **A long chain of mutating commands in one Bash call can be refused** by the auto-mode classifier
  ("Irreversible Local Destruction") when it overwrites a tracked file and `git rm`s another.
  Splitting it into single, reversible steps went through, and the `git rm` ran once the owner
  approved it.

- **A live MAL run proves nothing by passing.** Progress is queued only on an unread-to-read
  transition, and the drain checks MAL first and skips when MAL is already at or past the target.
  Check the account's MAL history (`myanimelist.net/history/<user>/manga`); a hard-refreshed list
  page can still lag. A run whose app was closed before sending sends on the next launch.
- **Reading the app's MAL traffic:** `log show` CFNetwork lines name a URL only when a connection
  opens, so a request reusing a connection looks like nothing happened. Match the `Task <uuid>`
  lines instead (`sent request, body N 0` is a GET; the summary line has the status).
- **A worker's tests can all pass while the bug stays.** #356's worker tested the notifier and the
  Library callback, but nothing between them and the composition, which was the missing caller.
  Mutate the wiring the issue is actually about.

- **`devicectl device info apps` lists only Xcode-installed apps** unless you pass
  `--include-all-apps`. That is how the Aidoku `.cbz` claim was found on 2026-10-08. Installing a
  build on the owner's phone: `xcodebuild -destination id=<device UDID> build` (with a scratch
  `-derivedDataPath`), then `xcrun devicectl device install app --device <UDID> <path>.app`; data
  is kept. Phone UDID: `00008140-000414383A79801C`.
- **An exported UTI beats an imported one.** Any app claiming a file type by an identifier it
  only imports loses that extension to another app that exports one. On a device, read the
  type with Files → Get Info → "Kind" and compare against the declared `UTTypeDescription`s.
- **Check the MAL entry before a live run, not after.** MAL at or past the test's target means the
  run passes while sending nothing; set it below 124 first and record the original separately,
  because `fire`'s own snapshot records the lowered value.
