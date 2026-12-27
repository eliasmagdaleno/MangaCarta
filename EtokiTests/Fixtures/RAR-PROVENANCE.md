# RAR test fixtures — provenance

Copied unmodified from **mtgto/Unrar.swift** (MIT; licence beside this file as
`unrar-fixtures-LICENSE.txt`, "Copyright (c) 2021 mtgto"), tag **0.5.4**, commit
**7216007a38ac122dbdeae26cfdaf7f10775c868f** — the revision the app's copy in `Packages/Unrar` was made from. Original paths are
`Tests/UnrarTests/fixture/<name>.rar`; each is renamed here with an `unrar-` prefix because test
resources share one flat bundle. Payloads are text only (the package README/LICENSE and a short
Japanese greeting), so these are **decoder** fixtures, not image-page fixtures.

Not copied: `volumes.part1-5.rar` (contains a Wikimedia JPG whose licence is unknown) and `sfx.exe`.

| Fixture | Original | Format | Contents | SHA-256 |
|---|---|---|---|---|
| `unrar-test.rar` | `test.rar` | RAR5 | README.md, 40 bytes | `46b2e7ad6dedf3b285da0ef9b4befe906761afceffb08c67f98f4d951664815b` |
| `unrar-badcrc.rar` | `badcrc.rar` | RAR5 | README.md, bad CRC | `40ca9d4a267476e2ba8651b6374ba1b3fbc03ddcef7edda61e574a5de9ca6112` |
| `unrar-brokenheader.rar` | `brokenheader.rar` | RAR5 | broken header | `0d316878141edd95d4d4916ddf4d3c2fa77e9869b6ca567b970ec7d9dcadb8b1` |
| `unrar-blake2.rar` | `blake2.rar` | RAR5 | README.md + LICENSE.txt, BLAKE2 checksums | `8ee10c4a1ae08776ac89c898713b11db3f2ffe543aae9bba2bc189730338a764` |
| `unrar-multibyte.rar` | `multibyte.rar` | RAR5 | アーカイブ/ tree, two 15-byte .txt + 2 dirs | `be40ab1608e9fff8acf26696de372dbcc6c3ef885e0a884d6a34e73310078ffe` |
| `unrar-multibyte.v4.rar` | `multibyte.v4.rar` | RAR4 | same tree as multibyte | `9203fcb9771ffd204c995d6b654e4f2ed865a5c478bdae38cf4e539e4783fd13` |
| `unrar-encrypted.rar` | `encrypted.rar` | RAR4 | encrypted files | `ef37655ab4ef53f4138cd75931daf8e31d55c9a55bb1a43dcac086237d6a8df9` |
| `unrar-encrypted-header.rar` | `encrypted-header.rar` | RAR4 | encrypted headers | `7fb146547bb5624fd5a3197eb404ca6b43a596a504c2f95a3683930d9c41edfe` |

Formats were read from the signature: RAR5 `52 61 72 21 1a 07 01 00`, RAR4 `52 61 72 21 1a 07 00`.

## Made from the samples above (2026-12-26)

No RAR program was used. A throwaway script edited the bytes of two MIT samples and wrote the header checksums again. The password is `etoki`.
The original, unchanged 0.5.4 library opened all three with the right contents, so they are valid archives, not damaged ones.

| Fixture | Made from | Change | SHA-256 |
|---|---|---|---|
| `unrar-encrypted.v5.rar` | `test.rar` | RAR5, contents encrypted (AES-256, with a password check record); names readable | `17a94853c706915ed39e810b324aa011b98595ae9b975707c278f535ad91037d` |
| `unrar-encrypted-header.v5.rar` | `test.rar` | RAR5, contents and headers encrypted | `f101d665455a2017ace3b1d7440724d9d60076f5ae6dceb00964f6a82fd98f3b` |
| `unrar-solid.rar` | `blake2.rar` | RAR5, solid flag set on the archive and the second file | `81380dbc88e8f75ac7e305d9d5c3505e126c4c0771fa64e56961723cd731505f` |

`unrar-solid.rar` takes the library's solid path, but its second file does not refer back to the first, as files in a solid archive made by WinRAR do.

**Plan Task 1 cases without a real-archive fixture** — they are covered by fake sessions over the
`RARArchiveSession` boundary (`RARArchiveReaderTests`) until the owner approves a creator tool:
image pages for RAR4/RAR5 (and so real-archive end-to-end import), solid archives whose files share data,
split volumes (first/later/last), Unix symlink/hardlink/file-copy/special modes, path traversal,
an excessive advertised dictionary, and a large compressed page.
