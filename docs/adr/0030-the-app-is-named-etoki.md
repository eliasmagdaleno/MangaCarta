# ADR-0030 — The app is named Etoki

- **Status:** Accepted (2026-12-15)
- **Related:** [ADR-0023](0023-the-app-is-named-mangacarta.md)

## Context

The owner chose Etoki on 2026-12-15 and approved the rename plan that day.
The naming investigation and rollout are recorded in the
[rename plan](../superpowers/plans/2026-12-15-etoki-rename.md).

## Decision

The product is named **Etoki**. Its home-screen name is **Etoki** and its App Store
name is **Etoki: Manga & Comic Reader**.

The compatibility identifiers frozen by ADR-0023 remain unchanged. This includes
the bundle and background task identifiers and MyAnimeList redirect scheme.
Keychain services, imported file type identifiers, saved data keys and filenames,
repository and Host API formats, and analytics infrastructure names also stay unchanged.

Reader-facing text changes only the product name. Existing consent remains valid:
the analytics notice version stays at 1; Source disclosures compare declarations;
repository signing trust compares keys and sequences, rather than displayed text.

The GitHub repository keeps its name and the privacy policy keeps its address.
Target, scheme, module, directory and test target names remain MangaCarta in the
reader-facing slice; any code-name rename is a separate change under the plan.

## Consequences

Readers see the new name while upgrades retain the same app container, credentials
and settings. Historical decision records remain intact, with an amendment to
ADR-0023 pointing here. Publishing the renamed privacy policy is a separate PR
requiring the owner's wording approval.
