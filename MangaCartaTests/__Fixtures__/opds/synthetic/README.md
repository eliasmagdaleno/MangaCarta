# Synthetic OPDS feeds

Hand-written for `OPDSFeedParserTests`. No server produced them. Each file's comment says what it
exercises.

`no-search.xml` and the `pagination-loop-*.xml` pair are here for slice 2, whose tests need a
catalog that cannot be searched and a server whose `next` links never end. Slice 1 checks only
that they parse as described.
