# Etoki 1.0 iPhone manual pass

Allow about 2–3 hours. Use original or public-domain sample files you have rights to.

| Date | Build number | iOS version | Phone |
|---|---|---|---|
| | | | |

## Prepare the archived build

- [ ] **Must** Install the exact archived build intended for upload. In the archive, inspect the built app's Info.plist and confirm `AnalyticsHost` is populated with the real host. Do not copy the host value into notes or screenshots. Confirm signing, version, and build number match the planned submission.
- [ ] **Must** Check the archive's privacy manifest and entitlements against the submission answers and the [submission copy](submission-copy.md). Confirm analytics logging is off on the service before using a sending build.

## Fresh install and local reading

- [ ] **Must** Delete the app and install this build fresh. Launch it. Confirm the first screen says the app does not provide content and offers **Import from Files**.
- [ ] **Must** Import a rights-cleared CBZ from Files. Confirm it appears in **Library**, opens, shows its cover and pages, and remembers progress after closing and reopening.
- [ ] **Must** Repeat import with ZIP, CBR, RAR, image-based EPUB, and PDF samples. Confirm each opens. Try password-protected and multi-volume archives, copy-protected EPUB, and text EPUB; each should be refused with a clear message. **Only if RAR encryption is retained and France is in the release:** resolve export compliance with the owner and confirm the French declaration is filed before sale there.
- [ ] **Must** Open a chapter and use the **Reading mode** menu to try **Right-to-left**, **Left-to-right**, and **Vertical scroll**. Confirm page order and gestures match each mode; zoom and pan work in both paged modes. Mark a chapter read and unread; confirm unread counts change. Reopen another chapter and abandon it; it must remain unread.
- [ ] **Must** Check **History**, saved titles, collections, and **Updates**. Confirm reading progress and read marks remain correct.
- [ ] **Must** On a title with multiple chapters, confirm chapter rows and covers display and a title can be removed from the library without losing unrelated titles.

## Updates, widgets, folders, and services

- [ ] **Must** Save a title and allow a background update check. Confirm a newly found chapter appears in **Updates** and a notification arrives only after permission. Tap it; the app should open the matching update.
- [ ] **Should** Add **Continue Reading** and **New Chapters** widgets. Check content and taps on the Home Screen, then place the phone in StandBy and confirm both remain readable and current.
- [ ] **Must** In Settings, choose a watched folder in Files. Add a rights-cleared sample, background and reopen Etoki, and confirm it imports. Remove one imported copy and confirm the source file remains. Check access after a phone restart and with an offline provider.
- [ ] **Must** Add your own OPDS server in Settings. Confirm its catalog and a rights-cleared book load. Try a server on your local network and confirm the app asks before plain HTTP. **Only if a demo server is supplied for review:** verify its credentials and sample content work, and that no private data is present.
- [ ] **Must** Open **Repositories**, add a repository URL you control, install a safe test plug-in, and confirm its titles can be browsed and opened. Confirm a signed eligible update applies and an update requiring approval waits in Settings. Remove or disable it and confirm its titles become unavailable without deleting saved library records.
- [ ] **Must** **Only if plug-ins are in version 1:** install a `mixed` or `adultOnly` declaration. Confirm the age sheet names the declared class, declining installs nothing, and adult titles remain hidden until **Show adult content** is enabled. Check adult titles are hidden in widgets and notifications while the switch is off.
- [ ] **Must** Sign in to **MyAnimeList** with a test account. Confirm completed chapters sync, then sign out and confirm local reading still works. **Only if plug-ins are in version 1:** verify review notes explain that no demo account is provided, or supply an approved demo account.

## Privacy and accessibility

- [ ] **Must** On a fresh install, leave analytics consent off. Use the app and confirm no analytics events arrive. Turn it on in **Settings** › **Privacy**, use the app, and confirm events arrive without titles, search text, Source identifiers, or file names. Turn it off; confirm all event rows are removed. Follow the [analytics design](../superpowers/specs/2026-11-09-analytics-design.md) for expected behavior.
- [ ] **Must** Increase system text to the largest practical size. Check Home, Library, Settings, repository rows, and empty states; labels and actions must remain visible and usable.
- [ ] **Must** Run the [VoiceOver manual checklist](../accessibility/voiceover-manual-checklist.md), including the Similar cards on a title with More Like This. Record results using `scripts/voiceover-pass.sh`.
- [ ] **Must** Check the same main screens in Light and Dark appearance. Text, icons, covers, dialogs, and controls must remain legible.

## Reliability and upgrade

- [ ] **Must** With network off, open imported books, change pages, and use Library and History. Confirm local reading works and network failures explain themselves.
- [ ] **Must** With low free storage, import a sample and load pages. Confirm the app gives a useful error and keeps existing library records and progress.
- [ ] **Must** Upgrade over the last supported older release with saved titles and reading progress. Confirm Library, History, settings, server records, and progress survive. Verify no title is silently lost.

## Submission only

- [ ] **Must** Confirm the listing name, subtitle, keywords, promotional text, and description in [submission copy](submission-copy.md) match this build. Check every file format, mode, progress, server, folder, widget, repository, privacy, and no-content claim above.
- [ ] **Must** Complete App Store privacy answers and age rating from the owning [submission copy](submission-copy.md). Confirm the privacy policy URL works and reflects the deployed service configuration.
- [ ] **Must** Attach only rights-cleared sample files. Use original or public-domain art for screenshots; show no real series, site UI, credentials, or private titles. Provide the review contact details and explain optional MyAnimeList access.
- [ ] **Must** Confirm export-compliance answers with the owner, including UnRAR and France if applicable. Do not guess or claim exempt encryption without that decision.
- [ ] **Must** If repositories are submitted, review the plug-in policy risk and ensure review notes explain the age gate, sandbox, optional reports, and that the app ships with no repository. Follow the owner's version-one decision.

## iPad (only if iPad is in version 1)

- [ ] **Must** Repeat the main import, library, reader modes, Settings, and accessibility checks on an iPad. Confirm layouts work in portrait and landscape and prepare the required iPad screenshots. See [submission copy](submission-copy.md) for screenshot sizes.
