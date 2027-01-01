<!--
Published at https://eliasmagdaleno.github.io/MangaCarta/privacy/ by .github/workflows/pages.yml
(this comment is stripped). Sources: the analytics design §2, §3, §4, §6, §7 and §10.3
(docs/superpowers/specs/2026-11-09-analytics-design.md, Amendment 2), the MAL label research
(docs/superpowers/research/2026-09-11-issue-149-mal-privacy-label.md) and submission-copy.md §5.
Published 2026-11-15, before analytics slice 2's server exists. When slice 2 deploys it: check that the
D1 database was created with `--jurisdiction eu` (as "Where it goes" says), recheck every claim against that build (in particular Cloudflare
request logging, Workers Logs and Logpush are OFF), and update the effective date.
Merging any change to this file publishes it: set the effective date to the day it merges.
-->

# Etoki Privacy Policy

**Effective:** 26 December 2026

Etoki (formerly MangaCarta) is a manga reader for iPhone and iPad. This policy explains what leaves your device, who receives it,
and how to stop it. Most of what you do in Etoki never leaves your device at all.

## Who is responsible

Etoki is made by **Elias Magdaleno**, who is the controller of the data described in the
"Usage analytics" section. Contact: **eliasrmagdaleno@gmail.com**.

## What stays on your device

Your library, reading history, collections, settings, and any files you import (CBZ, ZIP, CBR, RAR, EPUB, PDF) are stored
on your device. Etoki has no account system of its own and does not copy these to any server of its own.
Deleting the app deletes them. If you back up your device with iCloud or a computer, that backup is Apple's
feature and can include Etoki's data.

The watched folder's name and file list are stored on your device and are never sent.

Chapters you download are stored on your device, with their pages, title, cover and chapter list. They are left out of
device backups and of Etoki's own backup file. You can delete them in Settings, and they are deleted with the app.

If you add an Etoki widget to your Home Screen, the titles, covers and reading progress it shows are copied to a
storage area on your device that only Etoki and its widgets share. Anyone who can see your Home Screen can see
the widget.

## Usage analytics (only if you agree)

Etoki can share a small amount of usage information to improve its recommendations. **Nothing is
recorded or sent until you agree.** The first time you open a version with analytics, a card at the top of
Home asks you:

- In the European Union, the EEA and the United Kingdom, or if your region can't be determined, it asks
  "Help improve recommendations?" with **Share** and **Not now**.
- Everywhere else, it explains what is shared and offers **OK** and **Turn off**. Tapping **OK** is your
  agreement.

Until you tap one of these buttons, nothing is collected. You can turn analytics off at any time in
**Settings › Privacy**, which withdraws your agreement.

### What is sent

Each event contains only:

- a random analytics ID created on your device when you agree (not your Apple ID, not an advertising
  identifier, and not your MyAnimeList account);
- the day it happened (in UTC, with no time of day);
- the app version, and a version number for the format of the event;
- what happened, from a fixed list:
  - **titles you save, remove, or finish a chapter of**, identified only by their public MyAnimeList and
    AniList numbers, with the chapter number when you finish one;
  - **your responses to recommendations** ("Not interested", "More like this") and which recommendation you
    opened, its position in the list and the kind of reason it was shown (for example, a shared tag), by those
    same numbers; how many recommendations were shown that day; and, when you open a title from "More Like This",
    the numbers of both titles;
  - **which features you use**: that the app was opened that day, that the reader was opened and in which
    reading direction, that a search was run (never what you searched for), that a local import finished (as a
    rough count of files: 1, 2–9, or 10+), that a source was installed (only whether it is general, mixed or
    adult — never which source), that analytics was turned on, and when you change one of these settings:
    notifications, MyAnimeList sync, "Show adult content", or the default reading direction.

The server also records the day it received each event.

You can see the events waiting to be sent, and your analytics ID, in **Settings › Privacy › What is sent**.

### What is never sent

Titles or any other text, search queries, file or folder names, anything about the files you import other
than the rough count above, which sources you use, chapter or page details beyond the chapter number above, image addresses, repository
addresses, exact times, your MyAnimeList username or ID, advertising identifiers, contacts, location, or
photos. **Nothing about adult-classified titles is ever sent**, whatever your adult-content setting, and
**nothing about a title you also have as an imported file is ever sent.**

### Why

To improve Etoki's recommendations — by tuning how the app weighs what you've read, and by counting
which titles readers tend to save together — and to understand which features are used.

Analytics is **not used for advertising, not sold, and not shared with data brokers.** It is not combined
with data from other companies' apps or websites.

Shared recommendations are built only from counts across at least 20 different analytics IDs. These counts
contain no analytics IDs. If you have agreed to analytics, the app downloads the list of these counts about once
a week and matches it to your library **on your device**. The download request contains nothing about you or your
library. If you have not agreed, the app does not download it.

### Where it goes

Events are sent in batches to a server run for Etoki on **Cloudflare** (Cloudflare, Inc., a US company).
**Your IP address is not stored.** The server reads only the event contents and the check described below, and
Cloudflare's request logging for this service is switched off.

The database that holds the events is restricted to the **European Union**: it runs and stores its data there, wherever
you live. The server that receives the events and passes them to the database can run in any country where Cloudflare
operates.

To help show that events come from a genuine copy of Etoki, the app may use Apple's **App Attest** service. If you have
agreed to analytics, your device creates a key for your analytics ID and asks Apple to confirm it. Etoki's server
stores the public half of that key, its identifier, a use counter and the day it was last used, together with your
analytics ID. It is not used for anything else.

### How long it is kept

Events are kept for **12 months** and then deleted automatically. An App Attest key is deleted 12 months after it was
last used. The recommendation counts described above
are replaced every day; they contain no identifiers.

**After data is deleted,** at the end of that time or because you asked, it can still be recovered from the database's
restore history for **up to 30 days**. Cloudflare keeps this history so that a database can be repaired after a mistake.
After that it is gone.

### Deleting your data

- **Turning analytics off** stops recording immediately, deletes the events waiting on your device, deletes
  your analytics ID, and asks the server to delete every event and App Attest key stored under that ID. If you're offline, the
  app keeps trying on later launches until the server confirms it.
- **Settings › Privacy › Reset analytics ID** does the same deletion and starts a new ID, without turning
  analytics off.
- **Settings › Privacy › Delete my analytics data** deletes everything as above.
- **Deleting the app does not reach the server.** Events already sent then expire after 12 months. To have
  them deleted sooner, email **eliasrmagdaleno@gmail.com** with your analytics ID (copy it from
  **Settings › Privacy › What is sent** before deleting the app).

The recommendation counts are calculated again every day from the events still stored, so deleted events stop
counting the next day. Copies of the list already downloaded to other devices are replaced within about a week.

Deleted events and keys leave the database when the server confirms the request. They stay in the restore history
described under "How long it is kept" for up to 30 days.

To ask what is stored under your analytics ID, email **eliasrmagdaleno@gmail.com** with the ID.

### Your rights in Europe

If you are in the European Union, the EEA or the United Kingdom, you can:

- ask for access to the analytics data stored about you, and for a copy of it;
- ask for it to be corrected or deleted;
- withdraw your consent at any time, by turning analytics off in **Settings › Privacy**;
- complain to the data protection authority in your country.

To use the first two, email **eliasrmagdaleno@gmail.com** with your analytics ID (copy it from
**Settings › Privacy › What is sent**). The ID is the only way to find your data: the server does not know your name or
email address. Turning analytics off or resetting the ID deletes the ID from your device, so copy it first if you want a
copy of your data.

### Legal basis

Your consent, in every region. You can withdraw it at any time by turning analytics off.

## MyAnimeList sync (optional)

If you sign in to MyAnimeList in Settings, Etoki sends your reading progress to your MyAnimeList account: when
you finish a chapter, it updates the number of chapters read for that title, and can add a title to your list as
"Reading". **Sync reading progress** and **Automatically add new titles** are both on when you first sign in from the MyAnimeList page; you
can turn off either one in Settings. Etoki also reads your MyAnimeList username, user ID and avatar, to show them in
Settings and to keep your sync tied to the right account.

If you ask Etoki to **import your list**, it reads your MyAnimeList manga list once: titles, your status and the number of
chapters you have read. The list goes from MyAnimeList to your device, not to the developer, and is not kept: Etoki saves only the titles
you choose to add, with their read chapters. To find those titles, Etoki searches for them on the source you pick, so **that source sees
the titles searched for**. Importing changes nothing on MyAnimeList. If you first sign in from the import page, **Sync reading
progress** starts off.

What Etoki sends to MyAnimeList goes there, not to the developer, and is handled under
[MyAnimeList's privacy policy](https://myanimelist.net/about/privacy_policy). Your sign-in tokens are stored
only in your device's Keychain. You can turn sync off or sign out at any time in Settings. Signing out removes the
sign-in from your device; it does not delete anything from your MyAnimeList account.

## AniList sync (optional)

If you sign in to AniList in Settings, the same happens with your AniList account: finishing a chapter updates the
number of chapters read for that title, and can add the title to your list as reading. Both switches are on when you
first sign in, and you can turn off either one. Etoki reads your AniList username, user ID and avatar to show them in
Settings and to keep your sync tied to the right account.

This information goes to AniList, not to the developer, and is handled under
[AniList's privacy policy](https://anilist.co/terms). Your sign-in token is stored only in your device's Keychain.
Signing out removes it from your device; it does not delete anything from your AniList account.

## Sources you install

Etoki comes with no manga content. You add sources from repositories you choose, and the app then
fetches titles, chapters and pages directly from those sites. Those sites receive the requests your device
makes to them, including what you search for and which titles and chapters you open, and they see your IP address.
Downloading a chapter sends that site the same kind of requests as opening it, for every page at once.
They handle this under their own policies. Etoki may keep cookies a site sets, on your device, so that the site keeps
working. Some sources also have Etoki name a fixed website address (a "Referer") when it loads images; the app tells
you when you install one.

When automatic Source updates are enabled, Etoki periodically contacts signed repositories you have added to
check for Source updates and may download and install eligible updates automatically. Updates requiring your
approval remain pending in Settings.

Some sources ask the app to send them a **page-loading report**: for each page image loaded from that
source, whether you read the chapter or download it, the image address, whether it loaded, whether it came from the cache, its size, and how long it took.
These reports go to the address that source names, never to the developer. They are sent without cookies
and without any account or device identifier. The app tells you when a source you install, or an update to
one, sends these reports.

## Your own servers (optional)

You can add your own OPDS server, such as Komga or Kavita. Etoki then connects directly to the address you enter. That
server receives your requests, including searches and the books and pages you open, and your username and password or
key if you enter one. These go to that server only, never to the developer. Your password or key is stored only in your
device's Keychain. If you allow a server on your local network that uses plain HTTP, that connection is not encrypted,
so others on the same network could read it. You can remove a server at any time in Settings.

## Public catalogue data

To show genres, details, scores, reviews and recommendations, Etoki asks MyAnimeList and AniList for public information. To find the right
entry, these requests can contain:

- the names of titles from sources you use;
- MyAnimeList or AniList numbers of titles, including ones you save or read;
- genres and tags that suit what you read.

They do not contain your name, your analytics ID or your whole library or history, but MyAnimeList and AniList see your IP
address, like any website you visit. Titles from your own servers are not looked up. A title you imported as a
file is looked up only if you turn on **Find covers and details**, which searches MyAnimeList for the names of your imported
titles, or if you tap **Match…** on it, which searches MyAnimeList and your installed sources for that name. The files
themselves are never sent.

## Children

Etoki is not directed to children. Its age rating is shown on its App Store page.

## Changes

If this policy changes, the new version will be posted at this address with a new effective date.

## Contact

**Elias Magdaleno** — **eliasrmagdaleno@gmail.com**
