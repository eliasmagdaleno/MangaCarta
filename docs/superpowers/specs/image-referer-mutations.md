# Image Referer mutation evidence

39 distinct behavioral mutants were killed by named native assertions; no infrastructure error is counted as a kill. The selected proof for each row is in [the evidence index](image-referer-evidence/index.json.gz), with native summaries, test trees, framework/argument mappings, failure details, exact mutation edits and original/mutated source SHA-256 values.

History remains preserved: initial34 runner verdicts were31KILLED/2SURVIVED/1ERROR. IR08 remains an original unreadable-result ERROR despite later extraction; its clean rerun supplies the kill. IR22 and IR32 survived until the general-content install assertion and valid BMP metadata fixture closed real test gaps. InitialIR29's nominal kill occurred at unrelated Settings setup before disclosure and is excluded; the final run fails at disclosure Install.isHittable (RepositorySettingsUITests.swift:203), with the overflowing host list and absent actions visible in [the retained frame](image-referer-evidence/screenshots/IR29-mutant-overflow-no-actions.png). FollowupIR39 survived because its malformed oversized DNSlabel was refused before the byte bound; a valid zero-padded443 authority now exercises that guard. Three disclosure baselines failed before mutation: combined native audit contrast (retained), post-audit reinstall setup, then first-host scroll overshoot; none is counted. Dynamic Type now runs separately, with all audit types including contrast/clipping retained and no finding filters.

| ID | Behavior broken | Final result | Native cases / failed | First named assertion |
|---|---|---|---|---|
| IR01 | Allow implicit pre-1.6 minimum | KILLED | 90 / 1 | `SourceDeclarationValidatorTests/testImageRefererRequiresExplicitMinimumAndSelected16AndRejectsOpenAssets()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1042) |
| IR02 | Allow referring origin not owned by this Source | KILLED | 90 / 1 | `SourceDeclarationValidatorTests/testImageRefererRejectsInvalidAuthorityAndRawInput()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1016) |
| IR03 | Allow destination outside declared assets | KILLED | 90 / 2 | `SourceDeclarationValidatorTests/testImageRefererRejectsInvalidDestinationsAndUnknownKeys()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1027) |
| IR04 | Allow open asset origins with Referer | KILLED | 90 / 1 | `SourceDeclarationValidatorTests/testImageRefererRequiresExplicitMinimumAndSelected16AndRejectsOpenAssets()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1048) |
| IR05 | Accept Page.headers under 1.6 | KILLED | 6 / 1 | `ImageRefererReaderTests/testPageHeadersRemainReservedUnder16()` (MangaCartaTests/ImageRefererTests.swift:273) |
| IR06 | Drop Source policy at adapter boundary | KILLED | 6 / 1 | `ImageRefererReaderTests/testExtensionExposesPolicyThroughProtocolAndDisabledInvocationIsUnavailable()` (MangaCartaTests/ImageRefererTests.swift:257) |
| IR07 | Use URL-only memory identity | KILLED | 6 / 2 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:94) |
| IR08 | Use URL-only disk identity | KILLED | 6 / 2 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:103) |
| IR09 | Peek without policy context | KILLED | 6 / 1 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:94) |
| IR10 | Share opted-in identity across qualified Sources | KILLED | 6 / 2 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:96) |
| IR11 | Ignore changed referring origin in cache | KILLED | 6 / 2 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:96) |
| IR12 | Ignore destination-set changes in cache | KILLED | 6 / 1 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:96) |
| IR13 | Forward to destination subdomains | KILLED | 6 / 1 | `ImageRefererTests/testNetworkSendsOnlyDeclaredRefererToExactDestination()` (MangaCartaTests/ImageRefererTests.swift:76) |
| IR14 | Drop Referer from actual URLRequest | KILLED | 6 / 2 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:104) |
| IR15 | Drop context inside prefetch load | KILLED | 6 / 1 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:98) |
| IR16 | Drop context from production VM prefetch closure | KILLED | 6 / 2 | `ImageRefererReaderTests/testProductionPrefetchClosureUsesInjectedCacheAndCapturedSourcePolicy()` (MangaCartaTests/ImageRefererTests.swift:183) |
| IR17 | Drop policy from paged reader | KILLED | 6 / 1 | `ImageRefererReaderTests/testUncachedPagedAndWebtoonRenderAndPrefetchCarrySamePolicy()` (MangaCartaTests/ImageRefererTests.swift:218) |
| IR18 | Drop policy from webtoon reader | KILLED | 6 / 1 | `ImageRefererReaderTests/testUncachedPagedAndWebtoonRenderAndPrefetchCarrySamePolicy()` (MangaCartaTests/ImageRefererTests.swift:218) |
| IR19 | Key rendered task only by URL | KILLED | 6 / 1 | `ImageRefererReaderTests/testRenderedTaskReloadsSameURLWhenPolicyChangesAndWhenRemoved()` (MangaCartaTests/ImageRefererTests.swift:242) |
| IR20 | Drop context between rendered view and cache | KILLED | 6 / 3 | `ImageRefererReaderTests/testRecreatedRenderedRetryKeepsPolicy()` (MangaCartaTests/ImageRefererTests.swift:305) |
| IR21 | Ask only when Referer first added, ignoring changes | KILLED | 41 / 2 | `ExtensionInstallerTests/testRefererAddedOrChangedDeclineKeepsEntireBundleAndRegistrations()` (MangaCartaTests/ExtensionInstallerTests.swift:1281) |
| IR22 | Skip general-content Referer install acknowledgement | KILLED | 42 / 1 | `ExtensionInstallerTests/testGeneralRefererInstallRequiresAcknowledgementBeforePersistence()` (MangaCartaTests/ExtensionInstallerTests.swift:1364) |
| IR23 | Persist bundle after declining update | KILLED | 41 / 4 | `ExtensionInstallerTests/testAnUpdateThatAddsReportsAsksBeforePersistingAndDeclineLeavesOldBundle()` (MangaCartaTests/ExtensionInstallerTests.swift:1144) |
| IR24 | Partition local files by network policy | KILLED | 6 / 2 | `ImageRefererTests/testEquivalentPolicyUsesSameIdentityButEveryChangeDoesNot()` (MangaCartaTests/ImageRefererTests.swift:134) |
| IR25 | Accept private connected peer | KILLED | 6 / 1 | `ImageRefererTests/testOptedInRequestsStillRefusePrivateMissingCachedPeersAndRedirectResponses()` (MangaCartaTests/ImageRefererTests.swift:315) |
| IR26 | Omit trailing slash on Referer | KILLED | 6 / 2 | `ImageRefererTests/testMemoryPeekAndPrefetchIsolateSourceAndEntirePolicy()` (MangaCartaTests/ImageRefererTests.swift:104) |
| IR27 | Break the real production PageRetry button action | KILLED | 2 / 2 | `ImageRefererReaderUITests/testPagedRetryLoadsWithSameSourceReferer()` (MangaCartaUITests/ImageRefererReaderUITests.swift:27) |
| IR28 | Ignore the webtoon Retry reloadToken identity | KILLED | 1 / 1 | `ImageRefererReaderUITests/testWebtoonRetryLoadsWithSameSourceReferer()` (MangaCartaUITests/ImageRefererReaderUITests.swift:27) |
| IR29 | Make the long disclosure non-scrollable | KILLED | 1 / 1 | `RepositorySettingsUITests/testLongCombinedRefererDisclosureAtAX5CanBeReadDeclinedAndAccepted()` (MangaCartaUITests/RepositorySettingsUITests.swift:203) |
| IR30 | Enable automatic image cookies | KILLED | 11 / 1 | `ImageCacheNetworkTests/imageSessionConfiguration()` (MangaCartaTests/HostCapabilityTests.swift:569) |
| IR31 | Remove streamed byte cap from production image transport | KILLED | 11 / 1 | `ImageCacheNetworkTests/productionFetcherIsByteCapped()` (MangaCartaTests/HostCapabilityTests.swift:587) |
| IR32 | Allow images above predecode pixel cap | KILLED | 11 / 2 | `ImageCacheNetworkTests/oversizedNetworkImageIsRefusedBeforeDecode()` (MangaCartaTests/HostCapabilityTests.swift:705) |
| IR33 | Forward image redirects with request headers | KILLED | 11 / 1 | `ImageCacheNetworkTests/productionFetcherRefusesEveryRedirect()` (MangaCartaTests/HostCapabilityTests.swift:604) |
| IR34 | Add Referer to separate image-load report transport | KILLED | 5 / 1 | `ImageLoadReporterTests/payloadIsFixed()` (MangaCartaTests/HostCapabilityTests.swift:976) |
| IR35 | Erase overflowing raw origin ports during normalization | KILLED | 90 / 2 | `SourceDeclarationValidatorTests/testImageRefererRejectsOverflowingRawDestinationPort()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1070) |
| IR36 | Accept malformed IPv6 as Referer authority | KILLED | 90 / 1 | `SourceDeclarationValidatorTests/testImageRefererRejectsMalformedIPv6BeforeItBecomesAuthority()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1079) |
| IR37 | Allow Foundation repairs of forbidden raw origin characters | KILLED | 90 / 1 | `SourceDeclarationValidatorTests/testImageRefererRejectsInvalidAuthorityAndRawInput()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1016) |
| IR38 | Accept more than32 exact destinations | KILLED | 90 / 1 | `SourceDeclarationValidatorTests/testImageRefererBoundsDistinctDestinationsBeforeNormalizing()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1100) |
| IR39 | Accept raw referring origins beyond the byte bound | KILLED | 90 / 1 | `SourceDeclarationValidatorTests/testImageRefererBoundsRawOriginBytes()` (MangaCartaTests/SourceDeclarationValidatorTests.swift:1119) |

Final: **39 KILLED, 0 SURVIVED, 0 ERROR**, across39 distinct mutants; repeated attempts are not added to this total. Original reports and every failing baseline remain in the evidence archive.
