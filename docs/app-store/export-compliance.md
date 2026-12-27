# Export compliance: Apple, the United States and France

**Status: DRAFT for the owner (updated 2026-12-24).** This file owns the export-compliance facts, the encryption list, the answers for App Store Connect
and the draft French form. Not legal advice. **This repository is public: fill in the `[[blanks]]` on the French site, never here.**

Marks used below: **[S1]**–**[S16]** point to a source in section 7. **Our reading** means no official page says it outright.
**Unsure** means the official pages we could read do not settle it. **RAR choice** marks an answer that changes with the open decision in section 3.

## 1. The plan and the short answers

**Owner decision, 2026-12-24:** launch in other countries first, and add France when the French certificate arrives. This replaces the 2026-12-22 decision to
launch with France. **Still open:** what to do with RAR files (section 3).

| | Keep RAR as it is | RAR without its encryption code (recommended) | No RAR in version 1 |
|---|---|---|---|
| Encryption that is not Apple's | AES and three old RAR ciphers | None. Only file checks remain | None |
| Document Apple needs for the first launch | None if Apple accepts "standard". **A US classification (CCATS) if it counts the old ciphers as "proprietary"** [S1] | None [S1] | None [S1] |
| Can CCATS block the first launch? | **Yes, until Apple answers** | No (our reading) | No (our reading) |
| `ITSAppUsesNonExemptEncryption` | Leave it out until Apple answers (section 4) | `NO` | `NO` |
| US self-classification report | Unsure. Sending one is the careful choice (section 4) | The same | The same |
| Document Apple needs to add France | The French certificate [S1] | None [S1] | None [S1] |
| French law when France is added | A declaration, probably | **Unsure** (below) | **Unsure** (below) |
| New build to add France | Plan for one | Not for this reason | Not for this reason |

### Leaving France out, then adding it

- **Before the first submission:** App Store Connect › the app › Pricing and Availability › App Availability › Set Up Availability › Specific Countries or Regions. Leave
  France unticked [S10]. The separate box about future countries is for places the App Store does not serve yet, so it does not add France.
- **Later:** the same page › Manage › Manage Availability, tick France, confirm. Apple says this can be changed "at any time", takes effect immediately and may need
  up to 24 hours to show [S10]. That page asks for no new build or review.
- **With RAR kept as it is**, France also needs an approved document. Apple then gives a code that goes into `Info.plist` [S3], [S4], and a plist can only change in a new build. **Unsure:** whether
  Apple would accept the document for a build already on sale. Plan for a new build.
- An account's country decides which store it uses [S10], so a French account cannot get the app before then.

### French law

France asks the supplier or first importer to declare encryption products before supplying them in France, with some exceptions [S5], [S7], [S11].

- **With UnRAR's AES in the app:** a declaration is probably needed (our reading). No exemption we read fits a comic reader.
- **With only Apple's encryption in the app:** Apple asks for nothing [S1]. **Unsure:** whether French law still wants a declaration, because the app still uses iOS for private
  connections and saved passwords. ANSSI's pages do not mention apps that use only the phone's own encryption. ANSSI answers questions at
  controle@ssi.gouv.fr [S5]. Waiting for the certificate, as decided, is the careful path in every case.

| Question about the form | Answer |
|---|---|
| Who files it? | The supplier or first importer [S5], [S6], [S11]. A private individual can file [S6]. Our reading: the developer is the supplier, not Apple. |
| How? | Online, at [demarche.numerique.gouv.fr][S5], with FranceConnect or an account on that site [S5]. |
| What is attached? | A product brochure, a technical brochure, and a signed statement made from the form's own template, each under 200 MB. A company filing for the first time adds a company presentation and a registration extract [S6]. |
| Is there a fee? | **Unsure.** No page we read mentions one. |
| How long does it take? | File at least **one month before** release in France. If papers are missing, the month restarts when they arrive. If the agency says nothing for a month, the release is allowed [S7]. Silence gives no file to upload, though. **Unsure:** how fast the certificate arrives. If Apple needs it, Apple then takes about two business days [S3]. |
| Which language? | **Unsure.** The answers below are in French to be safe. |

## 2. What Etoki contains

Read from the code on `main` at ed969b3e, 2026-12-24, and again on 2026-12-26 with the December sprint (PR 582, 613376ef). The sprint adds no encryption
of its own and no package: AniList tokens go in the same Keychain, server ids use SHA-256, and the app lock asks iOS for Face ID, Touch ID or the passcode. Backup files are not encrypted.

### Done by Apple's system (iOS)

| What | Algorithm | Where | Used for |
|---|---|---|---|
| HTTPS (`URLSession`) and the web view (`WKWebView`) | TLS. By default ECDHE with AES-128 or AES-256 in GCM mode; TLS 1.3, with X25519MLKEM768 on iOS 26 and later for URLSession [S8]. iOS and the server choose the exact set | All network code, for example `Etoki/Services/HostHTTPClient.swift`, `HostBrowser.swift`, `ServerTransport.swift`, `ImageCache.swift`, `AnalyticsTransport.swift` | Confidentiality, integrity and server authentication in transit |
| Keychain | AES-256-GCM [S9] | `MALCredentialStore.swift` (AniList too), `ServerCredentialStore.swift` | Stores MyAnimeList and AniList tokens and the reader's own server passwords |
| File protection | Done by iOS | `HostStorage.swift`, `WidgetSnapshotPublisher.swift` | Protects some saved files until the first unlock |
| CryptoKit signature check | Ed25519 (Curve25519), **checking only** | `Etoki/Models/RepositorySigning.swift` | Checks that a repository index was signed by the key the reader trusted |
| CryptoKit SHA-256 | SHA-256, no key | `RepositorySigning.swift` (key fingerprint), `ExtensionInstaller.swift` and `RepositoryStore.swift` (plug-in script check), `AppAttestClient.swift`, `ImageCache.swift`, `LocalLibraryStore.swift`, `Models/LocalItemRecord.swift`, `ServerStore.swift`, `WidgetSnapshotBuilder.swift` | Integrity checks, fingerprints, file and cache names |
| CryptoKit SHA-1 | SHA-1, no key | `HostBrowser.swift` | Makes a stable id for each plug-in's web storage. Not a security function |
| App Attest (`DCAppAttestService`) | ECDSA with SHA-256, P-256 key created and kept by iOS | `AppAttestClient.swift` | Shows the analytics server that a request comes from a real copy of the app. Used only if the reader turns analytics on |

The app contains code that **signs** with Ed25519 in `AppComposition.swift`. It is a test fixture inside `#if DEBUG`, so it is not in a release build.

### Done by a bundled library: UnRAR (RAR choice)

This is the app today. Without the encryption code, only BLAKE2s and possibly the SHA rows below remain; without RAR, none do.

Unrar.swift 0.5.4, revision `7216007a38ac122dbdeae26cfdaf7f10775c868f`. `crypt.cpp` pulls in `crypt1`, `crypt2`, `crypt3` and
`crypt5.cpp`, so all of these are compiled even though the package lists some of them as excluded.

| Algorithm | Key | Where (`Sources/Cunrar/`) | Standard? |
|---|---|---|---|
| AES, CBC mode (RAR 5) | 256 bits | `crypt5.cpp`, `rijndael.cpp` | Yes |
| AES, CBC mode (RAR 3) | 128 bits | `crypt3.cpp`, `rijndael.cpp` | Yes |
| RAR 2.0 block cipher | 128 bits (four 32-bit words) | `crypt2.cpp` | **No, RAR's own** |
| RAR 1.5 cipher | 64 bits (four 16-bit words) | `crypt1.cpp` | **No, RAR's own** |
| RAR 1.3 cipher | 24 bits (three bytes) | `crypt1.cpp` | **No, RAR's own** |
| PBKDF2 with HMAC-SHA-256 | n/a | `crypt5.cpp` | Yes |
| SHA-256, SHA-1, BLAKE2s | n/a | `sha256.cpp`, `sha1.cpp`, `blake2s.cpp` | Yes |

**Etoki never decrypts an archive for the reader.** `RARArchivePolicy.swift` refuses password-protected RAR files,
`ZipArchiveReader.swift` refuses encrypted ZIP files, `LocalLibraryStore.swift` refuses locked PDFs, and `EPUBArchiveReader.swift` refuses copy-protected books.
The code is still in the app, so it is declared. The library's hashes can run when an ordinary RAR file is checked.

**Nothing else is bundled.** UnRAR is the only package in `Package.resolved`. A search of the app, widget and shared code on 2026-12-24 found no other encryption that is not Apple's.

### Not encryption

- MyAnimeList sign-in (OAuth with PKCE) uses the `plain` method, so no hash is involved (`MALOAuth.swift`). Its random values come from iOS.
- Server passwords are sent as HTTP Basic, which is only an encoding. HTTPS protects them. On the reader's own network, plain HTTP is possible after a warning.
- ZIP uses CRC-32 and Apple's Compression library. Neither is cryptography.

## 3. The open decision: RAR

Checked on 2026-12-24 in the code, and with a throwaway build of the pinned library on a Mac. Nothing in the app was changed.

### What depends on the library

| Part | What |
|---|---|
| App code | Only `RARArchiveReader.swift` imports it. `RARArchivePolicy.swift` holds the safety checks. `LocalLibraryStore.swift`, `LocalFolderScanner.swift`, `LocalImportViewModel.swift`, `LocalItemRecord.swift`, `LocalAcknowledgements.swift` and `AcknowledgementsView.swift` have RAR parts |
| `Info.plist` | The `com.mangacarta.cbr` type and its document type |
| Tests | `RARArchiveReaderTests`, `LocalRARImportTests`, `LocalAcknowledgementsTests`, parts of five others, eight sample files, and a CI step that checks the pinned version |
| Words | Empty screens in `HomeView.swift` and `BookmarksView.swift`, README, [submission copy](submission-copy.md), [privacy policy](privacy-policy.md), [manual checklist](manual-pass-checklist.md) |
| Decisions | [Local formats design](../superpowers/specs/2026-11-09-local-formats-cbr-epub-folders-design.md) and the [CBR/RAR plan](../superpowers/plans/2026-12-08-cbr-rar.md), which rules out a changed copy of the library without the owner's yes. No ADR names RAR |

**Files already imported are safe with every choice.** Import saves each page as an ordinary picture and then deletes the copied archive
(`LocalLibraryStore.importImages`), so reading never opens the RAR library again. One trap: saved items record `format: rar`, so that value must stay in the code even if RAR goes.

### Can the library be built without encryption?

**Yes.** UnRAR has its own switch for this, `RAR_NOCRYPT`; its comments name an `unrar_nocrypt.dll`. The Swift package does not turn it on, and an app cannot turn it on from outside, so
Etoki would need its own copy of the package.

The test built the pinned version twice, normally and with the switch and **without `crypt.cpp` and `rijndael.cpp`**, the files holding all four ciphers and the password code. Both built.

| Sample | Result without encryption |
|---|---|
| Five ordinary archives (four RAR 5 files, one of them self-extracting, and one RAR 4) | Same contents (size and hash match) |
| Broken file, broken header, one part of a split set | Same errors |
| Password-protected RAR 4, files or names | Still marked as protected, so Etoki's own check still refuses it with the right message |
| Password-protected RAR 5 (made for this test) | Still fails to open, but is no longer marked as protected. Etoki would say "Could not read this RAR archive". A small extra change could restore the password message |

- **Readers lose nothing** except that one message, because Etoki already refuses password-protected files.
- What stays: file checks (CRC-32 and BLAKE2s). SHA-1 and SHA-256 can also be left out: it still built and opened the three samples tried. These hide nothing, so they are not encryption.
- **Not tested:** an iPhone build, solid archives, very old RAR 1.3 to 2.x files, or a real comic. In the source, the switch does not touch the unpacking code.

**Licence.** UnRAR allows changed copies "as a part of other software" if its paragraph 2 is included in full in the licence or documentation **and** in the source comments.
The acknowledgements screen already shows that paragraph. The copy would add it as a comment and say what changed. It must never be used to make a RAR archiver.

### The three choices

| | Cost | Readers lose |
|---|---|---|
| **Keep RAR as it is** | No code. A question to Apple before the first launch, a possible US classification, and the French certificate to add France | Nothing |
| **Without encryption code (recommended)** | Our own copy of the package with the switch on, a new pinned version, an updated notice and CI check, a password test for RAR 5, and the usual tests | Nothing, apart from the message above |
| **No RAR in version 1** | About 1,400 lines and the sample files removed, plus edits to screens, `Info.plist`, CI and listing text. More again to bring it back | CBR and RAR import, a common comic format |

**Recommendation: build it without encryption.** It gives the same simple paperwork as dropping RAR and touches less of the app. **How sure:** high that it works, from the test above; good, not certain, that
Apple then treats Etoki as "limited to that within the Apple operating system"; no more than a guess on French law. If the iPhone build fails its tests, drop RAR from version 1.

### If RAR is kept as it is: the old ciphers

Apple asks for a CCATS for "proprietary encryption algorithms not accepted by international standard bodies", with no exception for leaving France out [S1]. The three old RAR ciphers are not standards.

- **Why "standard" may still be right (our reading):** US rules count a cipher as non-standard only if no standards body adopted it **and** it has "not otherwise been published" [S12]. UnRAR's source is public. Etoki never uses these ciphers.
- **Why it may not:** the same definition opens with "proprietary or unpublished", Apple's table does not mention published source, and Apple makes the developer responsible for a wrong answer [S2].

Ask Apple before submitting, through the "contact us" link on [S3]:

> My app reads RAR files with the UnRAR library. The library contains AES, and also three old RAR ciphers whose source code is
> published but which no standards body adopted. The app refuses password-protected files, so it never uses any of them. It will not be
> available in France at first. Which answer should I choose in App Encryption Documentation, and do I need a CCATS?

## 4. App Store Connect, `Info.plist` and the United States

### Apple's questions, for a first launch without France

Apple does not publish the exact questions, so match these to what the screen says.

| Question | Keep RAR as it is | Without encryption code, or no RAR |
|---|---|---|
| Does the app use encryption? | Yes | Yes. Using iOS encryption, such as HTTPS, counts [S4] |
| Which kind? | Standard algorithms that are not part of Apple's system. For "proprietary", wait for Apple's answer | Only the encryption within Apple's operating system |
| Available in France? | No | No |
| Expected result | No document, if Apple accepts "standard" | No document |

Set the list of countries and the app description first. Apple says it needs both to judge a document [S3].

### `Info.plist`

Neither key is there today, so App Store Connect asks with every version [S4]. The plist was not changed.

- **Without encryption code, or no RAR:** set `ITSAppUsesNonExemptEncryption` to `NO`. Despite the name, `NO` also covers apps that use only kinds "exempt from export compliance
  documentation requirements", linked libraries included [S4]. It stays right when France is added, by Apple's table [S1].
- **Keep RAR as it is:** leave the key out and answer by hand until Apple replies. If Apple says no document is needed outside France, `NO` fits (our reading). It becomes `YES` when a
  document is needed: for a CCATS, or when France is added.
- `ITSEncryptionExportComplianceCode` holds the code Apple gives after approving a document [S4]. No document means no code. Do not invent one.

### United States

**Is a report owed?** Apple's servers are in the US, so US export law applies wherever the app is sold outside the US and Canada [S4]. Apple says apps with only exempt encryption "might" need to send a US self-classification report, and that it is not
necessary when documents go to Apple [S4]. Without France, no document goes to Apple, so the question is open. It is the same for all three RAR choices, because HTTPS alone raises it. **Unsure:**

- **For a report:** BIS, the US agency, gives this example: a free smartphone app that meets the mass-market rules is first self-classified as 5D992.c with a report, "only once", and is then outside
  the export rules [S13].
- **Against:** encryption "in support of entertainment" is outside the controlled group, and BIS's examples include dedicated players and organizers for music, movies and digital photos [S14]. A comic reader looks similar, but BIS does not name
  comics, and Etoki also protects passwords and server connections.

**The careful choice (our reading): send it once, before the first release.** It is a small CSV file sent by email, with no fee mentioned on the pages we read. For a paid app, or if the owner cannot rely on the
free-app rule, the rule is: by **1 February** after the first calendar year of exports, then a yearly email if nothing changed [S15], [S16]. **A TestFlight build given to testers outside the US and Canada may already count.** If that happened in
2026, the date would be 1 February 2027.

**Is a CCATS owed under US rules?** Only for controlled items with "non-standard cryptography" [S16]. Without the old ciphers there is none. With them it depends on the word "published" above. A request goes through a BIS account; some countries
can be served at once and the rest after 30 days [S16], but Apple would want the finished document. If a CCATS is issued, no report is needed for that item [S15].

## 5. The French form, for adding France later

**Not needed for the first launch.** Decide on RAR first, because the answers marked **RAR choice** change.

The notice [S6] lists the sections. The live form needs an account and was not opened, so labels may differ slightly.

| Field | Answer to enter | Meaning |
|---|---|---|
| Qualité | Pour vous | You file for yourself |
| **1. Bénéficiaire** | Particulier (personne physique) | A private person. If the Apple developer account is in a company's name, choose the company instead |
| Nom, prénoms | `[[legal surname]]`, `[[given names]]` | Personal |
| Adresse, téléphone, courriel | `[[address]]`, `[[phone]]`, `[[email]]` | Personal |
| Other identity fields, if shown | `[[fill in]]` | Personal |
| Responsable technique | La même personne | Same person |
| **2.1** Marque de distribution | `[[seller name shown on the App Store]]` | Personal if it is your own name |
| Dénomination | Etoki | This name is printed on the certificate, so it must match the product brochure [S6] |
| Version | 1.0 | Use the version that will be on sale when France is added |
| Référence commerciale | `[[Apple ID number of the app, from App Store Connect]]` | Not secret, but only you can see it |
| Date de mise sur le marché | `[[planned date for France, at least one month after filing]]` | |
| Bénéficiaire différent du fabricant ? | Non | You make the app |
| **2.2** Nature | Logiciel | Software |
| Description générale | Application pour iPhone et iPad destinée à la lecture de bandes dessinées et de mangas. L'utilisateur importe ses propres fichiers (CBZ, ZIP, CBR, RAR, EPUB, PDF), se connecte à son propre serveur ou ajoute des extensions de son choix. L'application ne fournit aucun contenu. | What it is for. **RAR choice:** without RAR, delete "CBR, RAR" |
| Fonction principale | Entrer une autre option : lecture de bandes dessinées (divertissement) | None of the listed groups, such as security, storage or network, fits |
| **2.3** Cryptographie intégrée | 1) Protection des communications réseau par TLS, fournie par iOS. 2) Stockage des jetons et mots de passe dans le trousseau iOS. 3) Vérification de signatures et calcul d'empreintes par les fonctions d'iOS. 4) Preuve d'authenticité de l'application (App Attest), fournie par iOS. 5) Bibliothèque tierce UnRAR, qui contient du code de déchiffrement d'archives RAR. Ce code n'est pas utilisé : l'application refuse les archives protégées par mot de passe. | What the encryption does. **RAR choice:** without RAR, delete 5. Without the encryption code, 5 becomes: « Bibliothèque tierce UnRAR, compilée sans son code de chiffrement ; seuls des contrôles d'intégrité subsistent. » |
| Fonctions | Authentification ; intégrité ; confidentialité ; signature (vérification) | |
| Protocoles sécurisés | TLS (HTTPS) | |

**2.4 Algorithms.** Press "Ajouter un élément" for each row.

| Algorithme | Mode | Clé (bits) | Utilisation |
|---|---|---|---|
| AES | GCM | 128 et 256 | Chiffrement des communications TLS (iOS) |
| ECDHE ; X25519MLKEM768 à partir d'iOS 26 | Échange de clés | Négociée par iOS et le serveur | Établissement des sessions TLS (iOS) |
| RSA ou ECDSA avec SHA-256 ou supérieur | Signature | RSA 2048 et plus ; ECDSA 256 et plus | Authentification des serveurs TLS (iOS) |
| AES | GCM | 256 | Trousseau iOS : jetons et mots de passe |
| Ed25519 | Signature, vérification seule | 256 | Authenticité des index d'extensions (iOS, CryptoKit) |
| ECDSA P-256 avec SHA-256 | Signature | 256 | App Attest (iOS) |
| SHA-256 | Empreinte | Sans clé | Intégrité et identifiants (iOS, CryptoKit) |
| SHA-1 | Empreinte | Sans clé | Identifiant de stockage, sans fonction de sécurité (iOS, CryptoKit) |
| AES | CBC | 256 | Archives RAR 5 (UnRAR), code présent mais non utilisé |
| AES | CBC | 128 | Archives RAR 3 (UnRAR), code présent mais non utilisé |
| Algorithme propre à RAR 2.0 | Bloc | 128 | Anciennes archives RAR (UnRAR), code présent mais non utilisé |
| Algorithme propre à RAR 1.5 | Flux | 64 | Anciennes archives RAR (UnRAR), code présent mais non utilisé |
| Algorithme propre à RAR 1.3 | Flux | 24 | Anciennes archives RAR (UnRAR), code présent mais non utilisé |
| PBKDF2 avec HMAC-SHA-256 | Dérivation de clé | 256 | Archives RAR 5 (UnRAR), code présent mais non utilisé |
| SHA-256, SHA-1, BLAKE2s | Empreinte | Sans clé | Contrôle d'intégrité des archives RAR (UnRAR) |

**RAR choice:** without RAR, leave out every row that names RAR or UnRAR. Without the encryption code, leave out all of them except the last, and keep only the checks still in the build.

"Grand public" (mass market) status: the 2007 decree lets some ordinary retail products be exported from France with a lighter process [S7]. Etoki is not exported
from France, so do not ask for it unless the form requires an answer.

## 6. The three attachments

**RAR choice:** without RAR, delete "CBR, RAR" and the UnRAR sentences below. Without the encryption code, say that UnRAR is compiled without it, and link to our copy of the package.

**Brochure commerciale.** Save this as a PDF, with one or two App Store screenshots once they exist:

> **Etoki** — lecteur de mangas et de bandes dessinées pour iPhone et iPad.
> Importez vos fichiers CBZ, ZIP, CBR, RAR, EPUB (images) et PDF depuis l'app Fichiers et lisez-les de droite à gauche, de gauche à droite ou en défilement
> vertical. Etoki mémorise votre page et l'état de lecture de chaque chapitre. Vous pouvez aussi lire depuis votre propre serveur OPDS, comme Komga ou Kavita.
> Etoki ne fournit et n'héberge aucun contenu. Version 1.0. Distribution : App Store.

**Brochure technique.** Save as a PDF: the description, the 2.3 answer and the 2.4 table from section 5, then this paragraph:

> Aucune clé de chiffrement n'est fournie à l'utilisateur et aucune fonction de l'application ne lui permet de chiffrer ou de déchiffrer ses propres
> fichiers. Les fonctions de chiffrement proviennent d'iOS, à l'exception de la bibliothèque UnRAR (paquet Unrar.swift 0.5.4), dont le code source est public :
> https://github.com/mtgto/Unrar.swift. L'application refuse les archives RAR et ZIP protégées par mot de passe, les PDF verrouillés et les EPUB protégés.

**Attestation.** Download the template from part 3 of the form, fill it in and sign it: `[[name]]`, `[[date]]`, `[[signature]]`. Signing says that every answer is true. The
notice warns of penalties for false or missing information [S6], so read section 2 before signing.

**Afterwards.** Two emails arrive: a receipt (*attestation de dépôt*), then a link to the certificate (*attestation de déclaration*) [S6]. **If Apple needs a document, it is the second
one (our reading).** Questions go through the site's messages [S6], or controle@ssi.gouv.fr and +33 1 71 75 80 11 [S5]. The decree lets the agency ask for technical details and
source code within a year of a complete filing [S7].

## 7. Sources, all read 2026-12-24

S1, S3, S4, the public part of S5, and S11 were read again on 2026-12-26 and still say what is quoted here.

| | Page | Notes |
|---|---|---|
| S1 | [Apple: export compliance documentation for encryption][S1] | |
| S2 | [Apple: overview of export compliance][S2] | It says France's main targets are secure storage, secure communications and anti-virus apps, and names banking and medical apps as exempt. Etoki is none of these |
| S3 | [Apple: determine and upload app encryption documentation][S3] | |
| S4 | [Apple: complying with encryption export regulations][S4] | |
| S5 | [French online form, public page][S5] | The site says the form is still being developed and may change |
| S6 | ANSSI's guide to the form, `260331_Notice_V3.pdf`, 31 March 2026 | "Download the notice" on S5 |
| S7 | [Decree 2007-663, as first published][S7], articles 1, 3 to 8, annexes 1 and 2 | **The 2007 text.** It has been changed since |
| S8 | [Apple Platform Security: TLS][S8] | |
| S9 | [Apple Platform Security: Keychain][S9] | |
| S10 | [Apple: manage availability for your app][S10] | |
| S11 | ANSSI: [who must declare][S11] and [steps by operation][S11b] | General rules only. No mention of phone apps |
| S12 | US rules, 15 CFR [772.1][S12] ("non-standard cryptography") and [734.7][S12b] ("published") | eCFR text of 1 December 2026 |
| S13 | [BIS: encryption items not subject to the EAR][S13] | The free-app example |
| S14 | [BIS: cryptography for data confidentiality][S14] | The entertainment exclusion |
| S15 | [BIS: annual self-classification][S15] | |
| S16 | US rules, 15 CFR [740.17][S16], paragraphs (b)(1), (b)(3)(ii), (d) and (e)(3) | eCFR text of 1 December 2026 |

**Not read:** BIS's encryption FAQ and flowcharts, which are PDF files, and Légifrance, the official French law site, which blocks automated reading. So the current text of
the [decree](https://www.legifrance.gouv.fr/loda/id/JORFTEXT000000646995) and of [law 2004-575](https://www.legifrance.gouv.fr/loda/id/JORFTEXT000000801164), articles 29 to 31, was not
checked. Open the decree in a browser before filing, and compare articles 3 to 5 and annex 1 with "French law" in section 1.

**Exemptions checked in annex 1 of the 2007 text:** bank equipment, smart cards, TV receivers, phones and radio links, copy protection equipment, stand-alone audio and
video players, system administration tools, and import for one's own use. None fits. Software that only authenticates or checks integrity is also outside article 3, but Etoki's
TLS and AES are for confidentiality.

[S1]: https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption
[S2]: https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance
[S3]: https://developer.apple.com/help/app-store-connect/manage-app-information/determine-and-upload-app-encryption-documentation
[S4]: https://developer.apple.com/documentation/security/complying-with-encryption-export-regulations
[S5]: https://demarche.numerique.gouv.fr/commencer/declaration-relative-a-un-moyen-de-cryptologie
[S7]: https://www.arcep.fr/fileadmin/reprise/textes/decrets/d2007-663.pdf
[S8]: https://support.apple.com/guide/security/tls-security-sec100a75d12/web
[S9]: https://support.apple.com/guide/security/keychain-data-protection-secb0694df1a/web
[S10]: https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/manage-availability-for-your-app-on-the-app-store
[S11]: https://cyber.gouv.fr/controle-relatif-un-moyen-de-cryptologie
[S11b]: https://cyber.gouv.fr/reglementation/reglementation-identite-confiance-numerique/controles-reglementaires-cryptographie/controle-moyen-de-cryptologie/controle-rglementaire-cryptographie-demarches/
[S12]: https://www.ecfr.gov/current/title-15/section-772.1
[S12b]: https://www.ecfr.gov/current/title-15/section-734.7
[S13]: https://www.bis.gov/learn-support/encryption-controls/encryption-items-not-subject-to-ear
[S14]: https://www.bis.gov/learn-support/encryption-controls/cryptography-for-data-confidentiality
[S15]: https://www.bis.gov/learn-support/encryption-controls/annual-self-classification
[S16]: https://www.ecfr.gov/current/title-15/section-740.17
