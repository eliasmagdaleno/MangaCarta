# Updates accessibility audit investigation — #442

2026-12-04. Code: `1397133` on `eliasmagdaleno/updates-audit`.

## Findings

The strongest explanation for the original flake is interference between checks in
one native accessibility audit. In a failing combined audit, the screenshot taken
before the call shows the scroll at its bottom; the native failure screenshot and
accessibility tree show a different offset (75%), with Today beneath the navigation
bar. The finding is `elementDetection` (raw value 2), with no associated element.
Its description says visible text should be represented through accessibility.
The audit does not identify the OCR word or supply a highlighted element, so the
precise internal mismatch remains an inference, not an identified text node.

Waiting for both fixture Works to finish fetching did **not** resolve this: the
combined audit failed in all three subsequent runs. Separating Dynamic Type into
its own final pass, after the other checks, passed the same sequence three times.
Every previously enabled scrolled audit type still runs. No retries, new excluded
types, or nil-element acceptance were introduced.

A separate production loading-state defect can produce the same finding. While
fetching, Updates drew chapter placeholders but hid them from accessibility; only
the small spinner/text row had the loading label. Holding the second fixture
request open reproduced the nil-element finding. Grouping the placeholders and
spinner into one labeled element makes its accessible frame cover all visible
loading text and preserves the spec's single loading announcement.

CI run [46544472764](https://github.com/eliasmagdaleno/MangaCarta/actions/runs/46544472764)
contains the identical original finding; no artifacts were retained. Run
[47298662568](https://github.com/eliasmagdaleno/MangaCarta/actions/runs/47298662568)
passed it. The issue therefore is not exclusive to the local runtime.

## Verification

All local tests used iPhone 17 Pro / iOS 26.5, parallel testing enabled and a
dedicated `.audit-derived` directory. Counts below are executions, including
deliberate repeated diagnostic runs; failures were never retried into a pass.

| Investigation | Passed | Failed |
|---|---:|---:|
| Unchanged original test | 1 | 0 |
| Original test with failure diagnostics, three iterations | 3 | 0 |
| Original full accessibility class | 3 | 0 |
| Element-detection scroll sweep, 12 audit calls in one test | 1 | 0 |
| Full-type sweep | 0 | 1 |
| Held-loading regression before production fix | 0 | 1 |
| Loading fix plus original combined audit | 1 | 1 |
| Both requests settled, combined audit, three iterations | 3 | 3 |
| Split audits plus loading regression, three iterations | 6 | 0 |
| Final full accessibility and Updates UI classes | 18 | 0 |

The full-type sweep failed on the previously documented initial-position
Yesterday Dynamic Type finding, not a new excluded issue. The held-loading
regression also asserts the announced Work/count and a frame taller than a lone
44-point placeholder. Mutation baseline: two tests passed.

SwiftLint and `git diff --check` passed. No compiler warnings were introduced in
the three changed Swift files; existing warnings elsewhere remain. This change
uses APIs/language syntax available to CI's Swift 6.0 toolchain, but CI and a
physical VoiceOver session were not run here. The full unit suite was not run for
these UI-only changes.

## Mutation proof and limits

See [definitions](updates-accessibility-mutations.json) and the generated
[table](updates-accessibility-mutations.md).

- U1, restoring the old loading accessibility frame: **KILLED** by the new loading
  regression.
- U2, recombining the audits: **SURVIVED** its single run (now KILLED; see the 2026-12-07 addendum below). The original failure is
  intermittent; this experiment does not provide deterministic protection for
  audit sequencing, and must not be represented as killed.

The split-audit result is evidence of improvement, not proof that every instance
of the native audit flake is eliminated. Confirmation on CI's device/runtime is
still needed before closing #442.

**2026-12-07 addendum: U2 is now KILLED, by a rule rather than by the race.** The
audit helper in `AccessibilityAuditUITests` records when a test scrolls, and fails
at once when a later audit asks for Dynamic Type and element detection in the same
call. U2 asks for both after `scrollUp`, so it fails on every run with
`[updates-scrolled] audit Dynamic Type and element detection in separate calls on a
scrolled screen (#442)`. A kept-logs run confirmed that message was the only failure,
with no native finding. This guards the split itself; it does not reproduce the
native race, which still cannot be triggered on demand. The linked table is
regenerated with both mutations killed.

## Local evidence

Compact proof is retained under `.audit-evidence/proof/` in this worktree:

- `original-failure-before-audit.png` and `original-failure-during-audit.png` show
  the geometry change within the combined call.
- `original-failure-metadata.txt` preserves the native issue type/description and
  accessibility tree; `loading-failure-metadata.txt` covers the held request.
- `loading-before.png` and `loading-after.png` show the production loading state.
- `split-scrolled.png` and `split-dynamic-type.png` show the independent passes.
- `*-summary.json` files preserve test counts/failures, including mutation results;
  CI excerpts preserve the passing and failing original-test records.

Raw results, derived data and mutation scratch are removed after compact proof is
exported. Screenshots and metadata are local review artifacts, not repository assets.

Reproduction/verification commands:

```sh
xcodebuild -scheme MangaCarta \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -parallel-testing-enabled YES -derivedDataPath "$PWD/.audit-derived" \
  test -only-testing:MangaCartaUITests/AccessibilityAuditUITests \
  -only-testing:MangaCartaUITests/UpdatesUITests

python3 -I scripts/mutate.py docs/superpowers/specs/updates-accessibility-mutations.json \
  --destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  --derived-data "$PWD/.audit-derived" \
  --report docs/superpowers/specs/updates-accessibility-mutations.md
```
