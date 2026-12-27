#!/bin/bash
# Checks Etoki's changed copy of the RAR library (Packages/Unrar/ETOKI-CHANGES.md): the unchanged
# files still match upstream, the encryption code is left out, and the license text is in place.
# `ITSAppUsesNonExemptEncryption = NO` in Etoki/Info.plist depends on this.
#
#   scripts/check-unrar-copy.sh                 the source copy
#   scripts/check-unrar-copy.sh Etoki.app ...   and built apps, which must not be stripped
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
copy="$root/Packages/Unrar"
fail() { echo "error: $*" >&2; exit 1; }

(cd "$copy" && shasum -a 256 --quiet -c UPSTREAM-SHA256.txt) || fail "a file differs from upstream; see ETOKI-CHANGES.md"
unlisted="$(cd "$copy" && comm -13 <(cut -c67- UPSTREAM-SHA256.txt | LC_ALL=C sort) \
  <(find LICENSE.txt Sources -type f | LC_ALL=C sort) | tr '\n' ' ')"
[ "$unlisted" = "Sources/Cunrar/arcread.cpp Sources/Cunrar/include/unrar.h " ] \
  || fail "unexpected changed or added files: $unlisted"
grep -q '^ *\.define("RAR_NOCRYPT"),' "$copy/Package.swift" || fail "RAR_NOCRYPT is not defined"

# Paragraph 2 of the UnRAR license, with comment marks and line breaks removed.
flat() { sed -E 's#^ *(//|>)? *##' "$1" | tr -s '\r\n ' ' '; }
paragraph="$(flat "$copy/Sources/Cunrar/license.txt" | grep -oE 'UnRAR source code may be used .* comments of resulting package\.')"
[ -n "$paragraph" ] || fail "UnRAR license paragraph 2 not found"
for file in Package.swift ETOKI-CHANGES.md Sources/Cunrar/arcread.cpp Sources/Cunrar/include/unrar.h; do
  flat "$copy/$file" | grep -qF "$paragraph" || fail "$file lacks UnRAR license paragraph 2"
done
echo "Source copy: OK"

# The first 16 bytes of the AES S-box: found even where symbols are not.
sbox='\x63\x7c\x77\x7b\xf2\x6b\x6f\xc5\x30\x01\x67\x2b\xfe\xd7\xab\x76'
ciphers='(CryptData|Rijndael|RarCheckPassword)::|^(SHA1Transform|sha1_|sha256_|hmac_sha256|pbkdf2)'
for app in "$@"; do
  [ -d "$app" ] || fail "no app at $app"
  symbols="$(mktemp)"
  while IFS= read -r -d '' file; do
    file -b "$file" | grep -q Mach-O || continue
    nm "$file" 2>/dev/null | awk '{print $NF}' >> "$symbols" || true
    if LC_ALL=C perl -0777 -ne "exit(/$sbox/ ? 0 : 1)" "$file"; then fail "AES table in $file"; fi
  done < <(find "$app" -type f -print0)
  # Without this, a stripped app would pass by having nothing to look at.
  grep -q '^_RAROpenArchiveEx$' "$symbols" || fail "$app has no RAR symbols: stripped, or not Etoki"
  found="$(grep '^__Z' "$symbols" | c++filt | grep -E "$ciphers" | sort -u || true)"
  rm -f "$symbols"
  [ -z "$found" ] || fail "encryption code in $app:"$'\n'"$found"
  echo "$app: no encryption code from the RAR library"
done
