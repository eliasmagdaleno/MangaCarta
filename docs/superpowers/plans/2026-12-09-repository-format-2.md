# Repository format 2 — implementation plan

**Date:** 2026-12-09
**Base:** written from `origin/main` at `1051f0b`. Line numbers rechecked at `2576ad5`, after #477,
#478 and #479 merged.
**Design:** [repository format 2](../specs/2026-11-09-repository-format-2-design.md), owner-accepted
2026-11-10. The design owns the behaviour. This plan says how to build it, what has changed since,
and which gaps had to be closed first.
**Status:** owner questions answered 2026-12-09 (section 1). App slices 1–4 are merged (#487, #498,
#508, #528). The engines repository work (section 8) has not started.

**Goal.** The reader adds a signed repository once and confirms its key. After that, low-risk Source
updates arrive on their own. Anything the app would ask the reader about still waits for the reader.

**How.** Verification becomes a type: a format-2 index cannot be parsed without passing the
signature check. Trust is one pure decision function. Consent is one function shared by install,
manual update and automatic update. An update becomes visible through one atomic file write.

**Slices.** Four pull requests, each mergeable alone. Nothing applies automatically until the last
commit of slice 3.

## 1. Owner questions — answered

**Answered by the owner, 2026-12-09: "merge 481, yes to all three".** ADR-0003 Amendment 17 records
the decisions, and the design has a dated amendment for what they change in it.

1. **Add a signed, increasing `sequence` number to the index? Yes, in slice 1.**
   A signature proves who wrote an index, not that it is the latest one. Someone who controls the
   web host but not the key can serve an older index that was validly signed. Installed Sources never
   go backwards, but a reader could be held on an old version, or given an old, broken engine on a
   new install. With `sequence`, the app refuses anything older than it has already accepted. The
   parser rejects unknown keys, so adding this after publication would need a format 3. Slice 1 parses
   the number; slice 2 stores it and refuses an older one.
2. **When a manual update changes a Source's adult class, show the age sheet for format-1
   repositories too? Yes, in slice 3.** Today it does not: a Source can go from general to adult-only
   when the reader taps Update, with no sheet. This is the one exception to "format-1 updates behave
   exactly as before".
3. **When may the live `index.json` switch to format 2? Only once every device the owner supports has
   a build with all four slices.** An older build refuses format 2. Its installed Sources keep working,
   but it can no longer refresh or install. Switching in place is the path the design describes; a
   second URL would need every reader to use Change URL.

## 2. What drifted since the design

| Design says | Now | Plan |
|---|---|---|
| "ADR-0003 Amendment 11" | 11–16 are on main | Use **Amendment 17**. Draft in section 9. |
| Never auto-apply added reports or a changed adult class | Two disclosures were added later: open asset origins (Am. 13) and image Referer (Am. 15, with `covers` in Am. 16) | Derive the rule from one shared consent function (section 5.3) |
| The "existing adult acknowledgement path" covers updates | **It does not.** `needsPolicyAcknowledgement` (`ExtensionInstaller.swift:459`) checks reports, open origins and Referer, never the adult class | The shared function adds it, for both formats (question 2). |
| Pending consent reuses the existing sheet | For an adult class that drops to `none`, that sheet would have no text and the title "Image-load reports" | Slice 3 adds the previous class and its copy |
| Line numbers | Moved | Re-cited below |
| — | Sources can have a reader-chosen language (Am. 14) | No conflict. Nothing asks for consent on a language change: the picker is the reader's own gesture, and an update that drops the chosen language already falls back. |
| — | `mixed` Sources are visible and their adult titles filtered (ADR-0022 A6) | No conflict. `ExtensionSourceRegistrar.swift:81-83` computes visibility from the declaration and the reader's elevation. Adult-class changes are always held, so an automatic update cannot change what is hidden. An unchanged `mixed` class, such as MangaDex, can update automatically. |

**Current locations** (paths in this plan are relative to `MangaCarta/` unless they say otherwise)

| Thing | Where |
|---|---|
| Typed index; parser; size limits | `Models/RepositoryIndex.swift:116-132`; `:145-261`; `:137-140` |
| Records; snapshot; atomic commit; scripts; load | `Services/RepositoryStore.swift:35-93`; `:108-112`; `:174-180`; `:184-218`; `:237-265` |
| Add; refresh and change URL | `Services/ExtensionInstaller.swift:281-320`; `:327-362` |
| Install, with its acknowledgement | `:368-449`, `:384-396` |
| Update, with its acknowledgement | `:506-572`, `:524-536` |
| Staging; listing; script digest check | `:583-598`; `:741-793`; `:806-813` |
| Lifecycle states; `reinstall` | `Services/SourceLifecycleRegistry.swift:71-75`; `:147-156` |
| Transport protocol; fetches; destination policy | `Services/RepositoryTransport.swift:50-56`; `:96-119`; `:125-154` |
| Scheduler | `Services/UpdateScheduler.swift:57-129` |
| Foreground and background hooks | `MangaCartaApp.swift:435` onward |
| Composition: scheduler; extensions | `Services/AppComposition.swift:515-521`; `:675-683`, `:798-830` |
| Acknowledgement sheet model and copy | `Models/RepositorySettingsViewModel.swift:24-55`, `:82-138` |
| Repository manager UI | `Views/SettingsView.swift:383-568` |

**Every path that asks today:** install (`:384`) and manual bundle update (`:524`). Add, refresh,
change URL, enable, launch restore, Treat as adult and the language picker do not ask. "Reconnect
previous library data?" is a separate data-migration prompt and is not a Source disclosure.

## 3. Gaps in the design, and how this plan closes them

**G1. The key is inside the document it verifies.** "Verify before parsing" cannot be literal on
first add or rotation. The app decodes the size-capped bytes to plain JSON, reads only `format` and
`publicKey`, verifies the **original bytes**, and only then runs the index parser. Nothing from an
unverified document reaches the installer, the store or the screen. The JSON decoder already handles
untrusted bytes for format 1, so this adds no new exposure.

**G2. The rotation statement has no signature field.** The design says it is signed but shows three
keys. The plan adds a fourth, `signature`: 64 bytes as unpadded base64url. It is not part of the
signed payload.

**G3. Rejecting reordered or reformatted statements.** A decoded JSON object has no key order to
check. The app rebuilds the canonical payload from the three values and verifies against that. A
signature made over any other ordering, spacing or escaping then fails, which is what the design
wants.

**G4. The `.sig` address when the index URL has a query.** Append `.sig` to the **percent-encoded
path**, keep the query exactly, and drop any fragment:

| Index URL | Signature URL |
|---|---|
| `https://h/p/index.json` | `https://h/p/index.json.sig` |
| `https://h/a%20b/index.json?ref=main&t=a%2Bb#x` | `https://h/a%20b/index.json.sig?ref=main&t=a%2Bb` |
| `https://h/p/` or `https://h` | refused: a signed repository address must name a file |

Appending to the whole string would put `.sig` in the query value and request the index again. The
signature fetch passes the same destination checks, and any redirect is refused.

**G5. Same-version bundles with different bytes.** Installing a second Source from a bundle today
overwrites the shared script if the maintainer changed it without raising the version
(`ExtensionInstaller.swift:421`). The first Source then runs a script its record does not describe.
Slice 3 refuses the install instead, for both formats. This is a fix to existing behaviour and the
PR must say so.

**G6. A Source missing from the new bundle.** A manual update skips the missing Source but still
replaces the script it shares (`:589`). An automatic update must not: if any installed Source of the
bundle is absent from that same bundle in the new index, the bundle is skipped. Manual behaviour is
unchanged.

**G7. Lost-key recovery.** The design says Change URL can add a replacement "under a new UUID", but
Change URL keeps the UUID by definition. The plan keeps that meaning. Change URL to a *different*
address, or remove and re-add, may bind a new key after an explicit trust sheet. Both keep the UUID
and the reader's data.

**G8. Which repositories are checked automatically.** Only active repositories with a bound key, and
only while the switch is on. A format-1 repository is never contacted without a tap, as today. It
discovers format 2 on a manual Refresh.

**G9. Weak public keys.** CryptoKit accepts degenerate Ed25519 keys. Checked while writing this plan:
for the identity point, one fixed signature verifies *any* message. The key parser refuses the known
small-order encodings.

## 4. Security review

| Attack | Handling | Proved by |
|---|---|---|
| **Downgrade to format 1.** The host drops the signature and serves an unsigned index. | Once a key is bound, format 1 is refused on refresh, Change URL, redirect confirmation and re-adding a removed repository. The bound key survives removal and goes away only with Erase data. | `RepositoryTrustTests` (slice 2) |
| **Another repository's signed index, different key** | Bound repository: refused. New add: the sheet shows the typed URL, the index's name and the key. Trusting it pins the *other* maintainer's key, so this host can only mirror that maintainer, never forge. | Same |
| **Replay between two repositories sharing one key** | The signature does not cover a URL, so this would pass. The engines repo rule is one key per repository. The app also refuses to bind a key already bound to another active repository, and points to Change URL. | Same |
| **Replay of an older signed index** | `sequence` lower than the last accepted is refused. Separately, an equal or lower bundle version is never applied. | Same, and `AutomaticSourceUpdateTests` |
| **Freeze: the host keeps serving the current index** | Not detected. An expiry date would break repositories whose maintainer is merely quiet. | Documented |
| **Key swap at the bound URL** | Refused, with no prompt. Change URL to the *same* URL counts as a refresh, so it cannot be used to reach the trust sheet. | `RepositoryTrustTests` |
| **Old key after rotation** | Refused, because the pin moved. | `RepositoryKeyRotationTests` |
| **Two-step rotation** | Refused. The statement must lead directly from the bound key to the index's key. | Same |
| **Index swapped while the trust sheet is open** | The bytes the reader saw are the bytes applied. Nothing is fetched again. The record is re-read after the answer. | `RepositoryTrustTests` |
| **Endless response body during unattended checks** | The repository fetcher has no streaming cap today. Slice 1 caps it at the script limit; `.sig` must be exactly 86 bytes. | `RepositoryIndexSignatureTests` |
| **Unreadable store followed by file cleanup** | An unreadable store loads as empty, so a naive cleanup would delete every script. Cleanup runs only after a successful load. | `ExtensionInstallerRollbackTests` |
| **Stolen key** | Not preventable. The thief can sign updates or a rotation. The rotation notice pauses automatic updates until acknowledged, and the sandbox still limits what an engine can do. | Design section 3 |

### Do the signed bytes survive the trip?

Yes. Checked against the live index on 2026-12-09, read-only:

- GitHub Pages and raw.githubusercontent both returned the 11,800 bytes of the committed git object
  (SHA-256 `e01a309f…2218d8`; git blob `768e8963…`), plain, compressed, and with a query.
- Pages uses gzip when asked. URLSession removes that layer before delivering data, so the signature
  is defined over **the body after HTTP content decoding**, which is the file. The curl check
  confirmed the decoded bytes; slice 1 tests the app's side.
- The app appends received chunks unchanged (`URLSessionDataFetcher.swift:125`) and passes them on
  as `Data`. It must never go through `String`.
- Redirects are refused and caches are bypassed (`RepositoryTransport.swift:73-82`).
- In the engines repo, a checkout or the Pages site builder could still alter files. Section 8 turns
  both off.

Pages caches each file for 10 minutes and caches `index.json` and `index.json.sig` separately. Just
after a release a reader may get one new and one old file. Verification fails, the old listing stays,
and a later check succeeds. The error text should say so.

## 5. Shared design

### 5.1 Signing types (slice 1)

New file `MangaCarta/Models/RepositorySigning.swift`:

```swift
struct RepositoryPublicKey: Hashable, Sendable {
    let encoded: String                    // canonical unpadded base64url, 43 characters
    var fingerprint: String { get }        // SHA-256 of the 32 raw bytes, lowercase hex
    var shortFingerprint: String { get }   // first 8 and last 8 characters
    init?(encoded: String)                 // refuses non-canonical and small-order keys
    func verifies(_ signature: RepositorySignature, over message: Data) -> Bool
}

struct RepositorySignature: Equatable, Sendable {
    init?(encoded: Data)                   // exactly 86 canonical base64url bytes, no newline
    init?(encoded: String)
}

struct RepositoryRotationStatement: Equatable, Sendable {
    let previousKey: RepositoryPublicKey
    let replacement: RepositoryPublicKey
    let reason: String
    var signedPayload: Data { get }        // the design's canonical JSON, rebuilt
}
```

New file `MangaCarta/Models/RepositoryIndexVerifier.swift`:

```swift
/// Evidence that a signature check passed. Only this file can create one.
struct RepositoryIndexSigning: Equatable, Sendable {
    let key: RepositoryPublicKey
    let rotations: [RepositoryRotationStatement]
    let sequence: Int
    fileprivate init(...)
}

struct VerifiedRepositoryDocument: Sendable {
    let json: JSONValue
    let signing: RepositoryIndexSigning
    fileprivate init(...)
}

enum RepositoryIndexVerifier {
    static func declaredFormat(of data: Data) -> Result<Int, RepositoryIndexError>
    static func signatureURL(for indexURL: URL) -> URL?
    static func verify(document: Data, signature: Data)
        -> Result<VerifiedRepositoryDocument, RepositoryIndexError>
}
```

In `RepositoryIndex.swift`:

- `RepositoryIndex` gains `let signing: RepositoryIndexSigning?`, with an explicit initialiser that
  defaults it to `nil`, so existing fixtures still compile.
- `validate(json:indexURL:)` stays format 1 only and still rejects format 2.
- `validate(verified:indexURL:)` is the only way to parse format 2.
- Format-2 root keys: `format`, `name`, `publicKey`, `sequence`, optional `previousKeys`, `bundles`.

`previousKeys` rules, applied the same way on every device: at most 8 entries; exactly the keys
`publicKey`, `replacement`, `reason`, `signature`; no repeated `publicKey`; every `replacement` equals
the index's `publicKey`; `reason` already trimmed, 1–200 Unicode scalars; every signature valid. One
bad entry rejects the index.

New `RepositoryIndexError` cases: `signatureUnavailable`, `malformedSignature`, `invalidSignature`,
`invalidPublicKey(path:)`, `invalidRotation(path:reason:)`, `invalidSequence(path:value:)`,
`addressCannotBeSigned`.

### 5.2 Trust decision (slice 2)

New file `MangaCarta/Models/RepositoryTrustPolicy.swift`, pure and synchronous:

```swift
enum RepositoryTrustGesture: Equatable { case add, refresh, changeURL(sameAddress: Bool) }

enum RepositoryTrustDecision: Equatable {
    case acceptUnsigned
    case accept
    case rotate(from: RepositoryPublicKey)
    case ask(RepositoryTrustReason)
    case refuse(RepositoryTrustRefusal)
}

enum RepositoryTrustReason: Equatable, Sendable {
    case firstAdd, upgradeFromUnsigned
    case changedAddress(previousFingerprint: String)
    case reAdded(previousFingerprint: String)
}

enum RepositoryTrustRefusal: Error, Equatable, Sendable {
    case signatureRequired, unexpectedKey, olderThanAccepted
    case keyInUse(repositoryID: UUID, url: URL)
}
```

| Bound key | Served | Gesture | Decision |
|---|---|---|---|
| none | format 1 | any | accept unsigned |
| none | format 2 | add | ask: first add |
| none | format 2 | refresh, Change URL | ask: upgrade repository security |
| K | **format 1** | **any** | **refuse: signature required** |
| K | format 2, key K | any | accept |
| K | format 2, key N, valid K→N statement | any | rotate |
| K | format 2, key N, no statement | refresh, Change URL to the same address | refuse: unexpected key |
| K | format 2, key N, no statement | Change URL to another address | ask: changed address |
| K (removed record) | format 2, key N, no statement | add | ask: re-added |

Two checks apply on top:

- Binding any new key first checks `keyInUse`.
- With an unchanged or rotated key, a lower `sequence` is refused. A key accepted through the sheet
  starts a new sequence.

A refresh of a bound repository can only accept, rotate or refuse. **It can never ask**, so a
background check cannot produce a prompt.

### 5.3 Consent: one function for every path (slice 3)

New file `MangaCarta/Models/SourceConsentPolicy.swift`:

```swift
enum SourceDisclosure: String, CaseIterable, Sendable {
    case adultClass, openAssetOrigins, imageReferer, imageLoadReports
}

struct SourceConsentDelta: Equatable, Sendable {
    let asks: Set<SourceDisclosure>    // what a reader-started action shows
    let holds: Set<SourceDisclosure>   // automatic apply needs this empty; contains `asks`
}

enum SourceConsentPolicy {
    static func install(_ new: SourceDeclaration) -> SourceConsentDelta
    static func update(from record: InstalledSourceRecord,
                       to new: SourceDeclaration) -> SourceConsentDelta
}
```

This replaces the condition at `ExtensionInstaller.swift:385-386` and all of
`needsPolicyAcknowledgement`. Each rule is an exhaustive `switch` over `SourceDisclosure`.

| Disclosure | Held from automatic apply | Asked on manual update |
|---|---|---|
| Adult class | any change, in either direction | never today; from slice 3, the same as held (question 2) |
| Open asset origins | off → on | off → on |
| Image Referer | added, or any change to the normalized policy | same |
| Image-load reports | added, or any change to endpoint or origins | added only (Am. 10) |

- **Removing** reports, open origins or a Referer is not held. Amendment 15 already says removal does
  not ask.
- If the installed declaration no longer validates, every disclosure in the new one is held.
- A manual update from a **signed** repository shows the sheet for `holds`, so a held update always
  gets its sheet. A format-1 manual update shows it for `asks`: what it asks today, plus a changed
  adult class.
- `ImageRefererPolicy` is compared as a whole, so `covers` (Am. 16) is covered without naming it.

**Why a future disclosure is covered.** The three paths share this function, and the automatic path
has no access to the prompt at all. `SourceConsentCoverageTests` also lists the stored properties of
`SourceDeclaration` and `NetworkPolicy` through `Mirror` and fails if any is not classified as
*disclosed* or *ordinary*. Adding a declaration field without deciding this turns the suite red.

### 5.4 Saving an update: the record is the journal (slice 3)

The design asks for a journal or backup compared at launch. This plan gives the same guarantee with
less machinery, by naming each script after its own digest:

```text
extension-scripts/<repository uuid>/<bundle id>.<sha256>.js
```

`repositories.json` already names the digest and is already replaced atomically. So the new script is
written beside the old one, unseen, and the single write of `repositories.json` switches the script,
version, declarations and statuses together. There is never a half-applied update to undo.

| App is killed | On next launch |
|---|---|
| while writing the new script | The record still names the old script. Cleanup removes the leftover. |
| after the script, before the record | Same. |
| during the record write | Atomic replace leaves the whole old or whole new file. |
| after the record | The update is complete. The old script is cleaned up. |

Rules:

- `writeScript` flushes the file to disk (`FileHandle.synchronize()`) before renaming it into place.
- `scriptData(for:in:)` checks the bytes against the digest. A mismatch counts as missing, and the
  registrar already leaves such a Source out (`ExtensionSourceRegistrar.swift:76-78`).
- Cleanup is an explicit launch step, not part of `init`, because `InstalledSourceIDMigration` opens
  its own store. It runs only if the store loaded, and deletes an old file only once the file the
  record names has verified.

**Registry step.** It must not be able to fail after the save. `SourceLifecycleRegistry` gains:

```swift
struct Transition { let declaration: SourceDeclaration; let state: State }
struct PreparedBatch { fileprivate init(...) }
func prepare(_ transitions: [Transition]) throws -> PreparedBatch   // validates, changes nothing
func apply(_ batch: PreparedBatch)                                  // cannot fail; one didChange
```

Order, with no suspension point after step 1:

1. Re-check that the repository, bundle and Source records are unchanged since staging. Otherwise
   stop with `changedDuringUpdate`.
2. Prepare the registry batch.
3. Save the records.
4. Apply the batch.
5. Recompute the listing, so a finished update stops being offered.

A refusal at step 1 or 2 has saved nothing, and a failed save leaves the old record in charge. The
design's "restoration itself fails" case therefore cannot arise. A disabled Source stays disabled
without being briefly registered.

### 5.5 Persistence and migration

All new stored properties are optional, so today's `repositories.json` decodes unchanged with
synthesized `Codable`. No rewrite step is needed.

| Type | Added | Slice |
|---|---|---|
| `RepositoryRecord` | `lastSequence: Int?`, `rotationNotices: [KeyRotationNotice]?` | 2 |
| `RepositoryRecord` | `lastAutomaticCheckAt: Date?`, `lastAutomaticError: String?` | 3 |
| `RepositoryStorePersisted`, `Snapshot` | `updateStatuses: [BundleUpdateStatus]?` | 3 |

- `KeyRotationNotice`: old fingerprint, new fingerprint, accepted date, `acknowledged`.
- `BundleUpdateStatus`, one per repository and bundle: offered version, `kind`, disclosures, message,
  `declined`, date. `kind` and disclosures are stored as **strings**. An unknown enum case would make
  an older build treat the whole file as corrupt and quarantine it.
- `boundKey` and `format` already exist. The fingerprint is computed, not stored.
- **Scripts.** If no digest-named file exists, read the old `<bundle id>.js` without checking its
  digest, because G5 means some existing records may be wrong. The next update writes the new name.
- **Older build over newer data.** It ignores unknown fields and drops them on its next save. It does
  not find digest-named scripts, so updated Sources disappear until the newer build returns. Nothing
  else is lost.

## 6. The slices

Shared rules:

- Write each test first and see it fail.
- New app files go in `Models/` or `Services/`, which need no project edit. New files in
  `MangaCartaTests/` and `MangaCartaUITests/` need `xcp add-file` with the matching target. Check
  `git diff --stat` right before `git add`.
- Run on the iPhone 17 Pro simulator, iOS 26.5.
- Mutation manifests go in `docs/superpowers/specs/repository-format-2-slice-N-mutations.json`.
  Paste the table into the PR.
- Make test keys from fixed byte seeds. CryptoKit signatures differ on every call, so verify them;
  never compare signature bytes.

### Slice 1 — Verify and parse

Behaviour does not change: the production transport still accepts only format 1.

**Files**
- Create `Models/RepositorySigning.swift` and `Models/RepositoryIndexVerifier.swift`.
- Modify `Models/RepositoryIndex.swift` and `Services/RepositoryTransport.swift`.
- Create `MangaCartaTests/RepositoryIndexSignatureTests.swift` and
  `MangaCartaTests/RepositoryFormat1CompatibilityTests.swift`.
- Create `MangaCartaTests/__Fixtures__/repository-signing/rotation-vector.json`, found through
  `#filePath`.
- Docs: ADR-0003 Amendment 17; a pointer from sections 6.4 and 9 of the September format design; the
  glossary terms *bound key*, *fingerprint* and *key rotation*.

**Tasks**
- [ ] Commit Amendment 17 first, as the design requires.
- [ ] Add the key, signature and statement types, tested against the vector in section 8.3.
- [ ] Add the verifier and the format-2 parser.
- [ ] Transport: `init(..., supportedFormats: Set<Int> = [1])`. Fetch the index, read its format, and
  for format 2 fetch `signatureURL(for:)`, verify, then parse. Format 1 makes no second request.
- [ ] Cap streamed bytes with `URLSessionDataFetcher(maxResponseBytes:)`. The existing "one byte over
  the script limit" error must stay the same.

| Test | Criterion |
|---|---|
| `testSignedIndexVerifiesOverExactServedBytes` (odd spacing and key order) | 1 |
| `testOneChangedByteAnywhereIsRefused` | 1 |
| `testSignatureFromAnotherKeyIsRefused` | 1 |
| `testMalformedSignaturesAreRefused` (padding, newline, 63 or 65 bytes, standard base64) | 1 |
| `testMissingOrRedirectedSignatureRefusesTheIndex` | 1 |
| `testBadSignatureReportsSignatureNotParserError` (unsigned document that is also invalid) | 1 |
| `testSmallOrderPublicKeysAreRefused` | 1 |
| `testSignatureURLKeepsQueryAndDropsFragment`, `testSignatureURLRefusesDirectoryPath` | 1 |
| `testGzipEncodedResponseVerifiesOverDecodedBytes` (loopback HTTP server through `URLSessionDataFetcher`) | 1 |
| `testOversizedSignatureAndIndexBodiesAreRefused` | 1 |
| `testEveryFormat2RootKeyRuleNamesItsPath` | 1 |
| `testFormat1MakesOneRequestAndHasNoSigning` | 2 |
| `testRecordsWrittenByTheCurrentBuildStillDecode` (checked-in JSON) | 2 |
| `testDefaultTransportStillRefusesFormat2` (slice 2 reverses this) | 2 |

**Mutations:** verify re-encoded JSON instead of the received bytes; always return true from
`verifies`; parse before verifying; accept non-canonical base64; drop the small-order check; append
`.sig` after the query; drop the query; accept a redirected signature; remove the byte cap; swap two
keys in the rotation payload.

### Slice 2 — Trust, binding and rotation

Signed repositories can be added, and their Sources installed and updated **by tapping**.

**Files**
- Create `Models/RepositoryTrustPolicy.swift` and `Views/Components/RepositoryTrustSheet.swift`.
- Modify `Services/RepositoryStore.swift`, `Services/ExtensionInstaller.swift`,
  `Services/AppComposition.swift`, `Models/RepositorySettingsViewModel.swift`,
  `Views/SettingsView.swift` and `Services/LiveUITestRepositoryInstall.swift`.
- Create `MangaCartaTests/RepositoryTrustTests.swift` and
  `MangaCartaTests/RepositoryKeyRotationTests.swift`.

**Interfaces**

```swift
struct RepositoryTrustRequest: Equatable, Sendable {
    let repositoryName: String
    let url: URL
    let key: RepositoryPublicKey
    let reason: RepositoryTrustReason
}

// ExtensionInstaller.init gains:
confirmTrust: @escaping (RepositoryTrustRequest) async -> Bool = { _ in false }
func acknowledgeKeyRotation(_ repositoryID: UUID) throws

// ExtensionInstallError gains:
case trustDeclined
case trust(RepositoryTrustRefusal)
```

**Tasks**
- [ ] Trust policy as a table-driven test, then the function.
- [ ] Use it in `addRepository` and `applyIndex`. Save key, sequence, format, URL, name and any
  rotation notice in **one** commit.
- [ ] After an answer, re-read the record. Stop if it was removed, re-keyed or added meanwhile.
- [ ] Add a trust handle beside `AdultInstallAcknowledgementHandle`. With no screen attached it
  declines.
- [ ] Trust sheet: name, typed URL, short fingerprint, **Copy full fingerprint**, an explanation that
  MangaCarta has not reviewed the repository, then **Trust this key** and **Cancel**. Closing the
  sheet cancels.
- [ ] Rotation notice on the repository row: both fingerprints, the date, and a dismiss button.
- [ ] Switch production to `supportedFormats: [1, 2]`.
- [ ] Let the debug live-test installer answer the trust prompt. Without this, every live UI test
  breaks on the day the real index switches.

| Test | Criterion |
|---|---|
| `testTrustDecisionTable` (every row of section 5.2) | 3 |
| `testFirstAddPersistsNothingUntilTrusted`, `testDeclinePersistsNothing` | 3 |
| `testDefaultTrustHandlerDeclines` | 3 |
| `testFormat1RepositoryAsksBeforeBindingAndDeclineKeepsListingScriptsAndUUID` | 2, 3 |
| `testBoundRepositoryRefusesFormat1OnRefreshChangeURLAndReAdd` | 3 |
| `testRemovedRepositoryKeepsItsBoundKey` | 3 |
| `testDifferentKeyAtBoundURLIsRefusedWithoutAsking` | 3 |
| `testChangeURLToSameAddressIsNotATrustPrompt` | 3 |
| `testChangeURLToNewAddressWithNewKeyAsks` | 3 |
| `testKeyBoundToAnotherRepositoryIsRefused` | 3 |
| `testOlderSequenceIsRefusedAndEqualIsAccepted` | 3 |
| `testRecordChangedWhileSheetIsOpenAbandonsTheTrust` | 3 |
| `testOneStepRotationMovesPinAndNoticeInOneCommit` | 4 |
| `testRotationSaveFailureKeepsOldPin` | 4 |
| `testUnsignedConflictingBackwardAndTwoHopRotationsAreRefused` | 4 |
| `testOldKeyIndexAfterRotationIsRefused` | 4 |
| `testRotationNoticeSurvivesRelaunchUntilAcknowledged` | 4 |
| `testSharedVectorBytesSignatureAndFingerprints` | 4 |
| `testPayloadSignedWithOtherOrderSpacingOrEscapesIsRefused` | 4 |

**Mutations:** accept format 1 when a key is bound (once per gesture); clear `boundKey` on removal;
treat the same address as a new one; skip `keyInUse`; compare sequence with `<=`; reset the sequence
on rotation; accept a statement whose replacement is not the index key; save the pin without the
notice; default the trust handler to `true`; skip the re-read after the sheet.

### Slice 3 — Transaction and automatic updates

**Files**
- Create `Models/SourceConsentPolicy.swift` and `Services/RepositoryUpdateCoordinator.swift`.
- Modify `Services/RepositoryStore.swift`, `Services/SourceLifecycleRegistry.swift`,
  `Services/ExtensionInstaller.swift`, `Services/ExtensionSourceRegistrar.swift`,
  `Services/UpdateScheduler.swift`, `Services/UpdateTuning.swift`, `Services/AppComposition.swift`,
  `MangaCartaApp.swift`, `Models/RepositorySettingsViewModel.swift` and `Views/SettingsView.swift`.
- Create `ExtensionInstallerRollbackTests.swift`, `SourceConsentCoverageTests.swift`,
  `AutomaticSourceUpdateTests.swift` and `AutomaticSourceUpdateConsentTests.swift` in
  `MangaCartaTests/`. Extend `UpdateSchedulerTests`.
- Update existing tests that name the script path or use a made-up digest:
  `ExtensionInstallerTests.swift:1228`, `ExtensionSourceTests.swift:1069`, and
  `BundledWeebCentralCutoverTests.swift:44` and `:250`.

**Interfaces**

```swift
enum AutomaticUpdateResult: Equatable {
    case applied(version: Int)
    case needsApproval(Set<SourceDisclosure>)
    case skipped(AutomaticUpdateSkip)   // notSigned, keyNoticePending, notNewer, sourceMissing, busy
    case failed(String)
}

// ExtensionInstaller
func applyAutomaticUpdate(_ bundleId: String, in repositoryID: UUID) async -> AutomaticUpdateResult

@MainActor final class RepositoryUpdateCoordinator {
    init(installer: ExtensionInstaller, isEnabled: @escaping () -> Bool,
         now: @escaping () -> Date = Date.init)
    func run(deadline: Date?) async
    func startForeground()
    func stopForeground()
}
```

**An update applies automatically only when all of these hold.** They are checked from the index
first, so a held update downloads nothing:

1. The switch is on.
2. The repository is active, has a bound key, and its listing was verified with that key.
3. No rotation notice is waiting.
4. The offered version is greater than the installed one.
5. Every installed Source of the bundle is in that same bundle in the new index.
6. Every declaration validates and passes `updateRule`.
7. `holds` is empty for every Source.
8. No other operation is running on that repository.

Then: fetch the script, check its digest, and follow section 5.4.

**Tasks**
- [ ] Digest-named scripts, legacy fallback, flushed writes and guarded cleanup.
- [ ] Registry `prepare` and `apply`. Move manual `updateBundle` onto the shared transaction.
- [ ] Refuse a same-version bundle with a different digest (G5).
- [ ] Consent policy. Replace both existing conditions. Every existing acknowledgement test must pass
  unedited.
- [ ] Sheet copy for a changed adult class. `AdultInstallAcknowledgement` gains
  `previousClassification`.
- [ ] One operation at a time per repository. The automatic path skips; a tap reports that an update
  is already running.
- [ ] Coordinator. Run repositories one after another, at most once per
  `UpdateTuning.repositoryCheckInterval` (6 hours, the library's fresh window), timed from the last
  **attempt** so a failing repository is not retried on every app switch. Stop on cancellation.
- [ ] Scheduler: `refreshRepositories: @escaping (Date) async -> Void = { _ in }`. Run it after the
  library refresh and its notifications, and only if at least 5 seconds remain. The task's success
  flag keeps its current meaning.
- [ ] The scheduler is built before the extensions (`AppComposition.swift:515` and `:675`). Connect
  them through a weak handle, as `MALDrainHandle` does.
- [ ] App: start on `.active`, stop on `.background` before flushing. Do nothing on `.inactive`.
- [ ] Settings: **Automatically update Sources** (`settings.automaticSourceUpdates`, on when absent).
  Basic row text for pending, failed and updated, with **Review update**. Review refreshes first,
  because listings do not survive a relaunch, then runs the ordinary update with its sheet.
- [ ] Declining keeps the pending row, marked declined. It never prompts by itself.
- [ ] **Last commit:** change `RepositoryUpdateCoordinator.isAvailable` from `false` to `true`.

| Test | Criterion |
|---|---|
| `testSignedHigherVersionAppliesThroughTheScheduler` | 5 |
| `testSkipsFormat1EqualVersionMissingSourceAndSwitchOff` | 2, 5 |
| `testFormat1RepositoryIsNeverContactedAutomatically` | 2 |
| `testKeyNoticePausesAutomaticButNotManualUpdates` | 4, 5 |
| `testDisabledStaysDisabledAndAdultElevationSurvives` | 5 |
| `testCooldownCountsFailedAttempts` | 5 |
| `testBackgroundRunSkipsRepositoriesWithoutTimeLeft` | 5 |
| `testUpdateIsNoLongerOfferedAfterItApplies` | 5 |
| `testEachDisclosureIsHeldAndNeverPrompts` (reports added or changed, open origins, Referer, `covers`, each adult change) | 6 |
| `testHeldUpdateDownloadsNoScript` | 6 |
| `testOneHeldSourceHoldsTheWholeBundle` | 6 |
| `testRepeatedChecksKeepOnePendingItem`, `testDeclineKeepsOldBundleAndPendingItem` | 6 |
| `testAcceptingShowsTheSheetAndApplies` | 6 |
| `testRemovedDisclosureAppliesAutomatically` | 6 |
| `testFormat1ManualUpdateAsksAsBeforePlusAdultClassChange` | 2, 6 |
| `testEveryDeclarationFieldIsClassified` | 6 |
| `testDigestMismatchKeepsEverything`, `testDeclarationRefusalKeepsEverything` | 7 |
| `testSaveFailureKeepsScriptRecordsAndRegistry`, `testRegistryRefusalSavesNothing` | 7 |
| `testRelaunchAtEachKillPoint` (section 5.4 table) | 7 |
| `testUnreadableStoreNeverCleansUpScripts` | 7 |
| `testLegacyScriptPathStillRuns` | 2, 7 |
| `testUninstallDuringDownloadAbandonsTheUpdate` | 7 |
| `testSameVersionWithDifferentScriptIsRefused` | 7 |

**Mutations:** replace each of the eight conditions with `true`, one at a time; replace each
disclosure rule with `false`; compare versions with `>=`; save before preparing the registry; skip
the re-check before saving; skip the digest check on read; clean up when the store failed to load;
time the cooldown from the last success; fetch the script before the consent check; call the prompt
from the automatic path; run repositories before notifications.

### Slice 4 — Accessibility, publication window and release

**Files**
- Modify `Views/SettingsView.swift`, `Views/Components/RepositoryTrustSheet.swift`,
  `Models/RepositorySettingsViewModel.swift`, and the UI-test transport at
  `Services/AppComposition.swift:269`.
- Create `MangaCartaTests/RepositoryPublicationWindowTests.swift` and
  `MangaCartaUITests/RepositoryTrustUITests.swift`.
- Add the UI suite to the hermetic list in `.github/workflows/ci.yml:368-381`. Otherwise CI never
  runs it.
- Docs: the CLAUDE.md "Current state" section; `docs/app-store/privacy-policy.md` (signed
  repositories are checked automatically); `docs/app-store/submission-copy.md` (updates can apply
  without a tap). The owner reviews the App Store text.

**Tasks**
- [ ] Final wording for pending, failed, updated and key-changed states. No state uses color alone.
- [ ] VoiceOver: the fingerprint reads in full; focus goes name, URL, fingerprint, explanation,
  actions. Buttons are at least 44 points.
- [ ] A `-uitest-repository-signed` fixture that signs real bytes with a fixed, debug-only test key.
  No shortcut around the verifier.
- [ ] Engines repo work (section 8) in its own repository.

| Test | Criterion |
|---|---|
| `testNewScriptWithOldIndexFailsClosedThenRecovers` | 8 |
| `testNewIndexWithOldScriptFailsClosedThenRecovers` | 8 |
| `testNewIndexWithOldSignatureFailsClosedThenRecovers` | 8 |
| `testVersionedPathsUpdateDuringTheWindow` | 8 |
| `testTrustSheetLabelsCopyAndDecline` | 9 |
| `testTrustSheetAtLargestTextSizeScrollsAndAccepts` | 9 |
| `testRotationNoticeNamesBothKeysAndDismisses` | 9 |
| `testPendingUpdateOpensTheDisclosureSheet` | 9 |
| `testSignedRepositoryPassesAccessibilityAudit` | 9 |
| Engines-repo script checks (section 8.2) | 10 |

**Mutations:** treat a digest mismatch as success; drop the old listing on failure; label the
fingerprint with only its short form; make the sheet's close action accept; remove the pending text.

## 7. Concurrency and CI

CI builds with Xcode 16.4 and Swift 6.0, in Swift 5 language mode. Local tools are newer, so a local
build proves nothing about CI.

- Do not use isolated conformances, `nonisolated(nonsending)`, `@concurrent` or `Task.immediate`.
  Also avoid `Mutex`, which needs iOS 18.
- Installer, store, registry and coordinator stay `@MainActor`. Keys, signatures, documents and
  policies are `Sendable` values, checked synchronously.
- `@MainActor` default arguments follow the existing pattern: default to `nil`, fill in inside `init`.
- **Every `await` in an update is a point where the reader can act.** That is why the records are
  re-checked, and why nothing suspends between the save and the registry step.
- `acknowledgeAdult` resolves an already open sheet as declined when a second request arrives
  (`RepositorySettingsViewModel.swift:50`). An automatic prompt could cancel the reader's own, which
  is another reason the automatic path has no access to it.
- A background expiry cancels downloads. It cannot interrupt the save, which is synchronous.

## 8. Engines repository

A separate, public repository. Nothing there was changed for this plan. Work there follows that
repository's own commit identity and review.

**Today:** format 1; five bundles; engine URLs on the mutable `main` branch; GitHub's default Pages
build; no workflows, scripts or `.gitattributes`.

### 8.1 Layout

```text
index.json                              format 2
bundles/<bundle id>/<version>/engine.js never edited or deleted after release
scripts/sign-repository-index.swift
scripts/fixtures/rotation-vector.json
.gitattributes                          index.json -text / *.sig -text / *.js -text
.nojekyll
```

- Use relative script URLs, such as `bundles/mangadex-api/5/engine.js`. Index, signature and scripts
  then ship from one host in one deployment.
- Moving a script with the same bytes does not need a new bundle version.
- Keep the old engine paths until no supported build reads the format-1 index.
- Update the README. "Nothing changes on your device until you accept it" stops being true.

### 8.2 Script and workflows

One Swift script using only Foundation and CryptoKit, so it runs on a macOS runner:

| Command | Does |
|---|---|
| `generate-key --out <file>` | Writes the private key with 0600 permissions. Refuses a path inside a git checkout. Prints only the public key and fingerprint. |
| `sign --index <file> --key-file <file>` | Checks format-2 metadata and that the key matches `publicKey`. Signs the file's bytes, writes `.sig` with no newline, then re-reads and verifies both. |
| `verify --index <file>` | Verifies the signature, rotation statements and every script digest. |
| `rotate --old-key-file <file> --replacement <public key> --reason <text>` | Prints one signed `previousKeys` entry. |
| `vector` | Verifies the shared test vector. |

**Pull-request check, with no secrets:** digests match; nothing under `bundles/` was modified or
deleted; changed bundles raised their version; `sequence` rose; the vector verifies; no private key is
tracked; changing one byte after signing makes `verify` fail.

**Release workflow, started by hand, from `main` only:**

1. Run the checks.
2. Write the key to a temporary 0600 file and always delete it.
3. Sign, then verify.
4. Show the fingerprint in the job summary.
5. Deploy `index.json`, `index.json.sig` and `bundles/` as **one** Pages artifact.

This replaces the default Pages build. That build publishes on every push, so each index change would
go live before its signature existed. The signature ships with the deployment and does not need to be
committed.

### 8.3 Shared rotation vector

Checked while writing this plan: CryptoKit made the signature, and Node's separate implementation
produced the same payload bytes and verified it. These keys come from public byte sequences and must
never be used for a real repository.

- Old key seed: bytes `00`–`1f`. New key seed: bytes `20`–`3f`.
- Old public key: `A6EHv_POEL4dcN0Y50vAmWfk1jCbpQ1fHdyGZBJVMbg`
- Old fingerprint: `56475aa75463474c0285df5dbf2bcab73da651358839e9b77481b2eab107708c`
- New public key: `Kay64UG8yvCyLhqU000LxzYeUm0L_hLIl5S8kyKWbdc`
- New fingerprint: `24f6ed6acbfe1009c030d7ca567c33ca4830911498236b5561a6c82abec5de28`
- Payload as UTF-8 text. The reason holds an escaped tab and control character, and an unescaped
  slash and non-ASCII letters:

```text
{"publicKey":"A6EHv_POEL4dcN0Y50vAmWfk1jCbpQ1fHdyGZBJVMbg","replacement":"Kay64UG8yvCyLhqU000LxzYeUm0L_hLIl5S8kyKWbdc","reason":"planned \"rotation\" \\ a/b\té 新\u0001"}
```

- Payload as hex:

```text
7b227075626c69634b6579223a2241364548765f504f454c3464634e3059353076416d57666b316a436270513166486479475a424a564d6267222c227265706c6163656d656e74223a224b61793634554738797643794c6871553030304c787a5965556d304c5f684c496c3553386b794b57626463222c22726561736f6e223a22706c616e6e6564205c22726f746174696f6e5c22205c5c20612f625c74c3a920e696b05c7530303031227d
```

- Signature:
  `NKaa8DOUC2tQfWG-YonqhqXuzx2abtaUn8ANSMjS5a6JjZWFwkl4tniBdbehwvScljnvNohgqMmv6UA-UudrBA`

The hex is the authority. Letters such as `é` can be stored in more than one form, and a text editor
may silently change them.

### 8.4 Only the owner can do these

No agent runs these, sees the private key, or asks for it in a chat.

1. Run `generate-key` in their own terminal, saving outside any repository.
2. Keep an **offline backup**. If the key is lost, no rotation is possible and every reader must trust
   a new key by hand.
3. In the engines repository, create a protected `release` environment limited to `main`, with the
   owner as required reviewer. Store the key there as a secret.
4. Switch that repository's Pages source to GitHub Actions.
5. Compare the fingerprint in the first release summary with the one from step 1, then on a device.
6. Approve each release, and decide when the live index switches (question 3).
7. On rotation: create the new key, sign the statement with the old one, replace the secret, and
   remove the old secret after one background refresh interval plus seven days.

Keep the rotation statement in the index until the next rotation, not for only seven days. It stays
valid after the old secret is gone, so a reader who was away for a month still moves to the new key.
Never use one key for two repositories.

### 8.5 Going live

1. Merge all four app slices and ship the build (question 3).
2. Add the script, checks, layout and release workflow while the index is still format 1.
3. Run the release workflow against a test repository with a throwaway key. Add it on a device, apply
   an automatic update, and rotate the key.
4. Switch the real index to format 2 with bundle versions unchanged. Readers tap Refresh and see
   **Upgrade repository security**.
5. Raise one bundle version and confirm it arrives without a tap.

## 9. ADR-0003 Amendment 17 — draft text

Add this in slice 1, after Amendment 16.

> ## Amendment 17 — signed automatic Source updates (recording decisions of 2026-11-09 and 2026-12-09)
>
> **This records decisions the owner made on 2026-11-09 and signed off on 2026-11-10, and three more
> made on 2026-12-09.** The design is
> [repository format 2](../superpowers/specs/2026-11-09-repository-format-2-design.md), which owns the
> wire format and the mechanics. Its text calls this "Amendment 11"; that number had been used by the
> time it was built.
>
> It changes Amendment 4. Decision 5 deferred signing and said updates are offered, never applied
> automatically. Decision 7 made updates reader-confirmed and index refresh foreground-only. Both
> still hold for format 1.
>
> **Decisions of 2026-11-09**
>
> 1. **Trust is explicit at first add.** A valid signature is not enough. The reader must choose
>    **Trust this key** before anything is saved. The key becomes an attribute of the existing
>    repository UUID, as Amendment 4 decision 2 provided; it is not the repository's identity.
> 2. **Automatic updates are on by default for signed, low-risk format-2 updates.** A per-device
>    **Automatically update Sources** switch turns them off. The existing scheduler and foreground
>    activation drive the checks.
> 3. **The old signing key is kept for a seven-day transition window**, after the new key has been
>    served for at least one normal background refresh interval. The app accepts the old key only for
>    the single signed transition.
>
> **Decisions of 2026-12-09** (owner: "yes to all three")
>
> 4. **A signed index carries an increasing sequence number.** The app refuses an index older than one
>    it has already accepted from that repository. A signature proves who wrote an index, not that it
>    is the latest; without this, a web host that does not hold the key could keep serving an old one.
> 5. **A manual update that changes a Source's adult class shows the age sheet, for format-1
>    repositories too.** Before this, tapping Update could turn a general Source into an adult one
>    without saying so. It is the only change to how format-1 updates behave.
> 6. **The live index switches to format 2 only once every device the owner supports has a build with
>    all four slices of the plan.** An older build refuses format 2: its installed Sources keep
>    working, but it can no longer refresh or install.
>
> **What stays reader-confirmed.** An update that adds image-load reports or changes a Source's adult
> class waits for the existing acknowledgement sheet. Format-1 repositories stay unsigned and
> reader-confirmed.
>
> **Later amendments.** Amendments 13, 15 and 16 were written after this decision. Each already
> requires the reader's acknowledgement before its update is saved: opening asset origins, or adding or
> changing the image Referer policy, including `covers`. An automatic update has no reader present, so
> those updates wait too. This follows from those amendments and is not a new decision. The installer
> derives it from the same consent rule the manual path uses, so a later disclosure is covered the same
> way.
>
> **What signing does not do.** Pinned keys, digest checks, all-or-nothing updates and the rotation
> notice reduce the risk. They do not make a stolen key safe: whoever holds it can sign a malicious
> update or a valid rotation. The notice makes a rotation visible and pauses automatic updates until
> the reader acknowledges it. A signature says who published a Source, not that MangaCarta reviewed it.
>
> **Why on by default.** Security and engine fixes otherwise reach only readers who watch Settings.

## 10. Out of scope

- An Erase data button. The installer supports it, but Settings has no control for it today.
- Showing a permanent redirect after a manual Refresh. Settings ignores it today
  (`RepositorySettingsViewModel.swift:227`). An automatic check records it as an error on the row.
- Clearing cached chapter counts when an update removes the chosen language. The cache expires within
  24 hours, as it does after a manual update.
