# Export compliance: the French encryption declaration

**Status: DRAFT for the owner to file (2026-12-24).** This file owns the export-compliance facts, the encryption list and the
draft answers for the French form. Not legal advice. **This repository is public: fill in the `[[blanks]]` on the French site,
never here.**

Marks used below: **[S1]**–**[S9]** point to a source in section 7. **Our reading** means no official page says it outright.
**Unsure** means the official pages we could read do not settle it.

## 1. Short answers

| Question | Answer |
|---|---|
| Is the declaration needed? | **For Apple, yes, if Etoki is sold in France.** Etoki contains AES that is not part of iOS (inside UnRAR), and Apple's table asks for a French declaration in that case [S1]. **For French law, probably yes (our reading):** software that encrypts for confidentiality must be declared unless exempt [S5], [S7], and no exemption we read fits a comic reader. No page we read mentions phone apps. |
| Who files it? | The supplier or first importer ("fournisseur ou primo-importateur") [S5], [S6]. The form accepts a private individual ("un particulier") as well as a company [S6]. Our reading: the developer is the supplier, not Apple. No page we read names foreign individuals, but the company rules expect foreign companies. |
| How? | Online, at [demarche.numerique.gouv.fr][S5], with FranceConnect or an account on that site [S5]. Apple then needs a copy of the certificate, uploaded in App Store Connect [S3]. |
| What is attached? | Three files are required: a product brochure, a technical brochure, and a signed statement made from the form's own template. Each file must be under 200 MB. A company filing for the first time adds a company presentation and a registration extract; that rule is written for companies only [S6]. |
| Is there a fee? | **Unsure.** No page we read mentions one. |
| How long does it take? | File at least **one month before** release in France. If papers are missing, the month restarts when they arrive. If the agency says nothing for a month, the release is allowed [S7]. **Unsure:** how fast the certificate itself arrives. Apple then expects to take about two business days [S3]. |
| Which language? | **Unsure.** The answers below are in French to be safe. |

**Timing risk.** Apple asks for the document before the build is submitted for review [S3]. Silence from the agency satisfies French
law, but it does not produce a file to upload. A release that includes France can therefore wait a month or more.

## 2. What Etoki contains

Read from the code on `main` at ed969b3e, 2026-12-24.

### Done by Apple's system (iOS)

| What | Algorithm | Where | Used for |
|---|---|---|---|
| HTTPS (`URLSession`) and the web view (`WKWebView`) | TLS. By default ECDHE with AES-128 or AES-256 in GCM mode; TLS 1.3, with X25519MLKEM768 on iOS 26 and later for URLSession [S8]. iOS and the server choose the exact set | All network code, for example `Etoki/Services/HostHTTPClient.swift`, `HostBrowser.swift`, `ServerTransport.swift`, `ImageCache.swift`, `AnalyticsTransport.swift` | Confidentiality, integrity and server authentication in transit |
| Keychain | AES-256-GCM [S9] | `MALCredentialStore.swift`, `ServerCredentialStore.swift` | Stores MyAnimeList tokens and the reader's own server passwords |
| File protection | Done by iOS | `HostStorage.swift`, `WidgetSnapshotPublisher.swift` | Protects some saved files until the first unlock |
| CryptoKit signature check | Ed25519 (Curve25519), **checking only** | `Etoki/Models/RepositorySigning.swift` | Checks that a repository index was signed by the key the reader trusted |
| CryptoKit SHA-256 | SHA-256, no key | `RepositorySigning.swift` (key fingerprint), `ExtensionInstaller.swift` and `RepositoryStore.swift` (plug-in script check), `AppAttestClient.swift`, `ImageCache.swift`, `LocalLibraryStore.swift`, `Models/LocalItemRecord.swift`, `WidgetSnapshotBuilder.swift` | Integrity checks, fingerprints, file and cache names |
| CryptoKit SHA-1 | SHA-1, no key | `HostBrowser.swift` | Makes a stable id for each plug-in's web storage. Not a security function |
| App Attest (`DCAppAttestService`) | ECDSA with SHA-256, P-256 key created and kept by iOS | `AppAttestClient.swift` | Shows the analytics server that a request comes from a real copy of the app. Used only if the reader turns analytics on |

The app contains code that **signs** with Ed25519 in `AppComposition.swift`. It is a test fixture inside `#if DEBUG`, so it is not in a release build.

### Done by a bundled library: UnRAR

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

### Not encryption

- MyAnimeList sign-in (OAuth with PKCE) uses the `plain` method, so no hash is involved (`MALOAuth.swift`). Its random values come from iOS.
- Server passwords are sent as HTTP Basic, which is only an encoding. HTTPS protects them. On the reader's own network, plain HTTP is possible after a warning.
- ZIP uses CRC-32 and Apple's Compression library. Neither is cryptography.

## 3. The point the owner must decide: RAR's own old ciphers

Apple's table has a separate row for "proprietary encryption algorithms not accepted by international standard bodies". It asks for a **US
classification (CCATS) as well** as the French form [S1]. The three old RAR ciphers are not standards.

- **Why the standard row may still be right (our reading):** Apple's overview says the US definition of non-standard cryptography means algorithms
  that no standards body adopted **and** that "haven't otherwise been published" [S2]. UnRAR's source is public. Etoki also never uses these ciphers.
- **Why it may not:** the table itself says nothing about published source. Apple makes the developer responsible for a wrong answer [S2].

| Option | Cost |
|---|---|
| **A. Ask Apple first (recommended)**, through the "contact us" link on [S3], using the text below | A wait, no code change |
| B. Remove the three old ciphers from the RAR package | A maintained copy of the package and new RAR tests. The AES stays, so the French form is still needed. Reopens "the RAR package keeps its code" |
| C. Answer "standard" without asking | Fast, but the owner carries the risk |

> My app reads RAR files with the UnRAR library. The library contains AES, and also three old RAR ciphers whose source code is
> published but which no standards body adopted. The app refuses password-protected files, so it never uses any of them. Which
> answer should I choose in App Encryption Documentation, and do I need a CCATS?

## 4. App Store Connect and `Info.plist`

| Item | Now | Should be |
|---|---|---|
| `ITSAppUsesNonExemptEncryption` | Not in `Info.plist`, so App Store Connect asks with every version [S4] | `YES`. Apple says `NO` is only for no encryption, or only exempt kinds, **including linked libraries** [S4]. **`NO` would be a mismatch**, because UnRAR's AES needs a document |
| `ITSEncryptionExportComplianceCode` | Not there | The code Apple gives after it approves the document [S4]. Do not invent one |

There is no wrong value today, only a missing one. The plist was not changed.

Apple does not publish the exact questions, so match these to what the screen says:

- Does the app use encryption? **Yes.**
- Which kind? **Standard algorithms that are not part of Apple's operating system.** Do not choose "only within Apple's operating system". For "proprietary", see section 3.
- Available in France? **Yes.** Upload the French certificate.

Fill in the app description and the list of countries first; Apple says it needs both to judge the document [S3].

**United States.** Apple says an app on its servers falls under US export law wherever it is sold [S4]. It also says a yearly self-classification report
may be needed for apps that use only *exempt* encryption, and "isn't necessary" for apps that use non-exempt encryption and give Apple documents [S4]. That is
Etoki's planned path. **Unsure:** Apple's sentence is not a US government ruling, and nobody has classified Etoki.

## 5. The form, in the order the notice gives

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
| Version | 1.0 | Check against the build you submit |
| Référence commerciale | `[[Apple ID number of the app, from App Store Connect]]` | Not secret, but only you can see it |
| Date de mise sur le marché | `[[planned date, at least one month after filing]]` | |
| Bénéficiaire différent du fabricant ? | Non | You make the app |
| **2.2** Nature | Logiciel | Software |
| Description générale | Application pour iPhone et iPad destinée à la lecture de bandes dessinées et de mangas. L'utilisateur importe ses propres fichiers (CBZ, ZIP, CBR, RAR, EPUB, PDF), se connecte à son propre serveur ou ajoute des extensions de son choix. L'application ne fournit aucun contenu. | What it is for |
| Fonction principale | Entrer une autre option : lecture de bandes dessinées (divertissement) | None of the listed groups, such as security, storage or network, fits |
| **2.3** Cryptographie intégrée | 1) Protection des communications réseau par TLS, fournie par iOS. 2) Stockage des jetons et mots de passe dans le trousseau iOS. 3) Vérification de signatures et calcul d'empreintes par les fonctions d'iOS. 4) Preuve d'authenticité de l'application (App Attest), fournie par iOS. 5) Bibliothèque tierce UnRAR, qui contient du code de déchiffrement d'archives RAR. Ce code n'est pas utilisé : l'application refuse les archives protégées par mot de passe. | What the encryption does |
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

If option B in section 3 is chosen, leave out the three "propre à RAR" rows.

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
> fichiers. Les fonctions de chiffrement proviennent d'iOS, à l'exception de la bibliothèque UnRAR (paquet Unrar.swift 0.5.4), dont le code source est public :
> https://github.com/mtgto/Unrar.swift. L'application refuse les archives RAR et ZIP protégées par mot de passe, les PDF verrouillés et les EPUB protégés.

**Attestation.** Download the template from part 3 of the form, fill it in and sign it: `[[name]]`, `[[date]]`, `[[signature]]`. Signing says that every answer is true. The
notice warns of penalties for false or missing information [S6], so read section 2 before signing.

**Afterwards.** Two emails arrive: a receipt (*attestation de dépôt*), then a link to the certificate (*attestation de déclaration*) [S6]. **Apple needs the second
one (our reading).** Questions go through the site's messages [S6], or controle@ssi.gouv.fr and +33 1 71 75 80 11 [S5]. The decree lets the agency ask for technical details and
source code within a year of a complete filing [S7].

## 7. Sources, all read 2026-12-24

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

**Not read:** ANSSI's own web pages came back empty, and Légifrance, the official law site, blocked automated reading. So the current text of
the [decree](https://www.legifrance.gouv.fr/loda/id/JORFTEXT000000646995) and of [law 2004-575](https://www.legifrance.gouv.fr/loda/id/JORFTEXT000000801164), articles 29 to 31, was not
checked. Open the decree in a browser before filing, and compare articles 3 to 5 and annex 1 with section 1.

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
