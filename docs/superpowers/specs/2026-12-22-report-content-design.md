# Reporting Sources and content

**Status: partly decided, 2026-12-22.** The owner approved two items for version 1: "yes, add the report link and
install notice to version 1". Everything else below is an unapproved proposal and is not built.

| Item | Status |
|---|---|
| "Report a problem" email link, in Settings and on each Source's row | **Approved and built**, as a smaller form of option 1. |
| One-sentence notice and confirm button before every Source install | **Approved and built** ([ADR-0003 Amendment 18](../../adr/0003-extension-substrate.md)). Not part of the original proposal; it answers the 4.7.3 row. |
| Options 2 and 3 (web form, app endpoint) | Not approved. |
| Block Source, title blocking, unblock | Not approved. |
| Reason choices, title and reader menus, content IDs in a report | Not approved. |
| Source index with universal links (4.7.4) | Not approved. |
| Response times and retention (questions 3 and 5 to 10) | Unanswered. |

What the built link sends: the reader's own words, the Source's name, id (its `localId`) and version, and the app
version. The id is not the qualified id, which contains a random per-device repository UUID. It uses the address the
privacy policy already publishes. The reader sees the draft and sends it from their own mail app; with no mail account,
a sheet shows the address and the text to copy.

The original proposal follows unchanged. Its recommendation (option 2) was not taken.

---

Proposal, 2026-12-22. Owner answers required before implementation.
The owner has decided that installable JavaScript Sources are in version 1.
This proposes reporting, not removal of plug-ins from the release.

## Rules and current evidence

All rule links below are Apple's live official guidelines, read **2026-12-22**.
“Partial” means code exists, not that Apple has accepted it. Paths are relative to the repository root.
The requirement column paraphrases Apple; the evidence and proposals are our assessment.

| Rule (official URL) | Requirement | Etoki evidence / status |
|---|---|---|
| [1.2](https://developer.apple.com/app-store/review/guidelines/#user-generated-content) | Filter posts; report offensive content; respond promptly; block abusive users; publish contact details. | No posting service. Direct application uncertain; 4.7.1 independently applies. Filter partial (A); reporting/response missing; Source disable exists (B), not user blocking. Contact published in policy (C). |
| [4.7](https://developer.apple.com/app-store/review/guidelines/#mini-apps-mini-games-streaming-games-chatbots-plug-ins-and-game-emulators) | Developer remains responsible for plug-ins and legality. | Runtime downloads/runs software (D). No exemption for reader-added URLs; compliance unconfirmed. |
| [4.7.1](https://developer.apple.com/app-store/review/guidelines/#mini-apps-mini-games-streaming-games-chatbots-plug-ins-and-game-emulators) | Privacy compliance; objectionable-material filter; reporting; timely responses; abusive-user blocking; 3.1 payment compliance. | A/B partial; reporting and response process absent. No social users or purchases identified. Source blocking is a proposed analogue, not confirmed equivalent. |
| [4.7.2](https://developer.apple.com/app-store/review/guidelines/#mini-apps-mini-games-streaming-games-chatbots-plug-ins-and-game-emulators) | Native APIs/technologies need Apple's prior permission. | Host capabilities (D) need review; no permission confirmed. A limited bridge alone proves no exemption. |
| [4.7.3](https://developer.apple.com/app-store/review/guidelines/#mini-apps-mini-games-streaming-games-chatbots-plug-ins-and-game-emulators) | Explicit consent each instance before sharing data/permissions with individual software. | Request data crosses bridge (D). Special disclosures exist (E); ordinary installs lack equivalent acknowledgement. Sufficiency unconfirmed. |
| [4.7.4](https://developer.apple.com/app-store/review/guidelines/#mini-apps-mini-games-streaming-games-chatbots-plug-ins-and-game-emulators) | Software/metadata index with universal links to every offered item. | Repository rows exist (B); not universal links. URL handler handles widgets/files (F). Gap; arbitrary repositories make scope unresolved. |
| [4.7.5](https://developer.apple.com/app-store/review/guidelines/#mini-apps-mini-games-streaming-games-chatbots-plug-ins-and-game-emulators) | Identify above-rating software; restrict underage access using verified/declared age. | Declared classes and age gate exist (E). Partial: relies on truthful Source declarations; no numeric rating mapping verified. |
| [2.5.2](https://developer.apple.com/app-store/review/guidelines/#software-requirements) | Container isolation; no downloaded feature-changing code outside permitted exceptions. | D runs downloaded JavaScript. Rely on 4.7 compliance, not sandboxing alone. Container audit outside this proposal. |
| [5.2.3](https://developer.apple.com/app-store/review/guidelines/#intellectual-property) | No illegal file sharing or unauthorized third-party media downloads. | No authorization evidence verified. No bundled content is not permission. Audio/video framing makes application to manga uncertain. |
| [5.2.1–2](https://developer.apple.com/app-store/review/guidelines/#intellectual-property) | Secure content rights and service permission; provide authorization if asked. | Owner must establish evidence; reporting cannot supply rights. |
| [1.1.4; 1.2](https://developer.apple.com/app-store/review/guidelines/#safety) | No pornography; incidental web UGC maturity requires default hiding and website opt-in. | A allows adult material after an in-app toggle. Age gating does not cure prohibited content; website opt-in is absent. Applicability of UGC exception uncertain. |
| [1.5](https://developer.apple.com/app-store/review/guidelines/#developer-information) | Easy contact in app and Support URL. | C is indirect in-app contact; deployed Support URL/contact not verified. Add direct contact. |
| [5.1.1–2; 1.6](https://developer.apple.com/app-store/review/guidelines/#privacy) | Disclose collection, retention/deletion; obtain consent; minimize and protect data. | Policy and analytics controls exist (C/G); voluntary reports need their own disclosure and data handling review. |
| [2.1; 2.3.1; 2.3.6](https://developer.apple.com/app-store/review/guidelines/#performance) | Complete review access; disclose functionality; accurate age rating. | Submission notes have placeholders and defer a test repository. Owner must supply a safe review path for plug-ins and reporting. |

Evidence anchors (line numbers at this proposal's commit):
- **A:** `Etoki/Models/AdultContentFilter.swift:14`–19 filters erotica/pornographic ratings; unknown general-source titles pass. `Etoki/Views/SettingsView.swift:12` defaults the switch off. This is not a general objectionable-content classifier.
- **B:** `Etoki/Views/SettingsView.swift:502` Disable/Enable; `:511` Uninstall. `Etoki/Services/SourceLifecycleRegistry.swift:146`–153 changes state while preserving library data. Cached art/library entries may remain: disable is not a complete hide operation.
- **C:** `Etoki/Views/Components/AnalyticsSettingsSection.swift:42` links the privacy policy. [Privacy policy](../../app-store/privacy-policy.md), Contact section, publishes developer email; delivery and monitoring not verified.
- **D:** `Etoki/Services/ExtensionRuntime.swift:447` creates JSContext; `:535` installs capabilities; `:556` passes request data. Host wrappers include `Etoki/Services/HostHTTPJSCapability.swift:5` and `HostBrowserJSCapability.swift:13`.
- **E:** `Etoki/Models/RepositorySettingsViewModel.swift:154` builds class/disclosure copy; `:213` records age answer. `Etoki/Views/SettingsView.swift:573` presents it.
- **F:** `Etoki/ContentView.swift:120`–125 routes widget links and imports. No Source universal-link route or associated-domains declaration found in the app search.
- **G:** `Etoki/Services/AnalyticsRecorder.swift:55` checks eligibility; `:136` records only installed class. [Analytics design](2026-11-09-analytics-design.md) §§2–3 owns allowed events and exclusions.

Corrections to the starting documents (recorded here only; edits are outside this task):
- [Submission copy §4](../../app-store/submission-copy.md#4-review-risks): reporting is required now under 4.7.1, not a fallback if 1.2 is raised. A contact link alone does not close filtering/blocking/response gaps.
- Its 4.7.4 “nothing to index” claim and [ADR-0022 A2](../../adr/0022-no-adult-source-in-the-release-build.md) assertion that the rule has nothing to attach to are unsupported for v1 with installed Sources.
- Its adult-filter mitigation does not resolve 1.1.4. “Takedown requests are honoured promptly” is an unverified operational promise, not shipped machinery.
- [ADR-0003](../../adr/0003-extension-substrate.md) A6's no-bundled-repository choice reduces exposure; it does not remove 4.7 responsibility. Preserve decision history; future changes need amendments.
- Removing repositories from v1 is no longer the owner's fallback. Revise that submission paragraph after answers.

## Shared design for all options

Entry points: Source row menu **Report Source…**; title page menu and reader menu **Report content…**.
The reader uses the actual chapter's Source, not whichever Source is active in Browse. Source reporting also works before install.
Sheet title: **Report to Etoki**. Reason choices: **Offensive content**, **Wrong age label**, **Copyright concern**, **Unsafe Source**, **Other**. Optional field: **What happened?**
Copy: **“Review the details before sending. Etoki does not host this content. We can investigate the Source and help you block it here. We cannot remove files from another website.”**
Show an editable preview, recipient/service, privacy link and Cancel. Never send on opening the sheet.
Include only reason, user-entered text, app version, Source name/qualified ID and bundle version. For content, offer explicit inclusion of listing/chapter IDs and title; show each value first.
Optional public repository/content addresses must be manually approved after removing credentials, query, fragment and private/local hosts. Omit addresses by default; omit rather than guess about sensitive paths.
Never automatically attach images, page-image URLs, files, logs, library/history, search text, cookies, tokens, analytics ID, device ID, account IDs or location. Warn **“Do not include passwords or personal details.”** User text can still contain sensitive information.
Adult reports are allowed only through this deliberate support flow. Never log their contents or emit a reporting analytics event. Existing analytics exclusions stay intact; analytics consent is unrelated to sending a report.
Policy needs a separate voluntary-support section: recipients/processors, email/IP exposure, purpose, retention, deletion contact, and no analytics linkage. Review privacy labels before release. Do not promise anonymous email or zero provider logs.

Local action, independent of sending: **Block Source on this device**. Reuse disable but hide its covers/results, suppress refresh/notifications and prevent cached reader access too; keep progress and offer **Unblock** in Settings.
No social author accounts exist to block. This local Source action is the smallest useful control; Apple has not confirmed it satisfies abusive-user blocking. If Sources later expose users, add user-level blocking.
Defer a separate title block for the smallest version: whole-Source blocking is broader but usable. Removing a title from Library is not blocking. Explain this trade-off; never require a successful report to block.

## Options, smallest first

| Option | Sending and no-mail behavior | Owner needs | Rough implementation and checks |
|---|---|---|---|
| 1. Prefilled email | **Compose email** opens editable mail; **Copy report** and visible contact address if no mail account. Another webmail account works, but no email access means no usable submission route. Never claim Sent merely because mail opened. | Confirm monitored contact (existing public policy address is a candidate), mailbox access, response policy and support privacy text. No app server. | About 7–10 app files plus policy/copy; 3 test files for safe payloads, Source identity, blocking; manual mail/cancel/no-account checks. |
| 2. Private HTTPS form | **Open report form** opens browser with empty URL parameters. **Copy report** lets the reader paste reviewed details. No mail account or service login required; optional reply email. No public issue tracker. | Private form host/provider, HTTPS URL, processor/logging/retention choices, inbox workflow, contact and policy update. | About 7–10 app files plus form/site and policy/copy; 3–4 test files; test no login/mail, offline failure, keyboard/VoiceOver, submission receipt. |
| 3. App submission endpoint | **Send report** submits preview after consent; receipt confirms server acceptance. No mail account; reply email optional. Offline/error preserves editable draft in memory and offers retry, never automatic background sending. | Service, database/queue, abuse limits, monitoring, secrets outside public repo, deletion and retention operations, policy update. | About 10–15 app/server files plus policy/copy; 5–7 test files for consent/redaction, limits, delivery/errors, blocking and retention. |

All estimates include shared blocking work, exclude resolving the index/age/host-permission questions, and are not commitments. Later implementation requires repository build, lint and unit checks; blocking/privacy changes need risk-based mutation checks.

## Response and enforcement

All options need a person, not just a button. Proposed owner commitment: check daily, triage within 24 hours, respond within 48 hours when contact details exist; urgent safety concerns receive immediate priority. These are proposed targets, not Apple's numerical deadlines.
Keep a private case record; proposed retention is 90 days after closure, with exceptions documented for legal obligations. Explain deletion requests and provider backups. Do not post reports in the public repository or automatically forward them to a Source operator.
Investigate the declared classification and behavior using safe public evidence; do not request copies of illegal images. Acknowledge receipt, explain local blocking, and state the action and limits. Seek reporter approval before forwarding identifying details.
The developer can fix host filters/validation, ship a release refusing a known unsafe Source, and request maintainer/site action. A later deny rule needs stable identities and appeal handling. There is no verified global revocation service today; a reader's local block affects only that device.
The developer cannot delete third-party pages, force independent repositories to update, or promise immediate removal on all devices. Repeated violations may require broader host restrictions. Merely directing every reporter elsewhere is not an enforcement plan.

## Recommendation and owner questions

Recommend option 2: a private, no-login web form plus Source blocking and direct contact. It works without a mail account and avoids building a dedicated reporting backend. It is the smallest credible reporting design, but release compliance still depends on resolving the separate rule gaps above; Apple acceptance cannot be confirmed from public text.

Nothing gets built until the owner answers:
1. Approve option 2, or accept option 1's inability to serve readers with no email access?
2. Which monitored address and private form URL/provider should be used? Who checks it when you are unavailable?
3. Approve daily checks, 24-hour triage, 48-hour replies and 90-day closed-case retention, or supply achievable targets?
4. Approve whole-Source local blocking and deferred title blocking, including hiding cached content without deleting progress?
5. Approve the preview payload and separate support privacy disclosure, including optional adult-title details and provider metadata?
6. How should known unsafe Sources be refused across releases, and who handles disputed blocks and copyright claims?
7. How will v1 provide 4.7.4's index/universal links, and what limits can be placed on arbitrary repositories? Seek Apple's clarification on scope?
8. Will you seek Apple's answer on host capability permission, per-instance consent and Source blocking as the abusive-user analogue?
9. How will prohibited sexual content be excluded, age classes map to the app rating, and service/content authorization be evidenced?
10. Approve a safe owned-content review repository and complete review instructions for plug-ins/reporting before submission?
