# Kavita OPDS fixtures

Kavita **0.9.1.4**, captured **2026-12-09**. The account's key was replaced by `TESTKEY0000`
everywhere it appeared. Nothing else is edited.

The books are original: flat-colour PNG pages made by a script, and short generated text. URLs,
capture times, checksums and the server artifact's own checksum are in `provenance.json`. The
server ran on 127.0.0.1 only, with a throwaway account, and was deleted afterwards. A search of
these files for credentials, host names, LAN addresses and local paths found nothing.

| File | What it is |
|---|---|
| `root.xml` | Catalog root |
| `library.xml` | The series in one library |
| `series.xml` | One series with three books |
| `opensearch.xml` | Search description |

Observed while recording:

- Page numbers start at 0. For a 3-page book, pages 0 to 2 returned the book's images in order, and
  page 3 returned the last page again instead of an error.
- The PSE namespace is bound to `p5`, not `pse`.
- The key is in cover URLs too, as an `apiKey` query item, as well as in the catalog path.
- A wrong key answers 401.
