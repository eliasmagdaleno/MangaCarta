| id | description | result | killed by |
|---|---|---|---|
| E01 | Continue after an internal entity declaration | KILLED | `UntrustedXMLTests/entityDeclarationStopsParsing(declarations:)` |
| E02 | Enable external loading, including the policy and resolver | EQUIVALENT | `externalEntityIsNeverLoaded()` (iOS 26.5 parser behavior; see manifest reason) |
| E03 | Remove the XML depth limit | KILLED | `UntrustedXMLTests/depthAndElementLimits()` |
| E04 | Accept stored ZIP entries with a dishonest output size | KILLED | `ZipArchiveReaderTests/testStoredEntryWithMismatchedSizeIsCorrupt()` |
| E05 | Sort pages by ZIP ordinal instead of spine order | KILLED | `EPUBPackageTests/spineOrderWinsOverZIPOrder()` |
| E06 | Count picture references instead of distinct pictures | KILLED | `EPUBPackageTests/acceptsRealToolPageShapes(body:)` +1 more |
| E07 | Count hidden text as visible text | KILLED | `EPUBPackageTests/acceptsRealToolPageShapes(body:)` +1 more |
| E08 | Count SVG title text as visible | KILLED | `EPUBPackageTests/acceptsRealToolPageShapes(body:)` |
| E09 | Ignore SVG images inside XHTML | KILLED | `EPUBPackageTests/acceptsRealToolPageShapes(body:)` |
| E10 | Skip a page with picture and visible text | KILLED | `EPUBPackageTests/pageRuleTable(declared:body:)` |
| E11 | Allow undeclared books to skip pages | KILLED | `EPUBPackageTests/pageRuleTable(declared:body:)` |
| E12 | Treat non-linear spine items as pages | KILLED | `EPUBPackageTests/unusedInvalidManifestLinksDoNotRefuseBook(href:)` +1 more |
| E13 | Clamp parent links at the archive root | KILLED | `EPUBPackageTests/linksCannotLeaveTheArchive(href:)` |
| E14 | Check traversal before percent-decoding | KILLED | `EPUBPackageTests/percentEncodedAndUnicodeNamesResolve()` |
| E15 | Permit data URLs as picture references | KILLED | `EPUBPackageTests/remoteAndFileImagesAreRefused(href:)` |
| E16 | Refuse every encryption file, including obfuscated fonts | KILLED | `EPUBPackageTests/obfuscatedFontsAreAllowed(algorithm:)` |
| E17 | Ignore all protection metadata | KILLED | `EPUBPackageTests/xmlLimitsAreEnforcedBeforeDecoding(target:)` +1 more |
| E18 | Budget a reused picture only once | KILLED | `EPUBPackageTests/repeatedImageCountsTowardTheBudgetPerPage()` |
| E19 | Skip a detected fallback cycle instead of refusing it | KILLED | `EPUBPackageTests/fallbackCycleIsRefused()` |
| E20 | Accept repeated spine references | KILLED | `EPUBPackageTests/duplicateSpineReferenceIsRefused()` |
| E21 | Remove the page-count ceiling | KILLED | `EPUBPackageTests/pageCountLimit()` |
| E22 | Remove the total page-document budget | KILLED | `EPUBPackageTests/totalPageDocumentBudget()` |
| E23 | Remove XML element-count limit | KILLED | `UntrustedXMLTests/depthAndElementLimits()` |
| E24 | Remove predecode XML byte limit | KILLED | `UntrustedXMLTests/bytesCheckedBeforeCallbacks()` |
| E25 | Allow a majority of pages to be skipped | KILLED | `EPUBPackageTests/mostlySkippedBookIsRefused()` |
| E26 | Ignore drawn SVG content | KILLED | `EPUBPackageTests/pageRuleTable(declared:body:)` +1 more |
| E27 | Do not count skipped pages | KILLED | `EPUBPackageTests/declaredBookSkipsAndCountsTextPages()` +1 more |
| E28 | Ignore invalid earlier encrypted resources | KILLED | `EPUBPackageTests/protectedBooksAreRefused(member:)` |
| E29 | Omit raster paths from the manifest index | KILLED | `EPUBPackageTests/percentEncodedAndUnicodeNamesResolve()` +9 more |
| E30 | Index collection refinements under the wrong target | KILLED | `EPUBPackageTests/collectionTypeAndCalibreFallback(type:)` +2 more |
| E31 | Remove fallback step ceiling | KILLED | `EPUBPackageTests/fallbackTraversalHasBoundedSteps(itemCount:)` |
| E32 | Resolve every manifest link eagerly | KILLED | `EPUBPackageTests/unusedInvalidManifestLinksDoNotRefuseBook(href:)` |
| E33 | Accept unsafe links in used manifest items | KILLED | `EPUBPackageTests/invalidLinkInUnsupportedFallbackItemIsRefused()` +1 more |
| E34 | Accept pictures absent from the manifest index | KILLED | `EPUBPackageTests/undeclaredPictureIsNotInManifestPathIndex()` |

33 killed, 0 unexpected survivors, 1 equivalent, 0 errors (of 34).
