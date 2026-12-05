# Image-load follow-up report

## Commit and focused tests

Commit `5d59482` adds one hermetic regression case in `MangaCartaTests/HostCapabilityTests.swift`.

Command:

```sh
xcodebuild -scheme MangaCarta \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' \
  -parallel-testing-enabled YES \
  -derivedDataPath "$PWD/.derived-image-followup" \
  test -only-testing:MangaCartaTests/ImageCacheNetworkTests
```

Result: **10 Swift Testing cases passed, 0 failed**. The new `realURLSessionEnforcesStreamedImageByteLimit` case sends a body without a Content-Length header and expects the URLSession delegate to refuse it after the streamed body exceeds a four-byte test cap. Existing focused cases cover the cookieless session configuration, the production fetcher's 32 MiB cap wiring, byte-limit arithmetic, 100 MP ImageIO metadata gate, predecode/cache refusal, connected-peer rejection, and offline disk hits.

## Production wiring review

- `ExtensionSource` builds `ExtensionDomainValidator` using the declaration's `assetOrigins` and `openAssetOrigins`. Page and cover URLs may skip only the asset-origin match when the flag is set; the other URL checks remain in force.
- `ImageCache`'s production URLSession disables cookies and URL cache, bypasses proxies, refuses redirects, checks the resolved and connected public destination and response URL, and enforces the byte limit in the delegate while receiving chunks. ImageIO dimensions are checked before decoding.
- `ReaderViewModel` carries the installed Source's report target to reader page loads and prefetches. Cover views use `CachedAsyncImage` without a report target. Declaration validation rejects `openAssetOrigins` combined with `imageLoadReports`.
- No production code change was indicated by this review.

## Mutation result

The first mutation attempt was invalid as evidence: its fixture included Content-Length, so the unchanged expected-length check rejected the response before streaming. That run survived and does not prove the streamed check.

After changing the fixture to omit Content-Length, the mutation baseline passed. The mutated test runner then failed to launch with SpringBoard `Busy`, so the final mutation result is **ERROR / unproven**, not killed. A second post-fixture attempt failed at baseline launch for the same simulator infrastructure reason. An earlier script launch error was printed by the script as KILLED, but inspection showed the simulator never launched the runner; do not count it as a kill.

| Mutation | Description | Actual result | Detail |
|---|---|---|---|
| IMG1 | Disable streamed response byte enforcement | ERROR (unproven) | Mutated runner failed to launch; SpringBoard returned `Busy` |
| IMG1, pre-fixture attempt | Disable streamed response byte enforcement | SURVIVED, invalid fixture | Content-Length caused early header rejection, so streamed enforcement was not exercised |

The coordinator should rerun `scripts/mutate.py` against this committed regression when the simulator is available.

## Remaining live check

No live Source or device interaction was performed. The owner should install or enable Cubari, open a title whose pages use undeclared public HTTPS origins, and confirm both page images and the title cover load in the Reader. Confirm Cubari has no image-load-report declaration or delivery. If an installed fixture can produce them, also verify a redirect and a non-public destination are refused.

## Cleanup

Removed the worker's `.derived-image-followup` derived-data directory, copied `Secrets.xcconfig`, and `image-load-mutations.json` / `image-load-mutations.md` scratch files. Also removed these mutation scratch directories (including their `.xcresult` bundles and logs):

- `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-ovms30hd`
- `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-5s_o3hx4`
- `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-m6g5weqs`
- `/var/folders/3d/00q9jms57f98p1wfhy2mff700000gn/T/mutate-hmd47cgc`

No `xcodebuild` or mutation process remains running. `df -h /` after cleanup reports 7.1 GiB available.
