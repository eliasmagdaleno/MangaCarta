# Export compliance: Apple, the United States and France

**Status: DRAFT for the owner (updated 2026-12-26).** This file owns the export-compliance facts, the encryption list, the answers for App Store Connect
and the draft French form. Not legal advice. **This repository is public: fill in the `[[blanks]]` on the French site, never here.**

Marks used below: **[S1]**–**[S16]** point to a source in section 7. **Our reading** means no official page says it outright.
**Unsure** means the official pages we could read do not settle it.

## 1. The plan and the short answers

**Owner decision, 2026-12-24:** launch in other countries first, and add France when the French certificate arrives. This replaces the 2026-12-22 decision to
launch with France.

**Owner decision, 2026-12-26:** version 1 reads RAR files with a copy of the library that has no encryption code (section 3).

| | Answer |
|---|---|
| Encryption that is not Apple's | None. Only file checks remain |
| Document Apple needs for the first launch | None [S1] |
| Can a US classification (CCATS) block the first launch? | No (our reading) |
| `ITSAppUsesNonExemptEncryption` | `NO` (section 4) |
| US self-classification report | Unsure. Sending one is the careful choice (section 4) |
| Document Apple needs to add France | None [S1] |
| French law when France is added | **Unsure** (below) |
| New build to add France | Not for this reason |

### Leaving France out, then adding it

- **Before the first submission:** App Store Connect › the app › Pricing and Availability › App Availability › Set Up Availability › Specific Countries or Regions. Leave
  France unticked [S10]. The separate box about future countries is for places the App Store does not serve yet, so it does not add France.
- **Later:** the same page › Manage › Manage Availability, tick France, confirm. Apple says this can be changed "at any time", takes effect immediately and may need
  up to 24 hours to show [S10]. That page asks for no new build or review.
- An account's country decides which store it uses [S10], so a French account cannot get the app before then.

### French law

France asks the supplier or first importer to declare encryption products before supplying them in France, with some exceptions [S5], [S7], [S11].

Etoki has only Apple's encryption, so Apple asks for nothing [S1]. **Unsure:** whether French law still wants a declaration, because the app still uses iOS for private
connections and saved passwords. ANSSI's pages do not mention apps that use only the phone's own encryption. ANSSI answers questions at
controle@ssi.gouv.fr [S5]. Waiting for the certificate, as decided, is the careful path.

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
The RAR part below describes [PR 588](https://github.com/eliasmagdaleno/MangaCarta/pull/588), so it is true of `main` only once that is merged.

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

### In the bundled library: file checks only

UnRAR, through our changed copy of Unrar.swift 0.5.4 in `Packages/Unrar`. [`ETOKI-CHANGES.md`](../../Packages/Unrar/ETOKI-CHANGES.md) lists what was removed:
all of its ciphers (AES and three old ones of RAR's own), its password code, SHA-1 and SHA-256.

| What remains | Key | Where (`Sources/Cunrar/`) | Used for |
|---|---|---|---|
| BLAKE2s | None | `blake2s.cpp` | Checks that an unpacked file is not damaged |
| CRC-32 | None | `crc.cpp` | The same. Not cryptography |

These hide nothing, so they are not encryption.

**Etoki never decrypts a file for the reader.** `RARArchivePolicy.swift` refuses password-protected RAR files,
`ZipArchiveReader.swift` refuses encrypted ZIP files, `LocalLibraryStore.swift` refuses locked PDFs, and `EPUBArchiveReader.swift` refuses copy-protected books.

**Nothing else is bundled.** UnRAR is the only package, and nothing is downloaded for it. A search of the app, widget and shared code on 2026-12-24 found no other encryption that is not Apple's.

### Not encryption

- MyAnimeList sign-in (OAuth with PKCE) uses the `plain` method, so no hash is involved (`MALOAuth.swift`). Its random values come from iOS.
- Server passwords are sent as HTTP Basic, which is only an encoding. HTTPS protects them. On the reader's own network, plain HTTP is possible after a warning.
- ZIP uses CRC-32 and Apple's Compression library. Neither is cryptography.

## 3. RAR: decided

**Version 1 reads RAR files without the library's encryption code.** [ADR-0025 Amendment 4](../adr/0025-local-files-as-a-source.md) owns the decision and its reasons.
[PR 588](https://github.com/eliasmagdaleno/MangaCarta/pull/588) makes the change.

- **For readers nothing changes.** Password-protected RAR files were always refused, and still get the same message.
- **How it is checked:** `scripts/check-unrar-copy.sh` looks for the library's encryption code in the source copy and in a built app. On 2026-12-26 it found none in the
  iPhone release build or the simulator build. CI runs it on every code change, on the simulator build.
- **Not tested:** the iPhone build was unsigned and was not run on a real iPhone. Nor were a real comic, very old RAR 1.3 to 2.x files, or a solid archive made by WinRAR.
- **Before uploading,** run the script on a Release iPhone build of the same commit. The answers in section 4 are true only while it passes. Use a normal build, not the archive:
  archiving normally strips the symbols the script reads, and it then stops with an error.

## 4. App Store Connect, `Info.plist` and the United States

### Apple's questions, for a first launch without France

With the key below in `Info.plist`, App Store Connect should not ask (our reading). If it does, match these to what the screen says, because Apple does not
publish the exact questions.

| Question | Answer |
|---|---|
| Does the app use encryption? | Yes. Using iOS encryption, such as HTTPS, counts [S4] |
| Which kind? | Only the encryption within Apple's operating system |
| Available in France? | No |
| Expected result | No document |

Set the list of countries and the app description first. Apple says it needs both to judge a document [S3].

### `Info.plist`

- `ITSAppUsesNonExemptEncryption` is `NO`, set in PR 588. Despite the name, `NO` also covers apps that use only kinds "exempt from export compliance
  documentation requirements", linked libraries included [S4]. It stays right when France is added, by Apple's table [S1].
- `ITSEncryptionExportComplianceCode` holds the code Apple gives after approving a document [S4]. No document means no code. Do not invent one.

### United States

**Is a report owed?** Apple's servers are in the US, so US export law applies wherever the app is sold outside the US and Canada [S4]. Apple says apps with only exempt encryption "might" need to send a US self-classification report, and that it is not
necessary when documents go to Apple [S4]. Without France, no document goes to Apple, so the question is open. The RAR decision does not settle it, because HTTPS alone raises it. **Unsure:**

- **For a report:** BIS, the US agency, gives this example: a free smartphone app that meets the mass-market rules is first self-classified as 5D992.c with a report, "only once", and is then outside
  the export rules [S13].
- **Against:** encryption "in support of entertainment" is outside the controlled group, and BIS's examples include dedicated players and organizers for music, movies and digital photos [S14]. A comic reader looks similar, but BIS does not name
  comics, and Etoki also protects passwords and server connections.

**The careful choice (our reading): send it once, before the first release.** It is a small CSV file sent by email, with no fee mentioned on the pages we read. For a paid app, or if the owner cannot rely on the
free-app rule, the rule is: by **1 February** after the first calendar year of exports, then a yearly email if nothing changed [S15], [S16]. **A TestFlight build given to testers outside the US and Canada may already count.** If that happened in
2026, the date would be 1 February 2027.

**Is a CCATS owed under US rules?** No (our reading). It is only for controlled items with "non-standard cryptography" [S12], [S16], and Etoki has none.

## 5. The French form, for adding France later

**Not needed for the first launch.**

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
| Description générale | Application pour iPhone et iPad destinée à la lecture de bandes dessinées et de mangas. L'utilisateur importe ses propres fichiers (CBZ, ZIP, CBR, RAR, EPUB, PDF), se connecte à son propre serveur ou ajoute des extensions de son choix. L'application ne fournit aucun contenu. | What it is for |
| Fonction principale | Entrer une autre option : lecture de bandes dessinées (divertissement) | None of the listed groups, such as security, storage or network, fits |
| **2.3** Cryptographie intégrée | 1) Protection des communications réseau par TLS, fournie par iOS. 2) Stockage des jetons et mots de passe dans le trousseau iOS. 3) Vérification de signatures et calcul d'empreintes par les fonctions d'iOS. 4) Preuve d'authenticité de l'application (App Attest), fournie par iOS. 5) Bibliothèque tierce UnRAR, compilée sans son code de chiffrement ; seuls des contrôles d'intégrité subsistent. | What the encryption does |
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
| BLAKE2s | Empreinte | Sans clé | Contrôle d'intégrité des archives RAR (UnRAR) |

"Grand public" (mass market) status: the 2007 decree lets some ordinary retail products be exported from France with a lighter process [S7]. Etoki is not exported
from France, so do not ask for it unless the form requires an answer.

## 6. The three attachments

**Brochure commerciale.** Save this as a PDF, with one or two App Store screenshots once they exist:

> **Etoki** — lecteur de mangas et de bandes dessinées pour iPhone et iPad.
> Importez vos fichiers CBZ, ZIP, CBR, RAR, EPUB (images) et PDF depuis l'app Fichiers et lisez-les de droite à gauche, de gauche à droite ou en défilement
> vertical. Etoki mémorise votre page et l'état de lecture de chaque chapitre. Vous pouvez aussi lire depuis votre propre serveur OPDS, comme Komga ou Kavita.
> Etoki ne fournit et n'héberge aucun contenu. Version 1.0. Distribution : App Store.

**Brochure technique.** Save as a PDF: the description, the 2.3 answer and the 2.4 table from section 5, then this paragraph:

> Aucune clé de chiffrement n'est fournie à l'utilisateur et aucune fonction de l'application ne lui permet de chiffrer ou de déchiffrer ses propres
> fichiers. Toutes les fonctions de chiffrement proviennent d'iOS. La bibliothèque UnRAR (paquet Unrar.swift 0.5.4) est compilée sans son code de
> chiffrement ; le code source de cette copie modifiée est public : https://github.com/eliasmagdaleno/MangaCarta/tree/main/Packages/Unrar.
> L'application refuse les archives RAR et ZIP protégées par mot de passe, les PDF verrouillés et les EPUB protégés.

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
| S12 | US rules, 15 CFR [772.1][S12] ("non-standard cryptography") | eCFR text of 1 December 2026 |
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
[S13]: https://www.bis.gov/learn-support/encryption-controls/encryption-items-not-subject-to-ear
[S14]: https://www.bis.gov/learn-support/encryption-controls/cryptography-for-data-confidentiality
[S15]: https://www.bis.gov/learn-support/encryption-controls/annual-self-classification
[S16]: https://www.ecfr.gov/current/title-15/section-740.17
