# What should Etoki add to stand out? (2026-12-26)

Research only. No app code was changed. Every link was checked on **26 December 2026** unless a line says otherwise.

## The short answer

- **Add one small thing before launch:** tell the reader when a chapter is missing between two chapters. Nothing else earns a place before release.
- **Build next, after launch:** let Etoki offer the missing chapter from another Source, then send reading progress back to Komga and Kavita.
- **A warning about our pitch:** "one title, many Sources" is no longer unique. [Suwatte](https://suwatte.app/docs/linked-titles/) does it too, and also combines the chapter lists, which Etoki does not. It reached the US App Store on [28 September 2026](https://apps.apple.com/us/app/suwatte/id6448855813).
- **What still looks unusual in Etoki:** it picks the best Source by itself and lets you overrule it, it can match your own files to the same title, it recommends titles on the device and says why, and it checks plug-in repositories by signature. I did not find these together in another app. That is not proof that none has them.

## How Etoki compares

"?" means I did not find it stated. It does not mean "no". Etoki's column was checked in the code.

| Feature | Etoki | Paperback 0.8.11 | Aidoku 0.9.1 | Suwatte 7.2 | Tachimanga 5.6 | Panels 3.13 | KMReader 7.5 / Komic 1.37 |
|---|---|---|---|---|---|---|---|
| Own files | CBZ, ZIP, CBR, RAR, image EPUB, PDF | ? | CBZ, EPUB | CBZ, CBR, PDF, EPUB, image folders | ZIP, CBZ, EPUB | CBR, CBZ, CB7, TAR, PDF, EPUB | No, server only |
| Own server | OPDS (Komga, Kavita) | Komga | Komga, Kavita, Suwayomi | Komga, Kavita, Suwayomi, OPDS | Komga | OPDS | Komga / Komga and Kavita |
| **Sends progress to the server** | **No** | ? | Yes | Yes | ? | Yes | Yes / Yes |
| Plug-in Sources | Yes, signed repositories | Yes | Yes | Yes | Yes | No | No |
| One title across Sources | Yes, ranked automatically | Yes, by merging | No, [asked for](https://github.com/Aidoku/Aidoku/issues/1146) | Yes, with combined chapters | ? | Not relevant | Not relevant |
| **Warns about a missing chapter** | **No** | No, [request closed](https://github.com/Paperback-iOS/app/issues/293) | ? | ? | ? | ? | ? |
| Chapter downloads | Planned for version 1 | Yes | Yes | Yes | Yes | Yes | Yes |
| Sync between devices | No, after launch | ? | iCloud | iCloud | Own sync | iCloud | Through the server |
| Imports another app's library | No | ? | ? | ? | Tachiyomi backups | ? | Not relevant |
| Recommendations with a reason | Yes, on the device | ? | ? | ? | ? | ? | ? |
| Text on the page | No | No, [request closed](https://github.com/Paperback-iOS/app/issues/669) | Dictionary lookup | ? | ? | Live Text, translation | Translation / ? |
| Panel by panel | No | ? | ? | ? | ? | Yes | Yes / Yes |
| Bookmark a page | No | No, [request closed](https://github.com/Paperback-iOS/app/issues/720) | ? | Yes | Bookmarks (page level not confirmed) | ? | EPUB / ? |
| Reading stats or yearly recap | No | ? | Yes | Yes | Yes | Yes | Yes / ? |

Sources for the table:

- **Paperback:** [App Store](https://apps.apple.com/us/app/id1626613373) (last updated 28 February 2025), [site](https://paperback.moe), and [merged-source requests](https://github.com/Paperback-iOS/app/issues/436). Version 0.9 is still a closed test, according to the [Inkdex FAQ](https://inkdex.github.io/faq). I could not see what 0.9 contains.
- **Aidoku:** [release notes](https://aidoku.app/release-notes/) (0.9.1, 30 November 2026) and [README](https://github.com/Aidoku/Aidoku). The README offers TestFlight, AltStore or a file. An App Store app called [Aidoku - Manga Reader](https://apps.apple.com/us/app/id6822199630) has a seller I could not link to the project.
- **Suwatte:** guides for [servers](https://suwatte.app/docs/servers/), [progress](https://suwatte.app/docs/progress/), [sync](https://suwatte.app/docs/sync/) and [insights](https://suwatte.app/docs/insights/).
- **Tachimanga:** [App Store](https://apps.apple.com/us/app/tachimanga/id6447486175), [backups](https://tachimanga.app/help/guides/backups.html), [sync](https://tachimanga.app/help/guides/sync.html).
- **Panels:** [App Store](https://apps.apple.com/us/app/id1236567663), [Kavita page](https://www.panels.app/kavita-ios-app), [version 3.10](https://www.panels.app/blog/panels-3-10-live-translations-and-more). [Panels 4](https://www.panels.app/panels4) is announced, not out.
- **Server clients:** [KMReader](https://apps.apple.com/us/app/id6755198424), [Komic](https://apps.apple.com/us/app/id6744676973).

**The official apps** (Shonen Jump, MANGA Plus, K MANGA, Crunchyroll Manga) are shops with their own catalogues, so they are not direct rivals. Their reviews do show what annoys readers; see below.

## What readers ask for

App Store pages show only a few chosen reviews (10 at most per app), so I treat those as examples, not counts. Reddit could not be read with my tools, which is a real gap in this study. Upvotes on GitHub trackers are low everywhere, so compare them with each other.

| What they want | Evidence | Strength |
|---|---|---|
| Reading progress that matches their server | Three Panels forum threads: [30 posts](https://community.panels.app/t/1714), [20 posts](https://community.panels.app/t/1610) and [11 posts](https://community.panels.app/t/1677). One person would not renew without it. Another went back to the web page. | **Strong for server owners**, but from 2022 and 2023. Panels then built it. |
| Several Sources behind one title, so a missing chapter can come from another | [Mihon 1837](https://github.com/mihonapp/mihon/issues/1837), 15 upvotes. [Aidoku 1146](https://github.com/Aidoku/Aidoku/issues/1146), November 2026. Mihon is Android only. | **Medium to strong** |
| A warning before skipping a chapter | [Paperback 293](https://github.com/Paperback-iOS/app/issues/293), 3 upvotes, to avoid spoilers. Mihon [already has it](https://github.com/mihonapp/mihon/blob/main/app/src/main/java/eu/kanade/presentation/manga/components/MissingChapterCountListItem.kt). | **Medium** |
| Trackers that also update the app | [Mihon 531](https://github.com/mihonapp/mihon/issues/531), 15 upvotes, and one Tachimanga review (3 December 2026) | **Medium** |
| Sync between devices | [Mihon 1432](https://github.com/mihonapp/mihon/issues/1432), 57 upvotes, its most wanted open request | **Strong.** Already planned after launch. |
| Page bookmarks or notes | [Mihon 1509](https://github.com/mihonapp/mihon/issues/1509) (7), [Paperback 720](https://github.com/Paperback-iOS/app/issues/720) (3), and one review each for Smart Comic Reader and Tachimanga | **Medium** |
| Looking up or translating text | [Paperback 417](https://github.com/Paperback-iOS/app/issues/417) and [669](https://github.com/Paperback-iOS/app/issues/669) (2 each), and one review each for Smart Comic Reader and Tachimanga | **Medium** |
| Bringing a library from another app | [Paperback 883](https://github.com/Paperback-iOS/app/issues/883) (1), [Suwatte 54](https://github.com/Suwatte/Suwatte/issues/54) (2), and a Tachimanga review that praises it | **Weak to medium** |
| Fair prices and complete series in official apps | 9 of the 10 reviews shown for [K MANGA](https://apps.apple.com/us/app/id1637040002) complain about how it charges, mostly its points. Several for [Crunchyroll Manga](https://apps.apple.com/us/app/id6737921252) report incomplete series. | **Clear, but Etoki cannot fix it** |

## The ideas, best first

### 1. Never skip a chapter by accident

- **What the reader gets:** after chapter 10, the page between chapters says "Chapter 11 is not here" instead of just "Next chapter: 12". Later it adds "Source B has it. Read it there."
- **Evidence:** medium for the warning, medium to strong for the second part (see above).
- **Why it sets Etoki apart:** Etoki already knows which Sources hold the same title, and it already downloads each one's chapter list to rank them. It keeps only the count and throws the numbers away (`FulfillmentCoordinator.reconcile`). Keeping the numbers is most of the work. Suwatte can combine lists, but the reader has to link titles and choose a chapter view.
- **Size:** the warning is **small**. The offer from another Source is **medium**.
- **Risk:** low. It only uses Sources the reader added. Some series really do skip numbers, so the words must stay soft. Do not show it for files or servers, where a number may be a volume or just a position.

### 2. Send progress back to Komga and Kavita

- **What the reader gets:** stop on page 12 on the phone, and the server knows. Start on the web, and Etoki opens at the right page.
- **Evidence:** the strongest here, for people with servers. Panels, Suwatte, Aidoku, KMReader and Komic all do it.
- **Why it sets Etoki apart:** on its own it only catches up. The special part is that read marks already belong to the title, so a chapter read on the server could also count in the reader's other Sources.
- **Size:** **medium to large.** A design exists as "slice 6" in [the server design](../superpowers/specs/2026-11-09-komga-opds-source-design.md), section 3.10, for Komga only. Kavita has its own [progress calls](https://github.com/Kareadita/Kavita/blob/develop/openapi.json).
- **Risk:** it writes to the reader's own server, so a bug could damage their progress. Never move them backwards, and test on a real server. Update the privacy text.

### 3. Carry on from your own volumes

- **What the reader gets:** you own volumes 1 to 5 as files. When you finish volume 5, Etoki offers the right next chapter from your server or a Source.
- **Evidence:** weak. I found no direct request. It follows from idea 1 and from what Etoki already has.
- **Why it sets Etoki apart:** Etoki can already match a file to a Source's title and offer to read on there. I found no other app that describes this. Suwatte's guide talks about linking titles from Sources.
- **Size:** **medium to large.** The hard part is knowing which chapters a volume holds. Etoki deliberately does not trust file names for this. A simple start is to ask the reader once: "Which chapter does this volume end on?"
- **Risk:** low for App Review. A wrong guess would mark the wrong chapters read, so the reader should confirm it.

### 4. Bring your library with you

- **What the reader gets:** start with your MyAnimeList list, or a Tachimanga or Mihon backup, instead of an empty app.
- **Evidence:** weak to medium. Tachimanga, [Exia](https://projectexia.com/guides/manga-readers-iphone-ipad/) and [Yomu](https://apps.apple.com/us/app/id6760745234) advertise it, so makers think it wins people over.
- **Why it sets Etoki apart:** other apps need the same plug-in to bring a title back. Etoki identifies the title itself, so it could find it on whatever Source you have. It already does that for MyAnimeList suggestions.
- **Size:** **medium** for MyAnimeList, **large** for other apps' backups.
- **Risk:** backup formats change without notice. Etoki must show unsure matches and never guess. AniList bans using its service [for backup or storage](https://docs.anilist.co/guide/terms-of-use), so read its terms before adding it.

### 5. Text you can use: look up, copy, translate, hear

- **What the reader gets:** press on a word in a page to copy it, look it up or translate it. Later, have the page read aloud.
- **Evidence:** medium for lookup and translation. For blind and low-vision readers I found two AppleVis threads ([one](https://applevis.com/forum/ios-ipados/there-accessible-manga-reader-iphone), [two](https://applevis.com/comment/212071)), but the site blocked me, so I only saw search summaries.
- **Why it sets Etoki apart:** lookup alone does not, because Panels has it. Good VoiceOver reading of a page could. Yomu sells Read Aloud as a paid extra.
- **Size:** **medium** with Apple's own text recognition. **Large** for reading bubbles aloud in the right order.
- **Risk:** keep it on the device and never save translated pages. Not checked: how well Apple's tools read vertical Japanese. Test that before promising anything.

### 6. Bookmark a page, with a note

- **What the reader gets:** mark a favourite page, add a few words, and find it again from the title.
- **Evidence:** medium.
- **Why it sets Etoki apart:** only a little, since Suwatte has page bookmarks. Etoki could keep them with the title when the Source changes, though page numbers can differ between Sources.
- **Size:** **small to medium.** Backup, private reading and merged titles must all handle it.
- **Risk:** low. Save the place, not a copy of the page.

### 7. Two-way tracker sync

- **What the reader gets:** chapters you marked on MyAnimeList from another device also show as read in Etoki.
- **Evidence:** medium.
- **Why it sets Etoki apart:** it does not on its own. It is a cheap partial answer to device sync until iCloud arrives, and it can share work with idea 4.
- **Size:** **medium.**
- **Risk:** a wrong match could mark many chapters read. Ask first and make it easy to undo. The AniList terms apply here too.

### 8. "Where to read it officially"

- **What the reader gets:** a short row on the title page with links to the publisher's own pages.
- **Evidence:** weak. No one asked for it in the places I read. The data exists: AniList lists official sites, and a test query for *Frieren* returned VIZ and others.
- **Why it sets Etoki apart:** I did not see it in the other plug-in readers, and it shows respect for creators.
- **Size:** **small.**
- **Risk:** needs checking first. Outside the US, Apple limits links that lead to [buying digital content](https://developer.apple.com/app-store/review/guidelines/) (3.1.1). It also leans on AniList's terms. Do not assume it would help with App Review.

## My pick

**Before launch: one idea, the small half of idea 1.** The page between chapters already exists, and it already knows both chapter numbers. It is a text change plus one simple rule with tests. It stops a real spoiler, adds no network use and needs no new privacy text.

I looked for a second and found none that clears the bar. Chapter downloads are already a big, risky addition to version 1.

**What should wait, in this order:**

1. The other half of idea 1: offer the missing chapter from another Source.
2. Idea 2: progress for Komga and Kavita. If many early users have servers, do this first.
3. Then idea 3 or 4, depending on whether early users mostly read files or arrive from another app.

**Two things to check, not features:**

- The store text should not lean on "many Sources, one title" as if no one else had it.
- AniList's API is [free for non-commercial use](https://docs.anilist.co/guide/terms-of-use) and bars competing list or tracker services. Check this before Etoki ever charges money.

## Ideas I rejected

- **Panel-by-panel reading:** Panels, Komic, KMReader, YACReader, Smart Comic Reader and Yomu have it. Late and large.
- **Translating whole pages over the bubbles:** Panels, [YACReader](https://apps.apple.com/us/app/id635717885), KMReader, Yomu and Exia do it. Hard to do well.
- **Yearly recap, streaks and goals:** Aidoku, Suwatte, Panels, Tachimanga and KMReader have some of these. Pleasant, but not a reason to switch, and the next recap season is a year away.
- **AI colouring:** one [request](https://github.com/Paperback-iOS/app/issues/891) with no upvotes, and it alters the artist's work.
- **Comments or social features:** needs moderation and accounts, against Etoki's private design.
- **Prose novels:** a second reader to build, in a different kind of app.
- **More file types (CB7, TAR):** little evidence, and each new decoder brings licence and security work.
- **Our own comic shop:** Panels has [one](https://www.panels.app/blog/introducing-to-the-panels-store). That is a business, not a feature.
- **Anything to get past a site's blocks:** ruled out by the brief.

**Already planned for after launch**, so not ranked: iCloud sync, preferred scanlation group, webtoon auto-scroll, image upscaling and more engines. Checked: Aidoku 0.9 added [webtoon auto-scroll](https://aidoku.app/release-notes/), and KMReader lists AI upscaling. iCloud sync has the strongest demand of the five.

## What I could not confirm

- What Reddit and Discord users say. Neither was readable.
- What Paperback 0.9 contains, or when it will be public.
- Anything marked "?" in the table. I used each app's own pages and did not install the apps.
- Whether App Store reviews show a pattern. The full review feed returned nothing, so I only saw the few on each page.
