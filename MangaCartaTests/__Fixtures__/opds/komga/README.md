# Komga OPDS fixtures

Komga **1.30.3**, captured **2026-12-09**. Bodies are unedited, so hrefs contain the loopback address.

The books are original: flat-colour PNG pages made by a script, and short generated text. URLs,
capture times, checksums and the server artifact's own checksum are in `provenance.json`. The
server ran on 127.0.0.1 only, with a throwaway account, and was deleted afterwards. A search of
these files for credentials, host names, LAN addresses and local paths found nothing.

| File | What it is |
|---|---|
| `root.xml` | Catalog root |
| `latest-series-page-1.xml`, `latest-series-page-2.xml` | "Latest series", 22 series at the default 20 per page |
| `series.xml` | Three books. The third is an EPUB, which Komga does not stream |
| `opensearch.xml`, `search-result.xml` | Search description, and a search for `lantern` |

Observed while recording:

- Page numbers start at 0. For a 3-page book, pages 0 to 2 returned the book's images in order and
  page 3 returned 400.
- The root has **no** `http://opds-spec.org/sort/new` link. "Latest series" is a navigation entry.
- A link to a series says `kind=navigation`, as a link to a folder does.
- Hrefs are absolute.
- Without credentials the server answers 401.
