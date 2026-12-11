# EPUB parser slice 1 verification

Scope and acceptance rules are owned by the [plan](../plans/2026-12-09-epub-folders.md#slice-1--epub-parser-and-safe-xml),
with the accepted no-picture rule in [design Amendment 1](2026-11-09-local-formats-cbr-epub-folders-design.md#amendment-1--epub-and-folder-owner-answers-2026-12-10).
The implementation used the versions on `origin/eliasmagdaleno/epub-answers` (PR #489), without merging that branch.

## Static checks before the build lease

- Base: `8073d67`; clean worktree at dispatch, and that commit is an ancestor of the implementation.
- Tests were written before the parser. Execution of the red and green stages is deferred under the
  explicit no-build/no-simulator lease restriction. No passing simulator test count is claimed yet.
- Production parser, safe XML, ComicInfo, ZIP seam and reading-mode model pass macOS `swiftc -typecheck
  -swift-version 6` together.
- New Swift Testing test bodies and existing ComicInfo tests also pass macOS typechecking with the
  Xcode Testing framework and macro plugin. Only temporary copies were used: `@testable import
  MangaCarta` was removed to check them with the production source, and the UIKit drawing function
  was replaced by a small Data-returning stub. This does **not** validate UIKit drawing or simulator
  behavior.
- `xcp add-file` registered all three new test files. The project diff is twelve additions with no
  synchronized-group reformatting.
- Mutation manifest: [28 mutations](epub-folders-slice-1-mutations.json). Selectors name the declared
  `EPUBPackageTests`, `UntrustedXMLTests`, and `ZipArchiveReaderTests` types, not file names.

## Untrusted-input checks in this slice

This maps implementation evidence to [plan section 4](../plans/2026-12-09-epub-folders.md#4-untrusted-input);
that section owns the limits.

| Plan row | Implementation evidence / verification |
|---|---|
| ZIP count, size, ratio, ZIP64, encryption | Existing `ZipArchiveReader` guards and tests retained. EPUB delegates entry reads to it. |
| Dishonest stored size | `data(for:)` checks stored compressed/output size equality before the zero-length return; regression includes zero and both mismatch directions. |
| Reused picture budget | `PackageParser.read()` sums `uncompressedSize` for each kept spine page before returning the package; no writes occur in this slice. |
| Page ceiling | The spine loop checks kept plus skipped page count before resolving the next linear item. |
| Repeated spine reference | A set rejects repeated `idref` values, including non-linear references. |
| Fallback cycle | A visited set rejects cycles before dereferencing again. |
| XML entry sizes | `xml` checks declared size before `archive.data(for:)`; `UntrustedXML.parse` independently checks actual bytes before creating `XMLParser`. Page documents also consume the aggregate budget per document use. |
| XML depth and elements | Synchronous delegate counts and aborts before calling the consumer for an over-limit element. |
| Entity expansion | First internal declaration records `forbiddenEntity` and aborts; no consumer runs after that error. |
| External entity / DTD | `shouldResolveExternalEntities = false`, policy `.never`, and resolver returns nil. Tests include a real temporary-file marker and ordinary XHTML doctype/named entities. No network client exists here. |
| EPUB link traversal | Query/fragment stripped; encoded separators refused; one percent decode; scheme/absolute/NUL/backslash refusal; parent component refuses an empty stack. Internal parent links remain valid. |
| Ambiguous names | Canonically equivalent entry names are refused before resolving links. Lookup is case sensitive, with Unicode canonical normalization. |
| Network/file/data pictures | Link resolver rejects before entry lookup, including encoded schemes. |
| Protected EPUB | Protection checked before container/OPF; protection-marker files refused, bounded encryption XML parsed, every encrypted resource requires one of the allowed methods, malformed/missing methods refused. `rights.xml` alone remains allowed. |
| ZIP traversal, generated filenames, symlink payload, image pixels, disk reserve, directory input | ZIP traversal checks retained; import-specific output naming, decode/pixel/space checks and directory handling are slice 2. This parser is deliberately uncalled and writes nothing. |
| Folder symlinks, traversal, count/depth | Folder slices only; no folder code added. |

## Deviations and remaining runtime proof

- The fallback-cycle mutation substitutes skipping for cycle refusal instead of removing the visited
  guard and hanging a test process. It verifies the refusal result without deliberately timing out.
- The external-loading mutation disables all three independent barriers together; changing just one
  would be equivalent because the other two still prohibit external reads.
- Additional mutations cover page count, aggregate page-document bytes, element/byte limits, majority
  skipping, drawn SVG content, skipped counts, and an earlier invalid encrypted resource.
- Import wiring, UI, Info.plist, file types, image decoding, and folder work are absent as required.

Focused simulator tests, all `MangaCartaTests`, and mutation results/table must be recorded after the
coordinator grants the build lease. These checks have not run before that grant.
