# Chapter downloads: design

- **Status:** Approved by the owner (2026-12-26)
- **Decision record:** [ADR-0034](../../adr/0034-a-download-belongs-to-its-listing.md)
- **Scope:** version 1, every Source (owner, 2026-12-26)

A reader saves chapters and reads them with no network. Imported comics are already on the device, so
they get no download controls.

## 1. What can be downloaded, and where the controls are

**Title page, Chapters header:** one Download menu.

- Next 5 unread
- All unread (asks first, with the number of chapters)
- Choose chapters… (opens the chapter list in its Select mode)
- Pause or Resume, and Delete downloads, when they apply

**A chapter row:** press and hold gives Download, Cancel, Try again or Delete download. The row says its state in
words beside the date: "Waiting", "Downloading 4 of 20", "Downloaded", "Couldn't download". VoiceOver reads the
same words, and the same actions exist as accessibility actions.

**Chapter list, Select mode:** the bottom bar gains Download. At the accessibility text sizes the actions move
into one menu.

**Downloads page:** opened from Settings › Library › Downloads and from the Library's menu. It holds the queue,
storage used, "Download over mobile data", and the saved titles with their sizes. Each title opens a page listing its
saved chapters, which open in the reader.

"Unread" is the Work-wide read state (ADR-0027). When a Source lists one chapter number several times, "Next 5"
and "All unread" take the first copy in list order. Choosing by hand can take any copy.

## 2. Files

```
Application Support/Downloads/          excluded from iCloud and computer backups
  queue.json                            what is waiting, paused or failed
  <listing hash>/title.json             title, cover file, the Listing's chapter list
  <listing hash>/<chapter hash>/        0001-<name hash> …, then chapter.json
  .partial/<listing hash>-<chapter hash>/
```

- Pages are the exact bytes the Source sent, after the existing size and pixel checks. They use the same
  data-saver quality the reader uses.
- A chapter is built in `.partial` and moved into place in one step. **A folder with a valid `chapter.json` is a
  finished download, and nothing else is.** The list is rebuilt by reading the folders, so no index can disagree
  with the disk.
- The exclusion flag is set on the `Downloads` folder every launch. Application Support, not Caches: iOS may
  empty Caches at any time, which would break the promise.
- Nothing appears in Files or Photos, and there is no share or export.

**Low space.** At least 500 MB stays free. The check runs before each chapter and each page. Below it, or when a
write fails for lack of space, the queue pauses with "Not enough space" and keeps finished chapters. If the
free space cannot be read, that counts as not enough.

**Deleting.** One chapter, one title, a title's read chapters, or everything. Each of the last three asks first and
states the size. Taking a title out of the Library keeps its downloads. Nothing is deleted automatically.

## 3. The queue

- One Source at a time, one chapter at a time, two pages at a time, or one if the Source's
  `imagePrefetchConcurrency` is one. The host's per-Source rate limits and 429 pauses still apply.
- Page addresses are asked for just before a chapter starts, because some Sources' addresses expire.
- **Pause** stops after cancelling the pages in flight, and keeps finished pages. **Resume** asks for the addresses
  again and continues if the page count and names match; otherwise that chapter starts over.
- **Failure:** a network or server error is tried three times with growing waits, and a rate limit waits as long as the
  Source says. After that the chapter shows "Couldn't download" and the queue goes on to the next one. Try again
  is always there. Three chapters in a row failing on one Source pauses that Source, not the others.
- **A site check** (Cloudflare) never opens by itself: downloads call the Source with the host's background context.
  The chapter fails with "Open this chapter once, then try again".
- **Wi-Fi only by default.** Off Wi-Fi, or in Low Data Mode, the queue waits and says why.
  "Download over mobile data" allows cellular and hotspots, but Low Data Mode still waits.
- The queue is saved after every change, so it survives the app being closed.

**Screen.** It stays on while the Downloads page is showing and a download is running, and nowhere else. `ScreenAwake` counts the
screens that need it, so the reader's own setting and this one cannot switch each other off (owner, 2026-12-26).

**In the background.** Downloads run while Etoki is open. On leaving, the app asks iOS for its short finishing time
(usually about 30 seconds), then stops cleanly and carries on at the next opening. Three alternatives:

| Option | Why not in version 1 |
|---|---|
| Background `URLSession` | It would go around the checks in section 5: the public-address check and the streaming size cap. Expiring page addresses also break it. |
| `BGProcessingTask` | iOS runs it when it likes, often overnight while charging. The reader cannot tell when. |
| `BGContinuedProcessingTask` | The right tool, but iOS 26 only, and CI's Xcode does not have it. Good follow-up. |

## 4. Reading a download

One type, `DownloadAwareSource`, wraps the Source a screen was about to give the reader. For each chapter:

1. Saved for this exact Listing and chapter: use the files. No network, no report.
2. Otherwise ask the Source as today. With no Source or no network, say so as today.

Every place that opens the reader gets its Source from one function, so none can forget.

| Situation | What happens |
|---|---|
| No network | The title page shows the saved chapter list and says it is offline. Chapters that are not saved stay in the list, so "next" never silently skips one. |
| Source disabled, or its repository removed | Saved chapters still open. Waiting chapters pause and continue if the Source comes back. |
| Source reinstalled or updated | Same qualified id, so everything reconnects. If its chapter ids changed, old downloads stay on the Downloads page. |
| Title now served by another Source | Downloads stay with the Listing they came from. The title page adds one row, "3 chapters saved from X", that opens them. They are never swapped in silently: translations and page counts differ. |
| Title moved with Migrate, or its Source removed from it | Downloads are kept, on the Downloads page. |

## 5. The existing rules still apply

`ImageCache` gets one new function that returns a page's checked bytes: from its disk cache, or through the same
network path `loadImage` uses. `loadImage` is rewritten on top of it, so there is one path, not two. That keeps:

- the page Referer, only on declared destinations; cookieless loads; no redirects to other places;
- the public-address check, the 32 MiB cap while streaming, and the 100-megapixel cap;
- sign-in for the reader's own server, sent only to that server;
- image-load reports: a downloaded page is a network retrieval and is reported like any other. Reading it later is not.

Downloads do not add to the page cache, so a big download does not push out what the reader is reading.

## 6. How it fits the rest

| Area | Rule |
|---|---|
| Private reading | It stops history, not files. Downloading is a deliberate act, so it works and stays visible on the Downloads page. It creates no Work, history or tracker update. |
| App lock | Covers the Downloads page like everything else. Files use iOS's normal protection and are not separately encrypted. |
| Backup file | Holds no downloads and no queue. Only the "mobile data" setting is in its allow list. A restore leaves downloads on the device alone. |
| Adult content | ADR-0022 A6 point 4: the switch filters discovery, not what the reader saved. Downloads count as saved, like the Library. |
| Read state | Unchanged. Reading a download records under the same Listing and chapter ids. Tracker updates wait in their existing outbox while offline. |
| Usage sharing | No new events. |

## 7. The switch

`DownloadPolicy.current` in code is `.everySource`. The other values are `.ownServersOnly` and `.off`. It decides
whether new downloads are offered and whether the queue runs. Saved chapters can always be read and deleted, so
narrowing it later never takes anything away.

## 8. Tests

Unit tests cover each rule above. Mutation tests cover the risky ones: the finished-folder rule, delete touching only its
own chapter, exact Listing match, the policy switch, the size, pixel and Referer path, the free-space floor, and backup exclusion.
A UI test downloads a chapter from a fixture Source, cuts the network, and opens it.

## 9. Not in version 1

Automatic download of new chapters, delete after reading, downloading whole books through OPDS, choosing
original quality, export, and iCloud sync of downloads.
