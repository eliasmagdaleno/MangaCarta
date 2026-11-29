Slice 4, turn 4: make the new accessibility audit gate, then the mutation audit. This is the last turn before the PR.
Same constraints and simulator as the original spec (`docs/superpowers/specs/local-matching-slice4-worker-spec.md`;
simulator id 0991DA94-D85C-4F39-BE93-603AC150D80A only). Branch `eliasmagdaleno/local-matching-slice4`, from `16e3c1b`.
Commit locally; don't push.

## A. `LocalMatchingUITests.audit` must fail by default

Today `audit(_:screen:)` (`MangaCartaUITests/LocalMatchingUITests.swift` ~line 101) calls `XCTFail` only when the issue's
element has one of six identifiers, and returns `true` for everything else. So an issue on "Use this match", "Search
again", "Search by another title…", the title editor, the row text, Done, the Combine warning or any element-less issue
passes silently. Invert it:

1. Every issue fails (`XCTFail` naming screen, `compactDescription`, element label and identifier, or "no element"),
   the way `AccessibilityAuditUITests.audit` does.
2. If a specific finding must be tolerated, add it to a small, explicit allow-list: each entry matches on issue **type**
   plus element identifier or label (never type alone, never "any element-less issue"), and carries a one-line reason
   in a comment. An allowed issue returns `true` without failing; nothing else is swallowed.
3. Run the two tests at AccessibilityXL. If findings appear on slice 4's own controls, **fix the view**
   (`LocalMatchSheet.swift`, the section in `MangaDetailView.swift`), don't allow-list them. Allow-list only findings on
   UI this slice didn't add, and name the view they come from in the reason.
4. Also audit the Combine warning state and the `.done` state (one `audit` call each, in the existing tests, no new test).
5. Positive control: in your report, say what happened when you temporarily removed a slice 4 control's accessibility
   label (or similar) — the audit must fail. Don't commit that change.

## B. The Updates audit failure — not yours to fix

`AccessibilityAuditUITests.testUpdatesScreenPassesTheAccessibilityAudit` fails locally at line 140
(`[updates-scrolled] Potentially inaccessible text: no element`). Claude checked: it fails identically on `main`
(`a520c45`) on iOS 26.5, and CI's hermetic UI job (iOS 26.2), which runs all of `AccessibilityAuditUITests`, is green on
`main`. It is filed as issue #442. **Don't touch it.** In your evidence, run `AccessibilityAuditUITests` and report that
test as "known, #442"; every other test in the class must be green.

## C. Mutations (original spec, Evidence §4)

Write `docs/superpowers/specs/local-matching-slice4-mutations.json` with **at least 13** mutations, `"runner": "swift"`,
each an exact `old` → `new` in production code (not tests), each naming the narrowest test(s) that should catch it.
Unit tests (`MangaCartaTests/...`) wherever a unit test can catch it; UI tests only where only they can (they are slow,
so keep those few). Required:

1. Ambiguous candidates pre-selected.
2. Cancel on the Combine warning writes something (e.g. calls `confirm`).
3. Combine doesn't pass `combine: true`.
4. The Combine warning text changed or not taken from `LocalMatchingCoordinator`.
5. Unmatch runs without the confirmation step.
6. `confirm` pins the Work (this replaced the "default-to-Local" check in turn 3 — the pin test must catch it).
7. Composed `sourceAvailable` always `true`.
8. `requestMetadata` not wired (no queue wake).
9. No-result treated as a match (e.g. a selection is made, or "No confident match" not shown).
10. A network error persists something.
11. `providerTitle` taken from `matchedTitle` instead of `titles.first ?? matchedTitle`.
12. `searchAgain` searches with the Work's evidence again instead of only the editor's spellings.
13. The `.done` guard removed, so a second `confirmSelection()` calls `confirm` again.

Validate with `python3 -I scripts/mutate.py docs/superpowers/specs/local-matching-slice4-mutations.json --check`, then
run it with `--report docs/superpowers/specs/local-matching-slice4-mutations.md` and paste the table. ERROR is not KILLED:
fix the mutation's `old` string or its build. A SURVIVED means a test is missing: add the test (in a test file the slice
already added or changed), then rerun. Mark `"equivalent"` only with a reason that holds up. Commit the JSON and the
report.

## Rules

- Existing tests outside this slice pass **unmodified**. `git diff 16e3c1b -- MangaCartaTests/ MangaCartaUITests/` should
  touch only `LocalMatchingUITests.swift` and the slice's own unit test files.
- Merge `origin/main` before the final run if it moved.

## Evidence

Build; full unit suite (`-only-testing:MangaCartaTests`) with XCTest and Swift Testing counts separately; hermetic UI
`LocalMatchingUITests`, `AccessibilityAuditUITests` (Updates test reported as #442), `LocalImportUITests`,
`DetailSectionsUITests`; SwiftLint on changed files
(`git diff --name-only origin/main...HEAD | grep '\.swift$' | xargs swiftlint lint`); the allow-list with its reasons (or
"empty"); the item A.5 positive control result; the mutation table; commit SHAs; whether a main merge happened.

Report `succeeded` only if A and C are done in full. A red suite (other than #442), a skipped mutation run or an
unjustified SURVIVED means `failed`.
