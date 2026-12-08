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

## Bounded alternatives for coordinator review

1. **Recommended feasibility direction, not yet approved:** retain the exact package/product and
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
   dependency, vendor a fork, or change target scope. A maximum accepted dictionary budget also
   needs a recorded technical decision before implementing this path.
2. Ask upstream for a bounded listing/raw callback/metadata API, then seek an explicit amendment
   to the accepted pin if the owner wants that route. This cannot satisfy the **current exact
   pin** by itself. No version substitution is authorized.
3. A custom RAR4/RAR5 metadata parser alongside the wrapper could preflight flags, but duplicates
   the highest-risk parser and still does not fix suppressed solid replay callbacks. Do not
   implement this as an automatic workaround.

## Other review gates

- **CI toolchain/destination conflict:** current workflow uses `macos-15`, unselected image Xcode,
  dynamically chosen iPhone, and parallel testing disabled. Local instructions require iPhone
  17 Pro / iOS 26.5 and parallel YES for every invocation. Xcode 16.4 cannot run that newer
  simulator runtime. Coordinator must record a CI-only destination exception using an available
  iOS 18.x simulator (explicit runtime), while retaining the exact local destination. Do not
  silently claim both constraints can hold in one Xcode 16.4 invocation.
- **Legacy format interpretation:** accepted schema says absent `format` decodes to `zip`.
  Existing vector and legacy raster PDF records also lack it. Plan keeps that decoding default,
  writes `.pdf` for new PDF imports, and derives a display label for old PDFs from existing page
  storage/filename without rewriting records. Confirm this interpretation at review if all old
  PDFs are expected to expose stored `.pdf` instead; that would differ from literal defaulting.
- **Fixture provenance:** upstream tests contain RAR binaries, but inspection establishes neither
  creation commands nor separate content ownership for every fixture. Do not automatically
  redistribute them as legal image fixtures. Plan uses original generated images/XML and
  self-created genuine RAR4/RAR5 archives with recorded creator/tool rights and hashes. No
  archive creator was installed or executed during planning; fixture production remains owed.
