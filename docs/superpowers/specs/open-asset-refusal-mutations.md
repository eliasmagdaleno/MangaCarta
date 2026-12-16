| id | description | result | killed by |
|---|---|---|---|
| OA1 | image destination rejects private IP literals before fetch | KILLED | `HostHTTPTests/imageCacheRejectsPrivateWildcardAsset()` +2 more |
| OA2 | open-origin cover URLs reject embedded credentials | SURVIVED (equivalent: normalizedOrigin(raw) independently rejects URLComponents user and password fields, so removing the duplicate assetURL guard leaves the same refusal behavior.) |  |

1 killed, 0 survived, 1 equivalent, 0 error (of 2).
