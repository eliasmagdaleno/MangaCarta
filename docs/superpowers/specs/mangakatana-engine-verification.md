# MangaKatana verification checkpoint

Implementation checkpoint: 2026-12-06 (native validation pending; parser review applied).

- Engine worktree `/Users/eliasmagdaleno/mangacarta-sources-mangakatana`, branch `mangakatana-engine`,
  commit `2c20c67` (initial implementation `82eb0f0`), based on fetched published
  `e54f853d63c78bf4945f722b94ddb317ded16c6a`. Both author and committer are proxy-link
  `<332702946+proxy-link@users.noreply.github.com>`. Never pushed.
- Engine SHA-256 `d0a9b92d13631ee4bc492761e1dc788e5a121c3169b14ba7d8121113cbbc05d7`;
  app fixture and both candidate indexes pin the same exact bytes.
- App implementation commit `aba99b3` on `eliasmagdaleno/mangakatana-engine`. New test file
  now has 32 XCTest definitions and the exact four xcp project entries. No production Source registration.
- [Acceptance brief](mangakatana-engine-worker-spec.md), [capture provenance](../../../MangaCartaTests/__Fixtures__/mangakatana/provenance.json),
  and [25 behavioral mutations](mangakatana-engine-mutations.json) are committed.

## Completed without simulator use

| Check | Result |
|---|---|
| `node --check` | PASS |
| Direct isolated JS probes over real captures | 35 Hot Manga entries, 20 search/latest/new rows, 235 chapters, 18 ordered reader pages |
| Synthetic isolated JS assertions | PASS: finite popular, short-page cursor sequence, chapter identity, later-404, rating mappings, malformed/off-list arrays, inert string escapes |
| `swiftc -frontend -parse MangaCartaTests/MangaKatanaEngineTests.swift` | PASS (syntax only) |
| Changed-file `swiftlint lint --strict` | 0 violations |
| `scripts/mutate.py ... --check` | All 25 exact edits valid; no execution |
| Engine index diff | Only appended MangaKatana bundle; all prior entries/engine files preserved |
| Engine fetch before checkpoint | Published origin/main remains e54f853 |

No xcodebuild, simulator actions, mutation execution, app/device reading or image downloads have run.
Native test counts, mutation outcomes and compiler warnings have **not** been established.

Independent parser review reproduced inactive HTML-comment scripts being mistaken for active arrays.
A new isolated Node assertion failed before the fix (`Ambiguous MangaKatana page arrays`) and passed
after excluding HTML comments while preserving active-script raw text. Native regression
`testInactiveHTMLCommentScriptDoesNotOverrideActiveReaderArray` and MK25 guard this behavior.
Regexp-expression decoys that resemble declarations remain unsupported and explicitly fail closed;
the malformed-array native test covers this without introducing a general JavaScript parser.

## Outstanding after explicit coordinator lease grant

1. Fetch/merge current app origin/main without rebasing or losing the test registration.
2. Copy ignored main Secrets.xcconfig without printing/committing it; check free disk before every build.
3. Run focused 32 XCTest tests through the real runtime/transport/validators, fix any compile/harness/engine failures,
   then full MangaCartaTests (report XCTest and Swift Testing separately), 25 mutations with kept logs and actual
   named failing assertions/nonzero counts, restored focused tests and build, strict lint and new-warning check.
4. Use own derived data under this worktree; exact `iPhone 17 Pro,OS=26.5`, parallel testing YES. No UI/live suites.
   Report below 6 GiB; stop below 4 GiB. Keep compact result summaries/assertions; remove only own raw outputs/secret.
5. Fetch engine origin/main again, merge newly published bundles without overwriting their bytes/pins. Recheck fixture
   copies/index preservation and both identities/hashes, commit proof, clean both worktrees, release lease and send one
   worker_done. No push, PR, merge, publish or simulator/worktree deletion.

Only departure from the input's path: `origin/main:docs/superpowers/handoff/2026-12-04-codex-coordinator.md`
is archived; the actual live handoff is `2026-12-06-coordinator-running.md`, read for existing Referer evidence.
