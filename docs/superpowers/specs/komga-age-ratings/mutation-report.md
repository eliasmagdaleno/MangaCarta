| id | description | result | killed by |
|---|---|---|---|
| K1 | 18 must be adult | KILLED | `ServerSourceTests/komgaNativeAgeRating(age:)` |
| K2 | unreadable must fail closed | KILLED | `KomgaRatingTests/oversizedAndFailures()` +1 more |
| K3 | switch on must skip native lookups | KILLED | `KomgaListingTests/switchOnAndNonKomgaIdentityNeverLookUp()` +2 more |
| K4 | feed identity required | KILLED | `KomgaListingTests/switchOnAndNonKomgaIdentityNeverLookUp()` |
| K5 | native failures must not sign out | KILLED | `ServerTransportTests/nativeRatingFailuresNeverRequireSignIn()` |

5 killed, 0 survived, 0 equivalent, 0 error (of 5).
