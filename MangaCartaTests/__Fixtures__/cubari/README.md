# Cubari offline fixtures

These are metadata and URL lists, not image files. Tests never contact Cubari or an image host.

## Captured responses

Captured with `curl` on 2026-12-06 (around 19:54–19:58 UTC), all HTTP 200 JSON:

- `gist-series.json`: the full, unchanged response for
  `https://cubari.moe/read/api/gist/series/cmF3L2NhdGdpcmwtdi9jdWJhcmkvZC9jYXRnaXJsLXYvbWFpbi9zZXJpZXMvTWFzYW9raSUyMFNoaW5kb3UvUnVyaURyYWdvbi9jdWJhcmkuanNvbg/`.
  This resolves [catgirl-v's RuriDragon JSON](https://raw.githubusercontent.com/catgirl-v/cubari/d/catgirl-v/main/series/Masaoki%20Shindou/RuriDragon/cubari.json).
  It contains 48 chapters, Shueisha credits, a `ruridragon.com` cover, and 55
  `blogger.googleusercontent.com` page URLs in chapter 1.
  SHA256: `8c0e4f77634669e48ed38fd80b31f5df851f6107f36984aee5e88843ae1755d7`.
- `imgur-series.json`: the full, unchanged response for
  `https://cubari.moe/read/api/imgur/series/SYGeZwq+SYGeZwq/`.
  Repeating the same album deliberately exercises the collection's distinct chapter keys
  pointing to the same proxy path. The album link comes from the creator's
  [Blue Screen announcement](https://codeforces.com/topic/96145/diff/en1/en2), not a Featured selection.
  SHA256: `07662153c55cef34f0010bf8be9cd37caf5ec05d3b0e4887e33d5b5afefcf23b`.
- `imgur-pages.json`: the full, unchanged 57-object response for
  `https://cubari.moe/read/api/imgur/chapter/SYGeZwq/`.
  SHA256: `fa0574e731e6e0d32aa48bcd38be15965dfda53b1a24f9842228b7a58b2581c0`.

An initial Python urllib gist request returned 403; the same URL with curl returned 200.
The exploratory `/read/api/imgur/chapter/a/` request returned 500 and is not a fixture.
No images were downloaded and no live app reading, disclosure, image reporting, or device
behavior was checked. The `/proxy/api/` alias is tested synthetically; the captured collection
uses `/read/api/`. Availability and image contents are not asserted by these captures.

API-shape checks used the primary
[Cubari server](https://github.com/subject-f/cubarimoe/tree/master/proxy/sources)
(`gist.py`, `imgur.py`) and the current
[Keiyoushi Cubari extension](https://github.com/keiyoushi/extensions-source/blob/master/src/all/cubari/src/eu/kanade/tachiyomi/extension/all/cubari/Cubari.kt).
Context7 returned no relevant Cubari library, so the primary sources and captured responses
were used directly. The engine is independently implemented for the MangaCarta Host API.

## Synthetic cases and publication gates

`synthetic-series.json` supplies split groups, a leading-zero chapter key, chapter/group pairs
`a/b` + `c` and `a` + `b/c` that would collide if joined with `/`,
mixed string/`{src}` pages, two public undeclared asset origins, and a `/proxy/api/` path.
Tests change responses in memory for malformed pages, insecure/credential-bearing assets, path escapes,
ordinary-text search, HTTP failures, and alternate configured origins.

`engine.js` is a byte-for-byte copy of the unpublished `cubari/engine.js` in
`/Users/eliasmagdaleno/mangacarta-sources-cubari`; `index.json` contains only its bundle.
No remote Source or repository is bundled or registered in the app.

The owner approved the declaration's **fixed `["und"]` language** for this slice on 2026-12-06.
Cubari gists can contain any language and the captured API carries no language metadata;
the engine therefore omits chapter language. This makes no claim that a gist is English.
The **production Featured list is empty and awaits owner curation**. Tests inject links
only into an offline declaration. Neither these capture choices nor the test Featured list
approve a production selection. Engine publication remains a separate owner gate.
