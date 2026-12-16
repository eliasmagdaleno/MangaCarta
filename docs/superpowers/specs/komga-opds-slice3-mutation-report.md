# Komga / OPDS slice 3 mutation proof

Production/test implementation: 1c13811; type-correct manifest: 626b526. Both proof partitions ran a green baseline on iPhone 17 Pro, iOS 26.5, with parallel testing enabled and derived data inside this worktree. The disk guard stopped the first partition after 16 kills and restored all targets; the remaining seven ran after the coordinator cleared disk space.

| id | description | result | killed by |
|---|---|---|---|
| S3-A1 | Ignore configured origin during authorization | KILLED | `ServerImageAuthorizationTests/eachConfiguredOriginUsesItsOwnCredentials()` |
| S3-A2 | Return no authorized request | KILLED | `ServerImageAuthorizationTests/eachConfiguredOriginUsesItsOwnCredentials()` +6 more |
| S3-A3 | Allow public fallback for configured server | KILLED | `ServerImageAuthorizationTests/unreadableSecretsAndCorruptConfigurationDenyFallback()` +1 more |
| S3-A4 | Allow fallback after corrupt store | KILLED | `ServerImageAuthorizationTests/unreadableSecretsAndCorruptConfigurationDenyFallback()` |
| S3-A5 | Omit sign-in state after HTTP unauthorized | KILLED | `ServerImageAuthorizationTests/signInResponsesFailCleanly()` |
| S3-C1 | Skip image authorization | KILLED | `ServerImageAuthorizationTests/keySubstitutionNeverChangesCacheIdentityOrPrefetch()` +6 more |
| S3-C2 | Let configured auth failure use public transport | KILLED | `ServerImageAuthorizationTests/unreadableSecretsAndCorruptConfigurationDenyFallback()` +1 more |
| S3-C3 | Send unresolved placeholder to an unknown public origin | KILLED | `ServerImageAuthorizationTests/missingCredentialsNeverFallBackEvenOnPublicHTTPS()` |
| S3-C4 | Store memory image using substituted secret URL | KILLED | `ServerImageAuthorizationTests/serverImagesNeverReportAndRetainSourceRefererKeys()` +1 more |
| S3-C5 | Store disk image using substituted secret URL | KILLED | `ServerImageAuthorizationTests/keySubstitutionNeverChangesCacheIdentityOrPrefetch()` |
| S3-C6 | Report authorized server loads to remote endpoints | KILLED | `ServerImageAuthorizationTests/serverImagesNeverReportAndRetainSourceRefererKeys()` |
| S3-C7 | Remove server image byte bound | KILLED | `ServerImageAuthorizationTests/authorizedImagesKeepBytePixelAndResponseGuards()` |
| S3-C8 | Decode oversized server pixels | KILLED | `ServerImageAuthorizationTests/authorizedImagesKeepBytePixelAndResponseGuards()` |
| S3-C9 | Accept server response from another origin | KILLED | `ServerImageAuthorizationTests/authorizedImagesKeepBytePixelAndResponseGuards()` |
| S3-C10 | Omit sign-in notification on image response | KILLED | `ServerImageAuthorizationTests/signInResponsesFailCleanly()` |
| S3-C11 | Relax server streaming limit | KILLED | `ServerImageAuthorizationTests/authorizedRedirectsPreserveOriginAndCookiesStayDisabled()` |
| S3-R1 | Forward credentials on a cross-origin redirect | KILLED | `ServerImageAuthorizationTests/authorizedRedirectsPreserveOriginAndCookiesStayDisabled()` |
| S3-R2 | Forward cookies on a server redirect | KILLED | `ServerImageAuthorizationTests/authorizedRedirectsPreserveOriginAndCookiesStayDisabled()` |
| S3-R3 | Drop Basic authorization on same-origin redirect | KILLED | `ServerImageAuthorizationTests/authorizedRedirectsPreserveOriginAndCookiesStayDisabled()` |
| S3-P1 | Disable local ATS exemption | KILLED | `ServerImageAuthorizationTests/plistAllowsOnlyLocalNetworking()` |
| S3-G1 | Omit composition authorization injection | KILLED | `ServerImageAuthorizationTests/compositionInjectsAuthorizationWithoutRegisteringServers()` |
| S3-K1 | Leave path key placeholder unsubstituted | KILLED | `ServerImageAuthorizationTests/missingPathKeyNeverSendsAPlaceholder()` +1 more |
| S3-K2 | Leave query key placeholder unsubstituted | KILLED | `ServerImageAuthorizationTests/missingPathKeyNeverSendsAPlaceholder()` +1 more |

23 killed; 0 survived; 0 equivalent; 0 errors across the completed partitions (16 + 7). An earlier invalid closure mutation was corrected before these recorded results; a simulator preflight failure was retried after booting the designated device.
