# Etoki's changed copy of Unrar.swift

A changed copy of [mtgto/Unrar.swift](https://github.com/mtgto/Unrar.swift) 0.5.4, revision
`7216007a38ac122dbdeae26cfdaf7f10775c868f`, copied on 2026-12-26. It contains UnRAR by Alexander Roshal.
Etoki needs its own copy because an app cannot switch the encryption code off in a package it downloads.

Licenses: [LICENSE.txt](LICENSE.txt) for the Swift parts, [license.txt](Sources/Cunrar/license.txt),
[readme.txt](Sources/Cunrar/readme.txt) and [acknow.txt](Sources/Cunrar/acknow.txt) for UnRAR. UnRAR paragraph 2, in full:

> UnRAR source code may be used in any software to handle
> RAR archives without limitations free of charge, but cannot be
> used to develop RAR (WinRAR) compatible archiver and to
> re-create RAR compression algorithm, which is proprietary.
> Distribution of modified UnRAR source code in separate form
> or as a part of other software is permitted, provided that
> full text of this paragraph, starting from "UnRAR source code"
> words, is included in license, or in documentation if license
> is not available, and in source code comments of resulting package.

**The code may not be used to develop a RAR (WinRAR) compatible archiver.**

## What was changed

1. **No encryption code.** `Package.swift` defines `RAR_NOCRYPT`, UnRAR's own switch for this. These files were removed:
   `crypt.cpp`, `crypt1.cpp`, `crypt2.cpp`, `crypt3.cpp`, `crypt5.cpp`, `rijndael.cpp` (the ciphers and password code), `sha1.cpp` and `sha256.cpp`
   (only the password code used them). The matching `.hpp` files stay, because other files need their type names.
2. **`Sources/Cunrar/arcread.cpp`:** with the switch on, UnRAR ignores the encryption record of a RAR 5 file, so the file would look
   like an ordinary damaged one. An added `#else` case marks it as encrypted and unsupported, and reads nothing from the record.
   Etoki can then say that the archive is password-protected.
3. **License notice** as a comment in `Package.swift`, `arcread.cpp` and `include/unrar.h`.
4. **Removed:** the package's tests and samples, its README and change log, and its tool settings.

Every other file is unchanged. `UPSTREAM-SHA256.txt` lists the checksums of those files, computed from the revision above.
`scripts/check-unrar-copy.sh` checks all of this, and CI runs it. Given a built app, the script also checks that no encryption code is in it.

## Moving to a newer version

Copy the new version, make the changes above again, write the checksums again from the upstream checkout, and update
`LocalAcknowledgements.swift` with its test. A newer version may use the switch in new places, so run the script on a built app.
