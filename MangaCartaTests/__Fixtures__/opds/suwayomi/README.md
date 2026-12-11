# Suwayomi OPDS fixtures

Suwayomi-Server **2.4.2373**, captured **2026-12-09**. Bodies are unedited.

The books are original: flat-colour PNG pages made by a script, and short generated text. URLs,
capture times, checksums and the server artifact's own checksum are in `provenance.json`. The
server ran on 127.0.0.1 only, with a throwaway account, and was deleted afterwards. A search of
these files for credentials, host names, LAN addresses and local paths found nothing.

The books were in Suwayomi's built-in Local source. No extension was installed.

| File | What it is |
|---|---|
| `root.xml` | Catalog root |
| `library-series.xml` | "All Series" |
| `series.xml` | One series, default settings: its books have **no** stream link |
| `book-detail.xml` | The feed a book in `series.xml` links to, which has the stream link |
| `series-direct.xml` | The same series with `opdsSkipChapterMetadataFeed = true`: stream links in place |
| `series-page-1.xml`, `series-page-2.xml` | A 12-book series at 10 per page (`opdsItemsPerPage = 10`) |
| `opensearch.xml`, `search-result.xml` | Search description, and a search for `lantern` |

Observed while recording:

- Page numbers start at 0. For a 3-page book, pages 0 to 2 returned the book's images in order and
  page 3 returned 404.
- The stream template includes `updateProgress=true`, the server's parameter for recording reading
  progress. Whether a page fetch really changes it was not checked.
- Without credentials the server answers **404** with `WWW-Authenticate: Basic`, not 401.
- Books are listed newest first by default.
