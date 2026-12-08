# Pinned RAR dependency feasibility — implementation gate

Checked by read-only source inspection on 2026-12-08 against fetched `origin/main`
`99b33f8`. No package resolution, executable upstream tools, build, test or native validation
was run. Context7 resolved only unrelated Rust wrappers; it has no matching Swift documentation.
GitHub's tag reference independently returned commit `7216007a38ac122dbdeae26cfdaf7f10775c868f`
for `mtgto/Unrar.swift` tag `0.5.4`.

All upstream links below are pinned to that commit. Line numbers refer to those files.

## Findings

| Requirement | Exact evidence | Finding |
|---|---|---|
| RAR4/RAR5 source, package | [Package.swift](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Package.swift), tools 5.3, product `Unrar`, dependent C target `Cunrar`, C++11; `unpack.cpp` includes older and RAR5 implementations | Source exists; this does **not** prove Xcode 16.4 compilation. |
| Archive flags | [Archive.swift](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Unrar/Archive.swift):20–42 | Public `isVolume`, `isFirstVolume`, `isHeaderEncrypted`; reject volume/header-encryption before listing. No public solid flag. |
| Entry safety metadata | [Entry.swift](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Unrar/Entry.swift):7–37 | Exposes name, sizes, encrypted/directory, CRC, dates. Drops `HostOS`, `FileAttr`, `RedirType`, split flags and dictionary size. Equality compares filename only, so duplicate paths cannot address distinct entries reliably. |
| Metadata available underneath | [unrar.h](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/include/unrar.h):50–54, 78–114; [dll.cpp](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/dll.cpp):274–333 | C header exposes split, encrypted, solid, directory, host/attributes, `DictSize`, `RedirType`. RAR4 Unix symlinks become redirects in `arcread.cpp`:308–315; RAR5 redirects parsed around 1174–1183. Wrapper cannot prove symlink/hardlink/special-file rejection. |
| Bounded listing | `Archive.swift`:45–75 | Builds the entire array before returning; no entry-count callback. A non-success `RARProcessFile(...RAR_SKIP...)` terminates the loop and returns a partial list instead of throwing. Post-list checks neither bound listing memory nor prove complete listing. |
| Extraction convenience | `Archive.swift`:182–191 | `extract(entry) -> Data` preallocates advertised size and appends without checking budget during extraction. Never use this convenience overload. |
| Extraction callback | `Archive.swift`:115–180, especially 131–135; [rdwrfn.cpp](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/rdwrfn.cpp):154–190 | Handler receives chunks and `Progress`; `progress.cancel()` makes the wrapper return -1, and C exits with user-break. A checked accumulator can refuse a chunk **before append**, so it can bound retained output during the selected entry's extraction. However, wrapper constructs `Data(bytes:count:)` **before** invoking handler; it cannot enforce a limit before that copy. Distinguish retained output from transient chunk/decoder memory. |
| Decoder allocation | [unpack.cpp](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/unpack.cpp):78–155; `extract.cpp`:902–923; `options.cpp`:12–13 | Dictionary allocation happens before output callbacks and may greatly exceed page output. Default dictionary limit is 4 GiB. Wrapper discards `DictSize` and cannot preflight it. A page-size check alone is no memory-safety proof. |
| Chunk size | [unpack50.cpp](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/unpack50.cpp):320–359, 510–547; `unpack30.cpp`:597 | Normal writes can span dictionary areas; filter writes use separate paths. Normal RAR5 output clamps to declared destination size, but that is not a universal bound on every write path or decoder allocation. No small fixed callback chunk maximum is established by this inspection. |
| Solid replay | `Archive.swift`:159–179; `dll.cpp`:343–407; `rdwrfn.cpp`:159 | Wrapper reopens from the start for each requested entry, skips predecessors, installs callback only at target. C actually decompresses skipped solid entries but suppresses `UCM_PROCESSDATA` for `RAR_SKIP`. Prior solid entries therefore have no adapter cancellation/output-budget callbacks. Successful later-page extraction and bounded replay cannot be assumed from the wrapper. |
| Volume callbacks | `Archive.swift`:138–145; [volume.cpp](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/volume.cpp):205–286 | Wrapper ignores volume messages and returns 0; C requires -1 to refuse. Public archive volume rejection is necessary but does not make this a refusing callback. C listing can follow volumes (`dll.cpp`:229–257, 351–364). |
| Password callbacks | `Archive.swift`:138–145; [extract.cpp](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/extract.cpp):1287–1318 | Wrapper supplies no password and leaves the zeroed buffer empty, leading to missing-password failure; it does not explicitly return -1. A C adapter can explicitly refuse both narrow/wide requests and map the reason without prompting. |

**Conclusion:** the unmodified **public Swift wrapper alone** cannot satisfy the accepted
safety contract. Chunk cancellation is real and useful; claiming no streaming API exists would
be wrong. Claiming the complete contract is satisfied by advertised-size checks plus that
callback would also be wrong. These are technical integration blockers, not a reason to drop
accepted rejection rules, reject all solid archives, increase limits, or change package pins.

## Direct C direction — coordinator accepted 2026-12-08

1. **Authorized narrow direction, visibility/linkage unproved:** retain the exact package/product and
   app-target-only integration; make `RARArchiveReader.swift` the sole dependency boundary and
   use its pinned **Cunrar C module** directly for listing and `RAR_TEST` processing. Install
   callback in `RAROpenArchiveDataEx` before opening; explicitly refuse both volume and password
   messages. Validate metadata before any decompression, reject redirects and non-regular Unix
   modes, increment entry count before appending, check every read/process status, and inspect
   raw output pointer/count before making a Swift copy. For solid predecessors use `RAR_TEST`
   with a discarding budget-aware callback, never silent `RAR_SKIP` in extraction mode. Validate
   ordinal/name/size again on each reopened handle; retain one requested page, never all pages.
   Direct transitive `Cunrar` import through the `Unrar` product is **not compiled/proven here**;
   first separately authorized feasibility build must prove that Xcode target visibility and
   linkage work without modifying the pinned package. If not, stop rather than add a new
   dependency, vendor a fork, or change target scope. Coordinator sets the maximum advertised dictionary to **128 MiB**, converting C `DictSize`
   **KiB** with checked multiplication by 1024 on every header before any RAR_TEST/replay.
   The additional PPM allocation finding below remains a blocker to broad implementation.
2. Ask upstream for a bounded listing/raw callback/metadata API, then seek an explicit amendment
   to the accepted pin if the owner wants that route. This cannot satisfy the **current exact
   pin** by itself. No version substitution is authorized.
3. A custom RAR4/RAR5 metadata parser alongside the wrapper could preflight flags, but duplicates
   the highest-risk parser and still does not fix suppressed solid replay callbacks. Do not
   implement this as an automatic workaround.

## Accepted engineering rulings and current remaining gates

- CI is a different host: preserve available-runtime accommodation but require an explicit
  **iOS18.5** simulator under **Xcode16.4**, parallel YES, failing clearly if unavailable.
  Local invocations remain iPhone17Pro/iOS26.5/parallelYES. Record the actual Swift compiler
  version and project language mode, not an asserted Swift6.0 version string.
- **32 MiB staging reserve** is accepted; check it plus remaining declared output before RAR
  metadata/page extraction. Missing capacity is recoverable failure, never infinite space.
- Absent format defaults **zip**, old PDF display is inferred from existing page storage/filename,
  and new PDFs explicitly store **pdf**. Do not rewrite records, IDs, pages or PDF rendering.
- **Current permission:** prepare minimal exact package/project/lock and sole-boundary source;
  no resolve/build/test/native commands or Secrets access until explicit exclusive lease.
  Then only one minimal app build/typecheck/linkage probe and compact evidence; stop for review.

## Additional pinned allocation inspection — broad implementation blocker

All paths below are under `Sources/Cunrar/` at the same pinned revision.

- [`model.cpp`:571–596](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/model.cpp#L571):
  `ModelPPM::DecodeInit` reads a **byte** `MaxMB` from the compressed stream on model reset,
  then calls `SubAlloc.StartSubAllocator(MaxMB+1)`. `unpack30.cpp`:639–643 reaches it from
  the PPM block discriminator. `unpack.hpp`:403 defines `GetChar()` returning `byte`.
  The resulting nominal request can therefore be **256 MiB**, independently of a small
  advertised header dictionary or output size. This occurs before output callbacks.
- [`suballoc.cpp`:8–9,79–101](https://github.com/mtgto/Unrar.swift/blob/7216007a38ac122dbdeae26cfdaf7f10775c868f/Sources/Cunrar/suballoc.cpp#L79):
  computes `t = SASize << 20`, then allocates `t / 12 * UNIT_SIZE + 2 * UNIT_SIZE`, with
  `UNIT_SIZE = max(sizeof(RARPPM_CONTEXT), sizeof(RARPPM_MEM_BLK))`. Pointer-bearing structures
  can make actual allocation exceed the nominal MiB request. No `DictSize` comparison or
  application budget hook exists here. Exact ABI allocation bytes have **not** been measured.
- `unpack50.cpp`:192–222,330,491 caps RAR5 filter block lengths at `MAX_FILTER_BLOCK_SIZE`
  and filters at `MAX_UNPACK_FILTERS`; `unpack.hpp`:9,24 sets **8192** and **4 MiB**.
  Source/destination vectors can coexist, in addition to dictionary/output buffers.
- `unpack30.cpp`:385–435 bounds distinct filter prototypes and pending stack against
  `MAX3_UNPACK_FILTERS` (**8192**, with `>` checks permitting a boundary item);
  VM bytecode length is below 65536 at 473–486. `rarvm.cpp`:18 allocates `VM_MEMSIZE+4`,
  `rarvm.hpp`:4 sets 256 KiB. These are separate bounded allocations, not covered by DictSize.
- `unpack.hpp`:26–28 and `unpack50.cpp`:409–412 document 4 MiB normal write batching.
  This narrows the earlier normal-path uncertainty; it is not a universal decoder-heap bound
  or an application check before every wrapper copy. Raw callbacks remain the chosen boundary.

**Finding:** input-controlled PPM allocation evades the approved header dictionary preflight.
Do not broaden implementation on the claim that the 128 MiB dictionary check or one-page
buffer tests bound C heap. Public C API `unrar.h` exposes no PPM allocator ceiling/callback.
Resolving this while preserving the exact package may require a separately reviewed resource
policy or more feasibility work; no decoder patch/fork or silent format exclusion is authorized.
This does **not** prevent a no-execution module-visibility/linkage build probe.

## Fixture provenance options inspected read-only

1. **Preferred:** self-create archives from the project's original tiny PNG/XML payloads, with
   an already legally usable RAR4-capable creator and a RAR5-capable creator. No creator install,
   execution, purchase or licence acceptance occurred here. Existing access to such a creator,
   its exact version/licence entitlement and creation commands remain prerequisites; in
   particular, do not assume a current RAR executable can author RAR4. Preserve payload/archive
   hashes, original-content grant and actual successful decoder tests later. Product stays a
   decompressor; no creation tool is distributed.
2. **Candidate only, not cleared for copying:** libarchive at commit
   `f647bd6a5103f407d63ef7f447ac103ec3d43dac` has
   [`test_read_format_rar.c`](https://github.com/libarchive/libarchive/blob/f647bd6a5103f407d63ef7f447ac103ec3d43dac/libarchive/test/test_read_format_rar.c)
   and [`test_read_format_rar5.c`](https://github.com/libarchive/libarchive/blob/f647bd6a5103f407d63ef7f447ac103ec3d43dac/libarchive/test/test_read_format_rar5.c)
   under explicit BSD-style notices; the basic RAR test describes original small text, not
   manga. However, [COPYING](https://github.com/libarchive/libarchive/blob/f647bd6a5103f407d63ef7f447ac103ec3d43dac/COPYING)
   says individual notices control and its blanket wording specifically covers C sources and
   documentation. This inspection does **not** establish a licence grant for the corresponding
   binary/uuencoded archive payloads, and these are not suitable image-import fixtures as-is.
   Do not infer binary redistribution rights from the neighboring C test's notice. A specific
   fixture licence/content provenance must be verified before copying.
3. The pinned wrapper's own archives likewise have no established per-payload creation/right
   record from this inspection. Do not automatically redistribute them as legal image fixtures.

Only public source text/metadata were read; no archive creator or upstream executable was run,
no candidate fixture was decoded, and no fixture was added to this repository.
