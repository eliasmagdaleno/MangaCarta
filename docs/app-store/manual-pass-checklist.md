# Etoki 1.0 manual pass, iPhone and iPad

Do every section on an iPhone, then the last section on an iPad. Allow about 3 and a half hours, plus 30 minutes for the iPad.
Use only original or public-domain sample files you have rights to. If a step fails, leave its box empty and write what you saw.

| Date | Build | iOS | Device |
|---|---|---|---|
| | | | iPhone: |
| | | | iPad: |

## Prepare once

These steps need the Mac. The rest is done on the device.

- [ ] **Must** Do: Put sample files in a folder in iCloud Drive: CBZ, ZIP, CBR, RAR, image EPUB, PDF, one CBZ with two or more chapter folders, and files Etoki must refuse (a password-protected archive, one part of a multi-volume RAR, a copy-protected EPUB, a text EPUB). See: the folder shows in Files on the device.

- [ ] **Must** Do: Open the exact archive for submission and inspect the built app Info.plist. See: `AnalyticsHost` is populated; do not record or share its value.
- [ ] **Must** Do: Compare archive version, build, signing, entitlements and privacy manifest with [submission copy](submission-copy.md). See: all match the planned upload and privacy answers.
- [ ] **Must** Do: Check service logging state as required by [analytics worker instructions](../../server/analytics-worker/README.md). See: logging is off before testing a sending build.
- [ ] **Must** Do: Install the archived build on the iPhone. See: the app's displayed version and build match the archive.

## Fresh install and files

- [ ] **Must** Do: Delete Etoki, reinstall, and launch. See: first screen offers **Import from Files** and says Etoki does not provide content.
- [ ] **Must** Do: Import one rights-cleared CBZ using **Import from Files**. See: it appears in **Library**.
- [ ] **Must** Do: Open that CBZ from **Library**. See: its cover and first page appear.
- [ ] **Must** Do: Advance one page, close and reopen the chapter. See: the same page is restored.
- [ ] **Must** Do: Import one ZIP from Files. See: it appears in **Library**.
- [ ] **Must** Do: Import one CBR on the iPhone. See: its cover and pages open.
- [ ] **Must** Do: Import one RAR. See: its pages open.
- [ ] **Must** Do: Import one image-based EPUB. See: its pages open.
- [ ] **Must** Do: Import one PDF. See: its pages open.
- [ ] **Must** Do: Import a password-protected archive. See: Etoki refuses it with an explanation.
- [ ] **Must** Do: Import a multi-volume archive. See: Etoki refuses it with an explanation.
- [ ] **Must** Do: Import a copy-protected EPUB. See: Etoki refuses it with an explanation.
- [ ] **Must** Do: Import a text EPUB. See: Etoki refuses it with an explanation.
- [ ] **Must** Do: In Files, tap a `.cbz` file. See: Etoki opens it instead of Files unzipping it. If Files makes a folder, another comic app on the phone has claimed the file type: note which one. This failed on 2026-10-08 and the fix is not merged.
- [ ] **Must** Do: In Files, tap an iCloud CBZ before it has downloaded. See: import completes after download and the source remains in iCloud Drive.
- [ ] **Must** Do: In Files, long-press a CBZ and choose **Open With**. See: Etoki is offered.
- [ ] **Must** Do: In Files, use Share on a CBZ and choose Etoki. See: the title appears in **Library**.

## Library and reader

- [ ] **Must** Do: Open **Library**. See: imported titles and covers appear.
- [ ] **Must** Do: In **Library**, tap the title that has several chapters. See: chapter rows appear.
- [ ] **Must** Do: In a chapter, tap the middle of the page to show the controls, open **Reading mode** and choose **Right to Left**. See: page order reads right to left.
- [ ] **Must** Do: In **Reading mode**, choose **Left to Right**. See: page order reads left to right.
- [ ] **Must** Do: In **Reading mode**, choose **Webtoon (Vertical)**. See: pages scroll vertically.
- [ ] **Must** Do: Pinch to zoom in a paged mode and drag. See: the page enlarges and pans.
- [ ] **Must** Do: In the title's chapter list, press and hold a chapter and tap **Mark as read**. See: its unread count decreases.
- [ ] **Must** Do: Press and hold it again and tap **Mark as unread**. See: its unread count increases.
- [ ] **Must** Do: Open another chapter and exit before its last page. See: it remains unread.
- [ ] **Must** Do: Open **History**. See: the opened chapter is listed.
- [ ] **Must** Do: On a title from a server or Source, tap **Download**, then **Next 5 unread**. See: rows say waiting, then downloading, then downloaded.
- [ ] **Must** Do: Turn on Airplane Mode, close Etoki fully, reopen it and open a downloaded chapter. See: every page opens.
- [ ] **Must** Do: Still in Airplane Mode, open a chapter that is not downloaded. See: Etoki says it can't be opened; it does not skip to another one.
- [ ] **Must** Do: Turn Wi-Fi off, leave mobile data on, and download a chapter. See: it waits for Wi-Fi until **Download over mobile data** is on.
- [ ] **Must** Do: Set Auto-Lock to 30 seconds, start a long download, open **Settings**, then **Downloads**, and don't touch the iPhone. See: the screen stays on until the downloads finish or you pause them, then turns off as usual.
- [ ] **Must** Do: On iOS 26 or later, start a long download from a real source, go to the Home Screen, then lock the iPhone for five minutes. See: progress in the Dynamic Island and on the Lock Screen, without the title's name; the chapters are there when you return.
- [ ] **Must** Do: Start another, leave Etoki, and stop it from the Lock Screen. See: it stops; opening Etoki keeps the finished chapters and continues the rest.
- [ ] **Should** Do: On iOS 17 or 18, start a long download, lock the iPhone for five minutes, then return. See: finished chapters are kept and the rest continue.
- [ ] **Must** Do: In **Settings**, open **Downloads** and tap **Delete all downloads**. See: a size is shown first, then the list is empty and reading history is unchanged.
- [ ] **Must** Do: In **Library**, press and hold an imported title and tap **Delete from Device**. See: that title goes and the others remain.

## Reader comfort, library tools and privacy

- [ ] **Must** Do: In a paged mode, tap the left and right sides of the page, then drag the page slider. See: pages turn the way the reading mode says, and the slider lands on the page it shows.
- [ ] **Must** Do: Open the next chapter from the reader's chapter list. See: it opens at its start, and the chapter you left is not marked read.
- [ ] **Must** Do: In **Settings** › **Reader**, change the page background and turn on **Dim pages** and **Keep the screen on while reading**. See: each one works in the reader.
- [ ] **Must** Do: In the reader's menu, open **Page settings**, turn on **Two pages in landscape** and turn the iPhone sideways in a paged mode. See: two pages side by side, in the right order. Turn it back. See: the same place.
- [ ] **Should** Do: Turn on **Crop empty borders** and open a page with wide margins. See: the margins go and no artwork is cut.
- [ ] **Must** Do: Close a vertical chapter partway down a long page and open it again. See: the same place.
- [ ] **Must** Do: Import a comic named after a known series. In **Library**, answer **Find details**. See: a cover and author appear, with a way to say "Not this one".
- [ ] **Must** Do: Import another file on a fresh install and answer **Not now**. See: nothing is looked up and the question does not return.
- [ ] **Must** Do: Search, sort, filter by **Unread only** and pin a title in **Library**. See: each works, and the pinned title comes first.
- [ ] **Must** Do: With two or more Sources, choose **All** in **Search**. See: results for each Source, and one failing Source does not hide the others.
- [ ] **Must** Do: Turn on **Private reading** and read a chapter to the end. See: nothing new in **History** or on MyAnimeList. Turn it off.
- [ ] **Must** Do: Turn on **Lock Etoki**, leave the app and return. See: real Face ID is asked for, and the app switcher shows no titles.
- [ ] **Must** Do: Save a backup, delete Etoki, reinstall, restore the file and reopen. See: library and history are back. Import a comic again. See: it reconnects to its history.
- [ ] **Should** Do: Use a library of 100 titles or more. See: **Library** opens and scrolls without stalling.

## Updates and notifications

- [ ] **Must** Do: On a fresh install, save a title when notifications have never been allowed. See: the notification explainer appears before the iOS permission prompt.
- [ ] **Must** Do: Allow notifications at the system prompt. See: Etoki's notification setting reflects permission.
- [ ] **Must** Do: Save a title from an installed plug-in that is due a new chapter, then pull down on **Updates** to check. This can take days, so save titles early. See: the title appears in **Updates**.
- [ ] **Must** Do: Tap a new-chapter notification from a cold launch. See: Etoki opens that title in **Updates**.
- [ ] **Must** Do: Close Etoki fully, long-press a new-chapter notification and tap **Mark Read**. See: the chapter becomes read.
- [ ] **Must** Do: Close Etoki fully, long-press another one and tap **Mute**. See: the title is muted in **Updates**.

## Widgets and watched folder

- [ ] **Should** Do: Add **Continue Reading** to the Home Screen. See: it shows the current title and opens the reader when tapped.
- [ ] **Should** Do: Add **New Chapters** to the Home Screen. See: it shows new chapters and opens Etoki when tapped.
- [ ] **Should** Do: Set a widget to tinted appearance. See: title and controls remain readable.
- [ ] **Should** Do: Put the iPhone in StandBy with both widgets visible. See: titles and controls remain readable.
- [ ] **Must** Do: In **Settings**, choose a watched Files folder and add a rights-cleared comic. See: it appears in **Library** after returning to Etoki.
- [ ] **Must** Do: Add a comic to the watched folder while its iCloud file is not downloaded. See: it imports after the file downloads.
- [ ] **Must** Do: Restart the iPhone, then open Etoki with the watched folder available. See: folder access remains and its comic appears.
- [ ] **Must** Do: Make a watched-folder provider unavailable, then open Etoki. See: Etoki stays usable and reports the folder cannot be checked.
- [ ] **Must** Do: Remove a watched-folder import in Etoki. See: the original file remains in Files.

## Server, repositories, and account

- [ ] **Must** Do: Add your own OPDS server from **Settings**. See: its catalog is listed.
- [ ] **Must** Do: Open a rights-cleared book from that catalog. See: its pages load.
- [ ] **Must** Do: Add a server on your local network. See: iOS displays the local network permission prompt.
- [ ] **Must** Do: Allow local network access and open the server catalog. See: its catalog appears.
- [ ] **Must** Do: Connect to your own local server using plain HTTP. See: Etoki asks before allowing the connection.
- [ ] **Must** Do: In **Settings** › **Repositories**, add a repository URL you control. See: its declared plug-in is listed.
- [ ] **Must** Do: Install a safe plug-in from that repository. See: its titles appear in browse.
- [ ] **Must** Do: Install a `mixed` plug-in. See: the age sheet states the declared class.
- [ ] **Must** Do: Decline the age sheet. See: the plug-in is not installed.
- [ ] **Must** Do: Accept the age sheet while **Show adult content** is off. See: adult titles remain hidden.
- [ ] **Must** Do: Turn on **Show adult content** in **Settings**. See: declared adult titles become visible.
- [ ] **Must** Do: In **Settings** › **Repositories**, tap **Refresh** on a signed repository that has a newer, low-risk plug-in version. See: the new plug-in version appears without an approval step.
- [ ] **Must** Do: Tap **Refresh** on a repository whose newer version changes what the plug-in discloses. See: it waits in **Settings** for a decision.
- [ ] **Must** Do: Disable a plug-in. See: its titles become unavailable and saved records remain.
- [ ] **Must** Do: Open the repository trust sheet and navigate it with VoiceOver. See: its text and buttons are announced in a sensible order.
- [ ] **Must** Do: Close the trust sheet. See: VoiceOver focus returns to the repository row or its invoking control.
- [ ] **Must** Do: Swipe down on the trust sheet. See: it dismisses.
- [ ] **Must** Do: Sign in to MyAnimeList after the account rename. See: the system sign-in sheet completes and the account is connected.
- [ ] **Must** Do: Open the MyAnimeList area in **Settings**. See: the account avatar is visible.
- [ ] **Must** Do: Finish a chapter with MyAnimeList connected. See: its progress reaches the test account.
- [ ] **Must** Do: Signed in, open **Settings › MyAnimeList › Import my list**, pick a Source and add a few titles. See: they are in the right collections with chapters marked read, and nothing changed on MyAnimeList.
- [ ] **Must** Do: Reopen the app, then **Undo last import** on the same page. See: only the imported titles are gone. A title you read since stays.
- [ ] **Must** Do: Sign out of MyAnimeList. See: local reading remains available.
- [ ] **Only with an AniList client ID:** sign in to AniList, finish a chapter, sign out. See: the avatar, the progress on the test account, and reading still available.
- [ ] **Only if a demo server is supplied:** sign in using the review credentials. See: the rights-cleared sample catalog opens.

## Analytics, access, and reliability

- [ ] **Must** Do: On a fresh install leave analytics consent off and use the app. See: [worker instructions](../../server/analytics-worker/README.md) show no events arrived.
- [ ] **Must** Do: Turn analytics on at **Settings** › **Privacy** › **Share usage to improve recommendations**. See: [worker instructions](../../server/analytics-worker/README.md) show events arrived.
- [ ] **Must** Do: Turn analytics off at **Settings** › **Privacy** › **Share usage to improve recommendations**. See: [worker instructions](../../server/analytics-worker/README.md) show the events were removed.
- [ ] **Must** Do: Set the largest text size in iOS Settings and open **Library**. See: title names and actions are visible.
- [ ] **Must** Do: With large text, open **Settings** › **Repositories**. See: repository rows and actions remain visible.
- [ ] **Must** Do: Turn VoiceOver on and move through **Library**. See: each title and action is announced.
- [ ] **Must** Do: On a title with **More Like This**, select **Similar** and swipe through cards to the end. See: VoiceOver reaches later cards.
- [ ] **Must** Do: Check **Library** in Light appearance. See: labels, covers, and controls are legible.
- [ ] **Must** Do: Check **Library** in Dark appearance. See: labels, covers, and controls are legible.
- [ ] **Must** Do: Turn on Airplane Mode and open an imported chapter. See: its pages remain available.
- [ ] **Must** Do: With low free storage, import a sample file. See: a clear error appears and existing titles remain.
- [ ] **Should** Do: Install the test build already on the owner's phone over itself with saved progress. See: Library and chapter progress remain.

## Submission-only

- [ ] **Must** Do: Compare listing name, subtitle, keywords, promotional text, and description with [submission copy](submission-copy.md). See: each claim matches this build.
- [ ] **Must** Do: Enter App Store privacy answers and age rating from [submission copy](submission-copy.md). See: each answer matches the release build.
- [ ] **Must** Do: Open the privacy policy link from **Settings** › **Privacy**. See: the live policy loads and names the deployed service configuration.
- [ ] **Must** Do: Prepare review notes and a sample file. See: the file uses rights-cleared art and review steps match this build.
- [ ] **Must** Do: Complete export compliance. See: France is not selected, and the answers match section 4 of [export compliance](export-compliance.md). First run `scripts/check-unrar-copy.sh` on a Release iPhone build of the same commit; it must find no encryption code.
- [ ] **Must** Do: Tap **Report a problem** in **Settings** and on a plug-in's row. See: an email draft to the published address opens each time.
- [ ] **Must** Do: Prepare screenshots with rights-cleared art. See: no real series, site UI, credentials, or private titles are visible.

## iPad

- [ ] **Must** Do: Install the same archived build on the iPad and import two sample comics. See: both appear in **Library**.
- [ ] **Must** Do: Open a comic and turn the iPad while reading. See: the same page stays open and fits the screen.
- [ ] **Must** Do: Open **Library** in portrait. See: titles and controls fit without overlap.
- [ ] **Must** Do: Open **Library** in landscape. See: titles and controls fit without overlap.
- [ ] **Must** Do: Open Etoki in iPad split view. See: reader and Settings adapt to the smaller width.
- [ ] **Must** Do: Turn on **Lock Etoki**, open two Etoki windows, leave and return. See: both windows are covered, and one unlock opens both.
- [ ] **Must** Do: Connect a keyboard and navigate Library and reader. See: focus and available shortcuts are visible and usable.
- [ ] **Must** Do: Connect a pointer and use Library and reader controls. See: controls respond and pointer states are clear.
- [ ] **Must** Do: Set large text and open Settings. See: labels and actions remain available.
- [ ] **Should** Do: Add **Continue Reading** and **New Chapters** widgets. See: both show readable content and open Etoki.

## iPhone Duo

Use the iPhone Duo simulator unless you have the phone. Import two sample comics first.

- [ ] **Must** Do: With the phone open, open a chapter in **Right to Left**. See: two pages side by side, meeting at the fold, from the first page shown.
- [ ] **Must** Do: Close the phone, then tap the page to hide the controls. See: one page, with the camera beside it and not over it.
- [ ] **Must** Do: In **Webtoon (Vertical)**, scroll to the middle of a page, then open and close the phone. See: the same place each time.
- [ ] **Must** Do: Turn off **Two pages in landscape** in **Settings**, then **Reader**, and open a chapter with the phone open. See: one page at a time.
- [ ] **Must** Do: Closed, open **Library** and **Search**. See: the row of filters stops before the buttons and the clock.
- [ ] **Must** Do: With the phone open, turn on **Show the cover when closed** in the reader's menu, then close the phone. See: the cover, title and page; a tap returns to that page.
- [ ] **Must** Do: Leave the phone closed on the cover. See: it goes to sleep as usual.
- [ ] **Should** Do: Open Etoki beside another app. See: Library and the reader fit the smaller width.
