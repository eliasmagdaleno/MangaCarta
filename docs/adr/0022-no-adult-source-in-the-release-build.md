# ADR-0022 — The release build ships no adult source, and hides the control for one

- **Status:** Accepted (2026-08-31). **Amendment 1 below decides the case this ADR deferred:
  a reader-installed adult Source is reachable, behind the existing gate.**
- **Related:** ADR-0003, ADR-0016

## Context

The app has a third source — an adult one — built and working. It lives only on the local-only
`nhentai` branch and has never been pushed or merged. The gating machinery for it, however,
shipped to `main` long ago as part of extension-system Phase 1: `MangaSource.isNSFW`,
`SourceRegistry.visibleSources(includeAdult:)`, `enforceAdultGating(includeAdult:)`, and a
"Show adult sources" toggle in Settings backed by `settings.showAdultSources`.

Both registered sources declare `isNSFW = false`. So the build that would go to review today
already contains a Settings switch that changes nothing observable.

The first submission of an unknown app is the point of maximum review scrutiny and minimum
accumulated goodwill. Adult content is not forbidden on the App Store, but it is the single
largest review risk this app carries, and it is a risk taken on behalf of a source that is not
on the critical path for anything: Phases 2–5 are the extension system, and once that ships an
adult source is something a reader installs rather than something the app ships.

The decision is worth making **now** rather than at submission, because the cost being avoided
is entanglement. Every subsequent phase that treats the adult source as present — a theme
engine that assumes it, a repo listing that includes it, a test fixture that registers it — makes
removal more expensive. That accrues whether or not anyone has touched the code, which is exactly
the kind of cost a written decision made early is for.

## Decision

**The release build registers no source whose `isNSFW` is true.**

Enforced by *not merging* — the `nhentai` branch stays local-only, as it always has. No build
configuration, no compile-time flag, no release-only exclusion path.

**And Settings hides the "Show adult sources" toggle while no registered source declares
`isNSFW`.** A control that changes nothing is worse than no control: it invites a reviewer to go
looking for the behaviour it is supposed to gate, which is the exact attention this decision
exists to avoid, and it is equally confusing to a reader who flips it and sees nothing happen.
The toggle's stored preference is untouched — hiding the control does not clear it — so a build
that registers an adult source shows the switch again with its previous value intact.

## Alternatives considered

**Ship it gated behind the existing opt-in.** The machinery is real and the content is behind a
default-off switch. Rejected: a default-off switch is not a defence at review time, since a
reviewer's job is to find what is behind it, and the goodwill spent is spent on the submission
that can least afford it.

**A build-configuration exclusion — a release flag that strips adult sources even if one is
registered.** Rejected as a mechanism built to defend against a merge that *is itself* the
decision. It is cheaper not to merge than to build a machine that survives merging by mistake,
and the machine would need its own tests and its own maintenance through Phases 2–5.

**Leave the toggle visible.** Rejected for the reason in the Decision. It was left visible only
because nothing prompted a look at it once the adult source moved to a private branch.

## Consequences

- The public release ships MangaDex and WeebCentral. Nothing else changes about them.
- **The gating machinery stays.** `isNSFW`, `visibleSources(includeAdult:)` and
  `enforceAdultGating(includeAdult:)` are not deleted, and they keep their tests. This decision
  reverses by registering a source — it does not require rebuilding what would then be needed.
- Once the extension system ships, an adult source becomes a thing a reader installs. That is a
  different decision, about what the installer permits and what a repo may list, and it should be
  made in that context rather than inherited from this one. Expect to revisit this at Phase 4.
- Anyone reading `SettingsView` will find a toggle rendered conditionally for a reason that is
  not local to the file. The condition cites this ADR.

## Amendment 1 — a reader-installed adult Source is reachable, behind the existing gate (2026-09-11)

The decision above stands: the release build registers no source whose `isNSFW` is true, enforced
by not merging the `nhentai` branch. This amendment answers the question the Consequences section
deferred to Phase 4 — "an adult source becomes a thing a reader installs. That is a different
decision" — now that the repository format exists to install one.

### Context

The original decision is about what is *in the build* at review time. A Source a reader installs
from a repository they added is not in the build; it is a declaration record and an engine script
fetched after the fact, interpreted under the Host API, and it declares its own classification
(`adult: none | mixed | adultOnly`, fail-closed — see ADR-0003 Amendment 2). So the original ADR
does not decide this case and must not be read as if it did. The choice was between refusing such
declarations at install and accepting them behind the gate the original decision deliberately kept.
It is a product call with App Review consequences, and it was the user's; the design presented
both options with a recommendation, and the user chose the recommended one.

### Decision

**A `mixed` or `adultOnly` declaration installs like any other Source, behind the existing
default-off "Show adult sources" gate, with a one-time acknowledgement at install.** The
acknowledgement names the Source, its repository and its class; declining ends the install with
nothing persisted. The mechanics are in the repository format design's "Adult Sources" section.

What the original decision's gating machinery was kept *for* is exactly this. `isNSFW`,
`visibleSources(includeAdult:)` and `enforceAdultGating(includeAdult:)` were retained "because
this decision reverses by registering a source"; an installed Source is one, registered by the
reader rather than the build. The toggle's conditional visibility also carries over unchanged: at
review time nothing adult is registered, so the toggle is hidden by the rule already in place, and
a reviewer sees no adult control unless they add a repository that carries an adult Source. The
argument the original ADR made against shipping gated content — "a default-off switch is not a
defence, since a reviewer's job is to find what is behind it" — does not transfer, because there
is nothing behind the switch in the build a reviewer receives.

### The App Review consequence, stated plainly

If Review reads the app as a browser for adult content the developer does not moderate, the
citations are guidelines 1.1.4 (overtly sexual material) and 1.2 (user-generated and third-party
content without moderation). The defence is that the build ships no such source, no source list,
and no default repository; every adult Source is something a reader chose to add by URL and then
chose to acknowledge. That is the posture Paperback and Aidoku take, and neither is on the App
Store — which is the honest reading of the risk. Two facts make this the right call anyway:
refusing later is a one-line change to the installer, whereas refusing *now* cannot be reversed
without an app update; and refusing would leave the Host API's per-Listing elevation with nothing
to elevate into, so a `none` Source that honestly labels one Listing `erotica` would have that
Listing silently dropped forever.

### Alternatives considered

**Refuse `mixed` and `adultOnly` at install.** The index would still list them, greyed, as not
available in this build; the toggle would never appear. Rejected for the two reasons above: it is
the irreversible direction, and it makes honest per-Listing labelling self-defeating.

**Accept `mixed` but refuse `adultOnly`.** Rejected as a line with no principle behind it: the
gate treats both the same, and a maintainer who wanted through would declare `mixed`.

### Consequences

- The "Show adult sources" toggle becomes reachable by a reader who installs an adult Source, with
  its stored preference intact from before it was hidden — the original decision preserved it for
  this.
- ADR-0003 Amendment 4's Gate 4 decision applies to installed adult Sources: attestation is the
  maintainer's, the trust decision is the reader's, per-Listing elevation is the enforcement, and a
  reader may elevate a Source locally. Nothing here is moderated by the developer, and the
  acknowledgement copy should not imply otherwise.
- The `nhentai` branch is unaffected. It stays local-only; the way for that Source to reach a
  reader's device is now the same as for any other — as a declaration in a repository the reader
  adds — and whether to publish one is a separate decision nobody has made.
- If Review objects, the reversal is the installer refusing the two classes, and this amendment is
  where the reason for that reversal should be recorded as Amendment 2.

## Amendment 2 — submit with installable adult Sources reachable, behind a declared-age gate; and a correction to Amendment 1's premise (2026-09-16)

Amendment 1 decided that a reader-installed adult Source is reachable. It deferred a separate,
dated question — what the app does *at submission* about the App Review exposure it named — to
#171. This amendment records that decision, made by the user on 2026-09-16 on the write-up in
#171, and corrects a factual premise Amendment 1 rested on. Per this repository's rule the
premise is not edited in place; it is corrected here.

### The correction

Amendment 1 says the reader-installs-it posture "is the posture Paperback and Aidoku take, and
neither is on the App Store." **Paperback is on the App Store**, and has been for three years:
`id1626613373`, v0.8.11 dated 2025-02-28, age rating 16+, privacy label "does not collect any
data", described in two sentences as "An Ad-Free Komga client for iOS. Supports an extensive
scripting API using TypeScript/JavaScript to extend the app functionality." Its reviews confirm
that the App Store build is the one in which readers add repositories themselves. Aidoku is not
on the App Store and says no plans for a release have been made. So the honest reading of the
risk is not "nobody with this posture has been approved"; it is that one app with this exact
posture has been approved and has stayed up, positioned as a client for a reader-supplied
service with a scripting seam, shipping no sources. A precedent, not a guarantee.

### Context

The guidelines were re-read from the live page on 2026-09-16. Amendment 1 named 1.1.4 and 1.2.
**1.2 is a poor fit** — it governs user-generated content (posting, reporting, blocking users), and
nothing here is posted. **The rule that fits is 4.7**: "Apps may offer certain software that is not
embedded in the binary, specifically HTML5 and JavaScript mini apps … and plug-ins. You are
responsible for all such software offered in your app." An engine script installed from a
repository is a plug-in not embedded in the binary. Its sub-rules are concrete: 4.7.4 requires "an
index of software and metadata available in your app … universal links that lead to all of the
software offered", and 4.7.5 requires "a way for users to identify software that exceeds the app's
age rating, and … an age restriction mechanism based on verified or declared age." The rule 4.7
is an exception to, 2.5.2, forbids downloading or executing code that changes the app's features
outright.

The load-bearing phrase is "software **offered in** your app". The build ships no default
repository, no source list and no index — ADR-0003 Amendment 4 chose that for its own reasons —
so there is a defensible reading under which the app offers nothing and the reader brings the
software. That is Paperback's position, and it is why 4.7.4 has nothing to attach to in v1.
**Shipping a default repository would change this**; that decision, if it is ever made, reopens
this amendment.

### Decision

**The app is submitted with reader-installed adult Sources reachable as Amendment 1 specifies,
with one mitigation: the install-time acknowledgement for a `mixed` or `adultOnly` Source is a
declared-age gate.** The sheet asks the reader to confirm they are 18 or over; the confirmation is
stored once, on the device; declining ends the install with nothing persisted, as before; and the
"Show adult sources" toggle stays hidden until a confirmed reader has an adult Source registered.
The mechanics are the repository format design's "Adult Sources" section; the term is the
glossary's "declared-age gate".

The App Store answers follow from this and are recorded here so they are decided once:

- **Age rating:** answered honestly on the two shipped sources, expecting 16+/17+ as Paperback's
  16+. "Unrestricted Web Access" is not the lever — the app embeds no navigable browser.
- **Description:** what the app is, in Paperback's register — a reader for MangaDex with an
  extension seam. It names no sites, does not say "any source", and does not mention adult content.
- **Review notes:** state plainly that the build ships two content sources and no extension
  repository; that extensions are configuration-backed sources a reader may add by URL from a
  repository they choose; that each declares its own content class; and that any adult class is
  hidden by default, requires the reader's declared age, and is never listed or recommended by the
  app. Name the gate. Do not volunteer a guideline number.
- **Privacy policy:** names MAL, the fields, retention and revocation, per #149 — same pass.

### Alternatives considered

**Submit as amended with the plain acknowledgement.** Rejected because 4.7.5's wording — "verified
or declared age" — is satisfied by a declared-age question and not by an acknowledgement that
names a class. The gate is a few lines in the sheet Settings builds anyway and turns the weakest
citation into a rule met by construction.

**Refuse `mixed` and `adultOnly` at install for v1.** Rejected again, for Amendment 1's two
reasons — it is the irreversible direction and it makes honest per-Listing elevation
self-defeating — and now for a third: the precedent says the posture can pass, so the cost of
refusing is paid against a risk that is smaller than Amendment 1 believed.

**A verified-age gate.** Rejected: 4.7.5 accepts declared age, verification would need a service
and a data flow the privacy label would have to carry, and the app has no account to bind it to.

### Consequences

- The Phase 4 S5 brief carries the gate; the acknowledgement sheet the repository format design
  §7.1 describes is the gate, not a sibling of it.
- The declared-age confirmation is a per-device preference, stored beside the "Show adult sources"
  preference and cleared with it; it is not a per-Source or per-Repository fact.
- If Review objects anyway, the reversal is unchanged — the installer refusing the two classes —
  and the reason is recorded as Amendment 3.
- #171 closes when this amendment is merged and the S5 brief carries the gate.

## Amendment 3 — a bundled WeebCentral package is not the default repository Amendment 2 guards against (2026-09-21)

Amendment 2 said that shipping a default repository "reopens this amendment". On 2026-09-21 the
user decided WeebCentral ships as a **bundled package** — index, script and declaration as app
bundle resources, installed through the ordinary installer under a fixed app-owned identity,
updated only with app updates ([ADR-0003 Amendment 5](0003-extension-substrate.md#amendment-5--weebcentral-ships-as-a-bundled-package-and-the-compiled-source-goes-2026-09-21)).

This amendment records that **Amendment 2's sentence is about a network repository** — an index the
app fetches and whose Sources it offers to the reader, the "software offered in your app" that
guideline 4.7 reaches — and that a package embedded in the binary is not one. It is app content
under 2.5.2's ordinary rules, exactly as the compiled `WeebCentralSource` was. Nothing in Amendment
2's decision or its App Store answers changes: the build still ships two content sources and no
extension repository, the review notes still say so, and the age rating is still answered on
those two. What changes is only how one of the two is built.

The condition that *would* reopen Amendment 2 is unchanged and restated so it is not lost: an
index the app fetches over the network by default, or a bundled package that offers a `mixed` or
`adultOnly` Source. The reversal Amendment 2 reserved for "if Review objects anyway" is now the
next amendment, not this one.

## Amendment 4 — the release ships no Sources at all (2026-09-22)

Recorded per [ADR-0003 Amendment 6](0003-extension-substrate.md#amendment-6--the-app-store-build-ships-no-built-in-and-no-bundled-source-2026-09-22),
the owner's decision of 2026-09-22 that the App Store build ships no built-in and no bundled content
Source. The earlier text is left as written; this is what it now means.

- **The Consequences line "The public release ships MangaDex and WeebCentral" no longer holds.**
  The public release ships no Source. MangaDex and WeebCentral are installed by the reader from a
  repository they add by URL, like any other Source.
- **Amendment 3 is moot.** It clarified that a bundled WeebCentral package is not a default
  repository; there is no bundled package any more, so there is nothing for it to clarify.
- **Amendment 2's no-default-repository rule is reinforced, not reopened.** The app ships no
  default, suggested or linked repository URL (ADR-0003 Amendment 6, decision 2). The condition
  Amendment 3 restated as the one that would reopen Amendment 2 is further from firing than it was.
- **The original decision holds trivially.** The release build registers no `isNSFW` source,
  because it registers none; the "Show adult sources" toggle stays hidden until a reader installs
  one, and the declared-age gate (Amendment 2) is unchanged.
- **The App Store answers change with it.** Review notes and the age-rating questionnaire can no
  longer be answered on "two content sources"; they are answered on an app that ships none and
  lets the reader add repositories. Whoever prepares the submission rewrites them on that basis.


## Amendment 5 — the App Store answers move to one file, and the app targets 16+ (2026-09-24)

Amendment 2's "App Store answers" were written for a build with two content sources. ADR-0003
Amendment 6 and this ADR's Amendment 4 remove both, so those answers no longer describe the app.
**The App Review notes, age-rating answers and listing copy now live in
[`docs/app-store/submission-copy.md`](../app-store/submission-copy.md)**, which supersedes Amendment
2's answers. This ADR keeps the decisions; that file keeps the text. Amendment 2's declared-age gate
is unchanged and is what that file's Age Assurance answer relies on.

Owner decisions recorded there, 2026-09-24:

1. **Target 16+**, not the ~13+ first proposed. First-party manga apps (Shonen Jump, VIZ Manga,
   MANGA Plus) are 13+, but each curates its catalogue; MangaCarta's plug-ins can bring in content
   that is violent or sexual without declaring itself adult, and guideline 4.7 makes the app
   responsible for it. Content above 16+ stays behind the declared-age gate (4.7.5).
2. **No test repository is given to App Review.** Reviewers test local import; a URL we hand out
   would contradict "no default, suggested or linked repository" (Amendment 2, ADR-0003 A6).
3. **Subtitle states the formats** (`CBZ, ZIP & PDF comic reader`, since PDF import shipped in
   #235), and every listing claim is checked against the release build before submission.

Sample and screenshot art (original or public domain) remains the owner's, and open.


## Amendment 6 — a `mixed` Source is visible; the gate hides adult *titles*, not the Source (2026-09-28)

### Context

Amendments 1 and 2 were written when a `mixed` Source was an edge case. Since ADR-0003 Amendment 6
the app ships no Source, and the one nearly every reader installs first, MangaDex, declares
`mixed`. `ExtensionSourceRegistrar` counts any `adult != none` as `isNSFW`, so a reader who
installs MangaDex and passes the declared-age gate still sees an empty Home until they find "Show
adult sources". The owner hit exactly this in the 2026-09-27 smoke test. The switch was guarding a
reader who had just confirmed their age, and it hid a catalogue whose titles are mostly `safe`.

### Decision

Owner's decision, 2026-09-28. **The switch filters adult-rated titles; it hides a whole Source only
when that Source is adult throughout.**

1. **Whole-Source hiding (`isNSFW`) means `adultOnly`, or a reader's "Treat as adult" elevation.**
   A `mixed` Source is visible whatever the switch says. An elevation is the reader explicitly
   calling the Source adult, so it keeps hiding the whole Source as before.
2. **With the switch off, `erotica` and `pornographic` titles are hidden, from every Source.** This
   applies to a `none` Source too, since a `none` Source may label one Listing `erotica` (the Host
   API's per-Listing elevation, which Amendment 2 defended). `safe` and `suggestive` titles show by
   default: MangaDex treats `suggestive` as general-audience, and hiding it would empty much
   ordinary shonen.
3. **A title with no rating is hidden when it comes from a `mixed` Source, and shown when it comes
   from a `none` Source.** "Missing means unknown, never safe" (`Manga.contentRating`); what settles
   an unknown is the Source's own declaration. A `mixed` Source has said it carries adult titles,
   so an unrated one might be one. A `none` Source has vouched for all of its titles.
4. **The filter covers discovery, not what the reader already has.** Home rails, search, tag
   browse, Latest Updates and recommendations are filtered. The Library, history, and new-chapter
   notifications for saved Works are not: turning the switch off never hides something the reader
   saved.
5. **One seam, not one check per view.** The filter is applied where titles leave the registry for
   discovery, so a new discovery surface is filtered without anyone remembering to do it. A
   per-view check is the failure this rules out: one forgotten view leaks.
6. **The switch is renamed "Show adult content".** Its visibility rule is unchanged: it stays
   hidden until a reader who passed the declared-age gate has a `mixed` or `adultOnly` Source
   installed. The declared-age gate at install is unchanged.
7. **The fallback browse Source never picks a whole-Source-hidden Source while the switch is off.**
   If nothing else is eligible, there is no active browse Source. This closes the edge where, with
   only adult Sources installed and the switch off, `SourceRegistry.active` fell back to one anyway.

### Alternatives considered

**Keep hiding every `mixed` Source (Amendments 1–2 as written).** This is the most cautious answer
for App Review, but it makes the app's main Source invisible by default. It also misdescribes a
Source whose titles are mostly `safe`, and the switch adds nothing for a reader who has just
declared their age.

**Ask per Source at install ("show adult titles from this Source?").** This would be the same title
filter with the setting moved to each Source. It adds a stored setting per Source and a harder
install sheet, and gives nothing a v1 reader needs.

### Consequences

- Review notes in `docs/app-store/submission-copy.md` change from "any adult class is hidden by
  default" to "adult-rated titles, and Sources that are adult throughout, are hidden by default".
  Whoever prepares the submission rewrites that answer.
- The filter depends on engines rating their titles honestly. The Host API validator already
  rejects any value outside the four ratings. A `mixed` engine that omits a rating loses that
  title from discovery (point 3), which pushes maintainers to rate titles rather than leave them
  unrated.


## Amendment 7 — three rulings made while building Amendment 6 (2026-09-28)

Amendment 6 left three questions open that came up during implementation. The rulings made there
are recorded here so they do not live only in a handoff:

1. **Notification redaction keeps its pre-A6 meaning.** While the switch is off, a new-chapter
   notification for a saved Work hides its title and details if any of the Work's Listings belongs
   to a `mixed` or `adultOnly` Source (`UpdateNotifier.hidesAdultDetails`, and
   `LibraryRefreshCoordinator`'s `sourceIsAdult`, both test `isNSFW || declaresAdultTitles`). This
   does not contradict A6 point 4. That point says notifications are never *filtered*, and a
   redacted notification is still posted. A notification appears on the lock screen, outside the
   app, so redacting is the cautious default there.
2. **When the switch is on, the fallback browse Source still prefers one that is not hidden.**
   A6 point 7 only rules out picking a hidden Source while the switch is off. It says nothing about
   preferring one when the switch is on. The fallback therefore takes the first browsable Source
   that is not `isNSFW`, and only if there is none does it take a hidden one (`SourceRegistry`,
   `firstBrowsable`). Turning the switch on should reveal more, not change what opens by default.
3. **A feed page that the filter empties ends that feed.** `PagedMangaLoader` treats an empty page
   as the end, so if every title on a page is adult-rated and the switch is off, paging stops there
   even if later pages have titles that would show. This is accepted rather than fixed: fetching
   further pages until one passes the filter has no upper bound against a Source whose catalogue
   is mostly adult. The limit is pinned by `testAFullyFilteredPageEndsTheFeed_acceptedByADR0022A6`,
   so a change to it has to be deliberate.

## Amendment 8 — the adult-content switch applies to the reader's own server (2026-12-14)

Owner's decision, 2026-12-14. **"Show adult content" filters adult titles from a reader's own
server too**, including titles a Suwayomi server proxies from other sites. Amendment 6's rules
apply to server Sources as well; owning the server is no exemption. This supersedes the
outside-the-gate premise in ADR-0029 decision 5 and the Komga design's §3.3 and §10 decision 5.

The design and slice 1 plan define no mechanism for knowing that a server title is adult: the
design's §3.3 specifies `contentRating: nil` and both adult flags as `false`. This amendment sets
the rule; slice 2 must specify how server titles are classified and how the existing gate applies.

### Slice 2 evidence decision (2026-12-14)

The owner chose OPDS evidence only: honor an explicit, documented OPDS adult rating, and
leave unrated titles visible. No recorded Komga, Kavita or Suwayomi feed supplies such evidence,
so this slice classifies none of their recorded entries as adult. Genre labels and descriptions
are not rating evidence. Native-API classifications (Komga ageRating >= 18; Kavita AdultsOnly,
R18+, X18+; Suwayomi Source isNsfw) are deferred to a later slice beside progress integration.

### Komga age-rating decision (2026-12-21)

The owner advances Komga classification from the native-API work deferred in the slice 2
evidence decision above. For series a Komga server returns in search and Latest, with
"Show adult content" off, `metadata.ageRating >= 18` is adult and hidden. A successfully
read rating below 18, or an absent/null rating, is visible. Genres, titles and descriptions
are never used to guess. If the rating cannot be read — network failure, any non-2xx,
response too large, malformed JSON or wrong type — that title is hidden and the reader
is told that some ratings could not be checked; the rest of the list still loads.
With the switch on there are no rating lookups. Kavita, Suwayomi and other OPDS servers
are unchanged and receive no native rating lookups. Library titles and opening by id
are unchanged.

The accepted cost is that a Komga server exposing only its OPDS feed shows nothing in
search and Latest until the switch is on. Komga is recognized by the listing feed's own
Komga author identity. Its exact series-link shape supplies the native rating address, preserving reverse-proxy base paths; a matching
path alone is insufficient evidence of Komga identity. On an identified Komga feed, a
series whose native rating address cannot be built has an unreadable rating and is hidden
with the same notice while the switch is off.
