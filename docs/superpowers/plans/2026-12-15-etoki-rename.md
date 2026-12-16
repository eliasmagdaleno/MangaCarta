# Plan: rename MangaCarta to Etoki

Status: **approved by the owner on 2026-12-15** ("plan approved"): the order and the App Store name as written here; the GitHub repository keeps its
name. Nothing has been renamed yet. Slices 1 and 2 start after #507, #508 and #510 merge. Each rename PR still needs the owner's merge OK, and the
privacy policy wording needs its own.
Decision: the owner, 2026-12-15, "yes, go with etoki and write the rename plan".
Precedent and reasons for what stays frozen: ADR-0023.

## The name

**Etoki** (絵解き, えとき, "eh-toh-kee"): explaining a picture's meaning, above all Buddhist paintings and picture scrolls. It became a
performers' trade from the late Heian period ([Daijisen](https://kotobank.jp/word/%E7%B5%B5%E8%A7%A3%E3%81%8D-36909)).

Checked 2026-12-15: a USPTO word search for "etoki" found nothing, live or dead. The US and Japanese App Stores and a web search found no app,
company or manga with the name. The nearest is emaqi, a manga app. **Not checked:** sound-alike marks, the Japanese, EU and UK registers, Google
Play, domains. This is a search, not a legal clearance.

## What changes, and what never does

| Thing | Action | Why |
|---|---|---|
| Name on the home screen, in app text, App Store copy, privacy policy | Rename | This is what readers see |
| Target, scheme, Swift module, folders, test targets | Rename, separately | Code only; large and mechanical |
| GitHub repository | Rename last, or not at all | Moves the privacy policy's address (Slice 4) |
| Bundle ID `Elias-Magdaleno.Manga-Reader` (3 targets) | **Keep** | A new ID is a new app: library lost, MAL signed out |
| Background task ID `…Manga-Reader.libraryRefresh` | **Keep** | A mismatch with `Info.plist` crashes at launch |
| `mangareader://oauth/mal` | **Keep** | Registered with MyAnimeList |
| Keychain services (MAL and comic servers) | **Keep** | They follow the bundle ID |
| File types `com.mangacarta.cbz` and `.cbr` | **Keep** | Never shown; changing them risks Files "Open With" |
| Store filenames, `UserDefaults` keys, repository and Host API formats | **Keep** | Saved data and published interfaces |
| Analytics Worker and database names (`mangacarta-analytics`) | **Keep** unless the owner prefers a rename before the first deploy | Internal |
| Accepted ADRs, archived handoffs, old plans and specs | **Keep** | Historical records |

## Slices, one PR each

**Slice 1: what readers see.** Small, and enough on its own to ship the name.
- Set `CFBundleDisplayName` to `Etoki`. The target keeps its name, so nothing else moves.
- Replace the name in app text: install and image-report disclosures, signing-key sheet, import errors, delete confirmations, empty states,
  analytics notice, local-network permission text. `grep -rn MangaCarta MangaCarta --include='*.swift'` is the list; the `MangaCarta-…UITest` folder
  names are not reader text.
- That search misses `MangaCarta/Info.plist`, which also holds text readers can see: the local-network permission message and the file type names
  ("MangaCarta Comic Book ZIP", "MangaCarta Comic Book RAR", "MangaCarta Comic Book"). Rename those descriptions, but keep the identifiers
  `com.mangacarta.cbz` and `.cbr`.
- Keep the `?? "MangaCarta"` fallback in the two Keychain stores (`MALCredentialStore`, `ServerCredentialStore`). It names a Keychain service, not text.
- Update the UI tests that match those sentences, and SpringBoard lookups such as `springboard.icons["MangaCarta"]`.
- Disclosure wording changes only in the name. If a stored consent depends on its text or version, readers must not be asked again: check first.
- Add ADR-0030 (check that the number is free): the app is named Etoki. Amend ADR-0023 to point to it; its frozen list still holds.
- Update `PRODUCT.md`, `README.md`, `DESIGN.md` and `docs/app-store/submission-copy.md`.
- Tests: one unit test that the built app's display name is `Etoki`, and one that the bundle ID, task ID and URL scheme are unchanged. Mutate both.

**Slice 2: privacy policy.** Merging it republishes the live page, so the owner approves the wording by name. Say "Etoki (formerly MangaCarta)" until
the first App Store release. The address does not change. The titles "MangaCarta Privacy Policy" and "MangaCarta" are written into
`.github/workflows/pages.yml`, so change them there too.

**Slice 3: code names.** Target, scheme, module, folders, about 340 files.
- Start only when no feature PR is open: it conflicts with everything. Today that means after #507, #508 and #510.
- Move with `git mv`; change `project.pbxproj`, `ci.yml`, `.swiftlint.yml`, `scripts/`, mutation JSON paths, `@testable import` and `CLAUDE.md`.
- Keep the required check names ("Build & unit tests", "SwiftLint", "Hermetic UI tests"), or merging blocks.
- No behaviour change in this PR. Back up the seeded simulator's container first, since a test run reinstalls the app.

**Slice 4: GitHub repository (optional).** GitHub redirects repository links, but a project's Pages address is expected to move without a redirect:
confirm that in GitHub's docs first. The app links to `eliasmagdaleno.github.io/MangaCarta/privacy/`, so installed builds could lose the policy.
Either leave the repository name alone, or move the policy to its own domain first. The separate engines repository
keeps its address: readers have added it by URL.

## Proof

- Slices 1 and 3: full unit suite, all hermetic UI suites in CI, SwiftLint, mutations above.
- **Upgrade check on a simulator:** install `main`, add a title, read part of a chapter; install the renamed build over it. The library, reading
  position, installed Sources and settings must survive, and the home screen must say Etoki.
- MAL sign-in survives the upgrade, on a device, with the other owner checks at the end.

## Undo

Slices 1 to 3 can each be reverted with one PR, because no saved data or identifier changes. Slice 4 is the only one that is awkward to undo.

## For the owner

1. **App Store name:** recommended "Etoki: Manga & Comic Reader"; home screen "Etoki".
2. **Order:** recommended Slices 1 and 2 after #507, #508 and #510 land, then Slice 3, and leave the repository name alone for now.
3. **Attorney:** recommended before the App Store release, not before Slice 1.
4. **Icon:** the commissioned icon's brief should use the new name before it is sent.
5. **MyAnimeList:** its sign-in page probably shows the name the app was registered under (not checked). Only the owner can check and change it, in
   the MyAnimeList account settings. Change only the name: the client ID and redirect address must stay as they are.
