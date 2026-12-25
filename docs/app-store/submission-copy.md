# App Store submission copy

**Status: DRAFT for owner editing (updated 2026-12-22).** This file owns the *text* submitted to App Store
Connect: review notes, age-rating answers and listing copy. The *decisions* behind that text belong
to the ADRs, which are linked here rather than repeated:

- [ADR-0003 Amendment 6](../adr/0003-extension-substrate.md): no built-in or bundled
  Source, and no default, suggested or linked repository.
- [ADR-0022](../adr/0022-no-adult-source-in-the-release-build.md) Amendment 2: the declared-age
  gate for `mixed` / `adultOnly` installs.
- [ADR-0003 Amendment 9](../adr/0003-extension-substrate.md): a Source may have the app report
  its page-image loads to that Source's operator.
- [ADR-0025](../adr/0025-local-files-as-a-source.md) and the
  [local import spec](../superpowers/specs/2026-09-22-local-import-design.md): the first-run
  purpose is importing CBZ/ZIP/CBR/RAR/EPUB/PDF.
- [ADR-0029 Amendment 1](../adr/0029-a-readers-own-server-is-a-compiled-source.md#amendment-1--slice-2-owner-answers-2026-12-14):
  server wording and the App Review demo-server decision. Server copy below is for the release
  that includes server support; check it against that build before submission.

**Supersedes** the "App Store answers" bullets in ADR-0022 Amendment 2. Those were written for a
build with two content sources; ADR-0022 Amendment 5 points here. Guideline, age-rating, export and
screenshot text was checked again on 2026-12-22 against
<https://developer.apple.com/app-store/review/guidelines/> and
<https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/>.

Placeholders are in `[[double brackets]]`.

---

## 1. App Review notes

> Etoki is a reader for comics and manga the user already has. It ships with no content. It
> does not host content, and it does not link to, suggest or preinstall any content service.
>
> **How to test (no account needed):**
> 1. Download the sample file from [[URL to sample CBZ, our own original art, supplied by the
>    owner]] and save it to Files. It is also attached to this submission as [[filename]].
> 2. Launch Etoki. The first screen explains that the app does not provide content and offers
>    **Import from Files**.
> 3. Choose the sample file. It appears in Library; tap it to read. Try paged and vertical modes,
>    right-to-left, pinch zoom (paged modes), and read/unread marks. ZIP, CBR, RAR, image-based EPUB and PDF files
>    import the same way. Password-protected and multi-volume archives, copy-protected EPUBs and text EPUBs are refused
>    with a message.
> 4. Optional: in Settings, choose a watched folder in Files. New comics in that folder are imported when the app opens.
> 5. Optional: add the Continue Reading or New Chapters widget to the Home Screen.
>
> **Optional: your own server.** Settings can connect to a user's own OPDS server, such as Komga or Kavita. Demo server
> with public-domain books: [[address, user name and password; owner decision, hosting still open]]. The local-network
> permission and the plain-HTTP allowance exist only for servers on the user's own network, and the app asks before
> it uses plain HTTP.
>
> **Optional: MyAnimeList.** Settings offers sign-in to an existing MyAnimeList account through the system sign-in sheet.
> It sends finished chapters to that account and is not needed for anything else. Etoki creates no accounts.
> [[Only in a build with an AniList client ID: "AniList works the same way."]]
> [[Demo account, or a line saying why none is given]].
>
> **Optional: repositories.** In Settings › Repositories, a user can add a repository by entering a
> URL they found themselves. A repository lists configuration-backed JavaScript plug-ins. They run
> in a sandboxed JavaScriptCore context with a fixed host API. They return titles, chapters and page addresses; the
> screens and features are all in the app.
> The app ships with no repository and no repository URL, and neither our App Store page nor our
> website lists one. Before any plug-in is installed, the app says what it will receive (searches, the titles the
> user opens, and titles from the library that the app looks up there), and the user confirms or cancels.
> Each plug-in declares a content class. Installing one declared as containing
> adult titles, or as adult throughout, requires the user to confirm they are 18 or older (a
> declared-age gate); if they decline, nothing is installed. Even after that, adult titles stay
> hidden until the user turns on "Show adult content" in Settings, which is off by default.
>
> **Reporting a problem.** Settings › About and every installed plug-in's row have a **Report a problem** link. It
> opens an email to the developer that the user can read before sending. From a plug-in's row, the draft
> names that plug-in. On a device with no mail account, the app shows the address and the text to copy.
>
> Updates to installed plug-ins from signed repositories can install automatically; updates that need
> the user's approval wait in Settings.
>
> A plug-in may ask the app to report how its page images loaded, to an address the plug-in names. The user is told
> before it is installed. Each report holds the image address, whether the download succeeded,
> whether it came from a cache, its size and its load time. Reports carry no cookies and
> no account or device identifier. The app sends none unless an installed plug-in asks for them.
>
> No account is needed to import and read local files. There are no purchases or ads. Contact:
> [[name, email, phone]].

Notes on the text:

- It does not volunteer guideline numbers. That instruction comes from ADR-0022 Amendment 2 and is
  kept.
- **No test repository is given to App Review (owner decision 3, 2026-09-24).** Handing Apple a
  URL cuts against "the app ships and suggests no repository", and local import is the path
  reviewers are meant to test. If a reviewer asks to see plug-ins working, create a repository with
  only owned sample content then — never the first-party engines repository (ADR-0003 A6).
- **No demo MyAnimeList account exists yet.** Guideline 2.1(a) asks for demo account details when an app has a login,
  or an explanation. The login is optional and belongs to another company, so the notes can say that; a spare account
  is safer.
- "Import from Files" and the "does not provide content" line match the empty states in Home and
  Library (rechecked 2026-10-01, after compiled and bundled Sources were removed). Recheck them
  against the release build.

## 2. Age-rating questionnaire

These are the current App Store Connect categories; the resulting tiers are 4+, 9+, 13+, 16+ and
18+. Recommended answers:

| Item | Answer | Reasoning |
|---|---|---|
| Parental Controls | No | The app has none. |
| Age Assurance | **Yes** | Apple defines it as a "mechanism to confirm an individual's age meets the age requirement for accessing specific content". The declared-age gate (ADR-0022 A2) is that mechanism, and 4.7.5 requires one for plug-ins rated above the app. |
| Unrestricted Web Access | No | Apple's definition: "users can navigate to any webpage within the app". The web views are the off-screen extractor and the challenge sheet, which appears only for a site the user's own plug-in requested; both cancel any page load outside the addresses that plug-in declared (`HostBrowser.swift`, `HostBrowserNavigationGuard`). MyAnimeList sign-in uses the system sign-in sheet (`ASWebAuthenticationSession`), which has no address bar. |
| User-Generated Content | No | Apple's definition: "broad distribution of content created by users". Users cannot post or share anything with each other, so guideline 1.2's moderation duties do not apply. |
| Social Media / Messaging and Chat / Advertising | No | The app has none of these. |
| Mature themes, Violence, Sexuality or Nudity (all sub-items) | **See decision 2** | The binary contains none. All content comes from the user's own files, the user's own servers and plug-ins the user installs. |
| Medical/Wellness, Chance-Based Activities | None / No | The app has none of these. |

**Decision 2 (owner, 2026-09-24): target 16+.** Answer each content question accurately for the
release build. If Apple's questionnaire assigns a lower rating, use App Store Connect's
**Override to Higher Age Rating** to select 16+; do not change content answers merely to reach
the target tier.

Checked on 2026-12-22: in Apple's current table, 16+ is also the tier for unrestricted web access, for infrequent
realistic violence and for frequent mature or suggestive themes; frequent sexual content or nudity is 18+. So 16+ fits
what an undeclared plug-in could plausibly show. Apple does not say how to answer for content the user brings, so
"none in the binary, raised to 16+ by us" is our reading, not a rule Apple states.

Reasoning: first-party manga apps rate lower — Shonen Jump, VIZ Manga and MANGA Plus are all
**13+** (checked 2026-09-24), each listing sexual content or nudity as infrequent. But each of
those apps curates every title it carries and so knows its own worst case. Etoki cannot: a
plug-in the reader installs can bring in seinen with graphic violence or nudity without declaring
itself adult, and guideline 4.7 makes the app responsible for what plug-ins offer. 16+ matches
that reach, and matches Paperback. Plug-ins declared `mixed`/`adultOnly` are still behind the
declared-age gate (4.7.5), which covers content above 16+.

## 3. Listing copy

Constraints from ADR-0003 A6: no site names, no "free manga", no copyrighted titles or art.
Guideline 2.3.7 also bars trademarked terms and other apps' names from metadata and subtitles.

**Name:** Etoki: Manga & Comic Reader (27 / 30)

**Subtitle** (owner decision 5, 2026-09-24): `CBZ, ZIP & PDF comic reader` (27 / 30). PDF import
shipped in #235. It states what the app does, which is the 4.2
argument. (Rejected: `Read your comics, your way` — friendly but says nothing a reviewer can test.)

**Keywords** (99 / 100, comma-separated, no spaces):
`cbz,comic,reader,pdf,zip,webtoon,manhwa,manhua,library,offline,import,files,panel,chapter,extension`

**Promotional text** (up to 170 characters):
> Import your CBZ, ZIP, CBR, RAR, image-based EPUB and PDF comics from Files and read them in a reader built for manga:
> right-to-left, vertical scroll and smooth zoom.

**Description:**

> Etoki is a reader for the comics and manga you already own.
>
> Import CBZ, ZIP, CBR, RAR, image-based EPUB and PDF files from the Files app. Etoki arranges them into a library with
> covers, chapters and your reading progress.
>
> Read from your own OPDS servers such as Komga and Kavita. Choose a folder in Files and Etoki imports new comics from
> it. See what you are reading, and new chapters, in Home Screen widgets.
>
> READ THE WAY THE BOOK WAS MADE
> • Right-to-left, left-to-right and vertical scroll modes
> • Smooth pinch-to-zoom and panning in the paged modes
> • Chapters detected from folders inside an archive
>
> KEEP TRACK
> • Remembers your page in every chapter
> • Mark chapters read or unread, one at a time or in bulk
> • Unread counts across your library
>
> EXTEND IT YOURSELF
> • Advanced users can add plug-in repositories by URL. Etoki does not provide, host or
>   recommend any repository or content.
> • Etoki can automatically check signed repositories and install eligible Source updates without a
>   tap. Updates that need your approval wait in Settings.
>
> PRIVATE BY DESIGN
> • Imported files stay on your device. No account required to read them. No ads.
> • A plug-in you install may have the app send page-loading statistics to an address it
>   names. They include no account or device identifier.
>
> Etoki does not provide or host content. You are responsible for having the rights to what
> you read.

Before submitting, check every bullet against the release build — **this is a checklist, not
copy to paste.** Rechecked against `main` on 2026-10-01: every bullet above holds. Zoom is paged
modes only — the vertical reader has none — so that bullet no longer says "every page".

**Shipped but not yet claimed (owner's call whether to add):**

> • Each title remembers its own reading direction *(#307; under READ THE WAY THE BOOK WAS MADE)*
> • Reads ComicInfo metadata and groups volumes into a series *(#291, #299)*
> • Open CBZ files straight from Files or another app *(#294)*
> • Two pages side by side in landscape, and an option to crop empty borders
> • Turn pages from the sides or with a slider, on a paper, black or white background
> • Find covers, authors and similar titles for your own files, if you allow the lookup
> • Search, sort and filter your library
> • Back up your library to one file and restore it
> • Private reading, and a lock with Face ID, Touch ID or passcode

No remote content Source is
built in (ADR-0003 Amendment 6), and the app carries no site logos (#551). Check the privacy
line against the privacy label (§5) and #149's policy.

**Screenshots (owner decision, 2026-12-22):** use a mix of our own sample comics and
[Pepper&Carrot](https://www.peppercarrot.com/) by David Revoy. Our samples fill the library covers and are the sample file for App Review.
Pepper&Carrot is for one or two reader shots. It is licensed [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), which allows
commercial use with credit; it is not public domain. Use no other third-party art. Show no site UI.

- Credit, on each screenshot that shows it and in the store description: "Pepper&Carrot by David Revoy, CC BY 4.0, peppercarrot.com". Some
  episodes and translations have more contributors, so check the chosen episode's credits page and its licence before use. Say so if a page was changed (cropping included).
- The credit must not suggest that David Revoy endorses Etoki. Follow his
  [guide to attribution](https://www.davidrevoy.com/article605/best-practices-for-attribution).

Apple requires iPhone screenshots, and 13-inch iPad ones because the app runs on iPad
([specification](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)).

Plan, the same five shots on each device, in this order:

| # | Screen | Shows |
|---|---|---|
| 1 | Reader, paged | the app in use, which guideline 2.3.3 asks for. Pepper&Carrot reads left to right, so a right-to-left shot must use our *Lanterns for the Last Roof* |
| 2 | Library with about eight local titles | covers, progress, unread counts |
| 3 | Title page of an imported series | chapters and read marks |
| 4 | Reader, vertical scroll | the second reading mode |
| 5 | Home Screen with both widgets | Continue Reading and New Chapters |

- iPad: simulator **iPad Pro 13-inch (M5)**, iOS 26.5, portrait, **2064 × 2752**. 2048 × 2732 is also accepted. Smaller
  iPads reuse these.
- Use a new simulator with only the sample files and the chosen Pepper&Carrot episode in it, never the seeded test library: that one shows real titles.
- Shots 1 to 4 can be taken by a script (`simctl io … screenshot`); the widgets have to be placed by hand.
- Art: our eight sample series and their two finished chapters (local branch `store-art-1222`, not pushed), plus the Pepper&Carrot pages, not chosen or downloaded yet.
- **Owner decision, 2026-12-22:** the first release is for iPhone **and** iPad, so both sets are needed. Apple expects an update to keep
  supporting devices the app already supported ([QA1623](https://developer.apple.com/library/archive/qa/qa1623/_index.html)), so iPad support
  cannot easily be dropped later.

## 4. Guideline risk checklist

| Guideline | Risk | Mitigation |
|---|---|---|
| **4.2 Minimum Functionality** ("not particularly useful … adequate utility"); **4.2.2** (not a "content aggregator") | An empty reader looks like a shell whose only use is loading third-party sites. | Local import is the first-run purpose and the path reviewers test. The review notes lead with it and ship a sample file. The description leads with files, not plug-ins. Empty states point to import (ADR-0003 A6 consequences). |
| **5.2.3** ("should not facilitate illegal file sharing or … download media from third-party sources … without explicit authorization") | Plug-ins that fetch and cache chapters from third-party sites can read as facilitating infringement. An offline-download feature would make this worse. | No bundled or built-in Source, and no default or linked repository (A6). No site names and no "free manga" in our copy, and no site logos in the app (#551). The first-run screen and description both state the app provides no content. No sharing or export of plug-in content. Takedown requests are honoured promptly. |
| **5.2.1** (no protected third-party material without permission) | Copyrighted art in screenshots, the sample file or metadata. | Our own art, plus Pepper&Carrot in screenshots only, under CC BY 4.0 and with credit (section 3). The sample file for Review is our own art. Keywords avoid series titles and trademarks (also required by 2.3.7). |
| **1.1.4** (overtly sexual or pornographic material) | Adult plug-ins can be reached from the app. | Adult-rated titles, and Sources that are adult throughout, are hidden by default (ADR-0022 A6). This meets 4.7.5's "age restriction mechanism based on verified or declared age". |
| **1.2 User-Generated Content** | A reviewer classifies repositories as user-generated content and asks for filtering, reporting and blocking. | ADR-0022 A2 judged 1.2 a poor fit because users cannot post or share anything with each other. Answer UGC "No". If Review raises it anyway, the app already has a report link (see 4.7.1); the next fallback is having the installer refuse adult classes (ADR-0022 A2 consequences). |
| **2.5.2** (downloaded code must not add or change features) | Plug-ins are downloaded JavaScript, and signed low-risk updates install without a tap. **This is the biggest review risk.** | They run in JavaScriptCore behind a fixed host API and return data, not screens. Apple allows plug-ins only under 4.7, so the 4.7 rows below decide this. |
| **4.7.1** (privacy rules; a filter for objectionable material, a way to report content, blocking) | There is an adult filter, a "Report a problem" email link, and a Source can be disabled or removed. There are no user accounts or posts, so there is nobody to block. | The link is in Settings › About and on each Source's row. Reports arrive by email, so the owner has to read that inbox and answer in good time. |
| **4.7.2** (no native APIs exposed to plug-ins without Apple's permission) | The host API gives plug-ins network requests, a web view and HTML parsing, through the app. | Our reading is that a fixed, limited API is not "exposing native platform APIs". Apple may disagree. |
| **4.7.3** (consent before sharing data with a plug-in) | Plug-ins receive searches, the titles opened, and library titles the app looks up. | Every install shows a sheet that says so, with a confirm button (ADR-0003 Amendment 18). Reports, open addresses and Referer are disclosed on the same sheet. Consent is asked once per install, not each time; Apple may read "each instance" more strictly. |
| **4.7.4** (index of the software offered, with universal links) | The app offers no plug-ins of its own, so there is nothing to index. A reviewer may still ask. | The notes say the app ships and suggests no repository. |
| **4.7.5** (identify software above the app's rating; age gate) | Adult plug-ins. | Each plug-in declares its class; adult ones need the declared-age gate. |

**Owner decision, 2026-12-22: plug-ins are in version 1.** If Review rejects them, the fallback is local files plus the user's own
servers, with repositories switched off and brought back later. That would remove every 2.5.2 and 4.7 row. Nothing in the app does it today.

## 5. Privacy label

`Etoki/PrivacyInfo.xcprivacy` declares optional MyAnimeList sync (#149; AniList sync sends the same kinds of data), image-load
reports, and usage analytics (below). Reports (ADR-0003 Amendment 9) are the second way data leaves the device, and the
amendment requires the label to describe them.

- **What is sent.** One report per page image downloaded from an origin the installed Source
  named. It contains the image URL, `success`, `cached`, `bytes` and `duration`, and nothing else
  ([design §4](../superpowers/specs/2026-09-28-image-load-reports-design.md)). It is sent without
  cookies and without an account or device identifier. The recipient is the address
  the Source declares, never the developer.
- **Declared (owner decision, 2026-09-28).** Apple counts data sent to the developer or to
  third-party partners, and a Source's operator is neither: the reader chose to add it. Declaring
  it anyway is the conservative choice, and the owner took it.
- **Answer:** Diagnostics › Performance Data, **not linked** to the user, **not used for
  tracking**, purpose App Functionality. It is in `PrivacyInfo.xcprivacy`.
- The image URL names the chapter being read, which is Usage Data › Product Interaction. The
  manifest already declares Product Interaction, as linked, for MyAnimeList sync. That stricter
  entry covers it, and a data type can appear only once.
- **In-app text** is the install acknowledgement sheet ([ADR-0003 Amendment 10](../adr/0003-extension-substrate.md)).
  The sheet appears when a Source that declares reports is installed, and when an update adds
  reports. It names the reports and what they contain.
- Recheck all of this against the build that ships Host API 1.3. The reader wiring has shipped
  (#275–#281); no report is sent until an installed Source declares
  `network.imageLoadReports`. The published MangaDex engine does since 2026-10-05 (#341).

### Usage analytics

Analytics is the third way data leaves the device, and the only one whose recipient is the developer. The design
is [`2026-11-09-analytics-design.md`](../superpowers/specs/2026-11-09-analytics-design.md); §8 there gives the
reasoning, and Amendment 3 records the slice-2 build.

- **What is sent.** It is sent only after the reader agrees on the first-launch card or in Settings › Privacy, in
  every region. It goes to the developer's own Cloudflare Worker. Each event carries a random install id, a UTC day,
  the app version, a format version and one event from a closed list: titles saved, removed or finished, by MyAnimeList and AniList
  number only; responses to recommendations; and feature-use counts. It never carries titles, search text, Source
  ids, anything about local files except a rough count per import, or anything about adult titles. The server stores no IP address or user agent,
  and keeps raw events for 12 months. Deleted events stay in the database's restore history for up to 30 days more, as the
  [privacy policy](privacy-policy.md) says.
- **Answers.**
  - Identifiers › **Device ID**: **linked**, **not used for tracking**, purpose **Analytics**. The random install id
    is the conservative fit for Apple's "other device-level ID". It is linked because a persistent id with a usage
    history is personal data under the GDPR, and Apple counts that as linked.
  - Usage Data › **Product Interaction**: add purpose **Analytics** to the existing entry, which stays **linked** and
    keeps **App Functionality** for MyAnimeList sync. A data type can appear only once.
  - Everything else is unchanged. Name and User ID are for MyAnimeList only; the analytics id is not a User ID.
    Performance Data is for image-load reports. **Data Used to Track You: none.** `NSPrivacyTracking` stays false
    with no tracking domains, because the data is never used for advertising, sold or shared with data brokers.
- **Privacy policy URL:** <https://eliasmagdaleno.github.io/MangaCarta/privacy/>. Settings › Privacy links to it.
- **Before submitting a build that sends,** the Worker must be deployed with its logging switched off
  (`server/analytics-worker/README.md`). Its D1 location must also be in the policy. A build without `ANALYTICS_HOST`
  sends nothing, and the label then over-declares, which is the safe direction.

## 6. Export compliance

App Store Connect asks about encryption with every build until `ITSAppUsesNonExemptEncryption` is in `Info.plist`. The key
is not there yet, because the answer is the owner's to give. What the code contains, checked on 2026-12-22:

- HTTPS, the Keychain, and CryptoKit for hashes and for checking signatures. All of it is part of iOS. Apple asks for no
  documents for an app limited to that.
- **UnRAR** brings its own AES code, compiled into the app. The app refuses password-protected RAR files, so it
  never decrypts for the user, but the code is there. AES is a standard algorithm. Apple's table asks an app that uses
  a standard algorithm "not provided within the Apple operating system" for a **French encryption declaration, and only
  if the app is sold in France**
  ([table](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption)).

**Owner decision, 2026-12-22:** file the French form. France is not left out, and the RAR package keeps its AES code. The owner files it.
Do not set the key to `false` before the form is settled. Apple makes the developer responsible for a wrong answer.

## 7. Building the upload

Apple accepts only builds made with Xcode 26 or later and the iOS 26 SDK or later (required since 2026-04-28). CI uses Xcode 16.4, so the
upload has to be built on the local Mac.
