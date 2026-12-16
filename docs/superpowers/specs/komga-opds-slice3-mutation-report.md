# Komga / OPDS slice 3 mutation proof

Proof at implementation head 626b526 (same production targets as 1c13811). The disk guard stopped the first run after these 16 behavioral kills; source files were restored. Seven remaining mutations are running separately after the coordinator cleared disk space.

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

16 killed; 0 survived; 0 equivalent; 0 errors among the 16 completed mutations. Seven pending.
