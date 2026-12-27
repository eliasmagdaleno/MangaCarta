import Foundation
import Testing
import UIKit
import UniformTypeIdentifiers
@testable import Etoki

/// Format persistence: records written before formats existed decode as `.zip`, are never
/// rewritten, and legacy PDFs still display as PDFs.
@Suite struct LocalItemFormatTests {
    @MainActor @Test func epubMessages() {
        let message = LocalImportViewModel.message(for:)
        #expect(message(LocalImportError.protectedEPUB) == "This EPUB is copy-protected, so Etoki can’t import it.")
        #expect(message(LocalImportError.reflowableEPUB) == "This EPUB is a reflowable text book; Etoki supports image-based comic EPUBs.")
        #expect(message(LocalImportError.externalEPUBPages) == "This EPUB’s pages aren’t inside the file.")
        #expect(message(LocalImportError.oversizedEPUB) == "This EPUB is too large to import.")
        #expect(message(LocalImportError.unreadableEPUB) == "Could not read this EPUB.")
    }

    @MainActor @Test func zipReadFailureHasStableText() async throws {
        let directory = TestDirectory("ZIPFailure"); defer { directory.remove() }
        try FileManager.default.createDirectory(at: directory.url, withIntermediateDirectories: true)
        var data = EPUBFixture.archive([.init("001.png", data: EPUBFixture.picture())])
        // Corrupt the stored picture, preserving its name, header and recorded CRC.
        data[30 + "001.png".utf8.count + 20] ^= 1
        let url = directory.url.appendingPathComponent("broken.zip")
        try data.write(to: url)
        let store = LocalLibraryStore(root: directory.url.appendingPathComponent("library"))
        do {
            _ = try await store.importArchive(at: url)
            Issue.record("Corrupt ZIP imported")
        } catch {
            #expect(LocalImportViewModel.message(for: error) == "Not a supported archive")
        }
    }
    static let legacyPDFJSON = """
    {"itemId":"legacy","title":"Legacy","sourceFilename":"legacy.pdf","sha256":"abc","byteSize":2,\
    "importedAt":784000000,"chapters":[{"number":1,"title":"Legacy","pageCount":2,\
    "pageFiles":["0001.jpg","0002.jpg"]}]}
    """
    static let legacyZIPJSON = """
    {"itemId":"old","title":"Old","sourceFilename":"old.cbz","sha256":"def","byteSize":3,\
    "importedAt":784000000,"chapters":[{"number":1,"title":"Old","pageCount":1,"pageFiles":["0001.png"]}]}
    """

    @Test func oldRecordDefaultsToZipWithoutRewriting() async throws {
        let directory = TestDirectory("LocalItemFormatTests")
        defer { directory.remove() }
        let item = directory.url.appendingPathComponent("library/old")
        try FileManager.default.createDirectory(at: item, withIntermediateDirectories: true)
        let recordURL = item.appendingPathComponent("item.json")
        try Data(Self.legacyZIPJSON.utf8).write(to: recordURL)
        let before = try Data(contentsOf: recordURL)

        let store = LocalLibraryStore(root: directory.url.appendingPathComponent("library"))
        let record = try #require(await store.record(itemId: "old"))
        #expect(record.format == .zip)
        #expect(record.displayFormat == .zip)
        #expect(record.itemId == "old" && record.sha256 == "def")
        _ = await store.allRecords()
        #expect(try Data(contentsOf: recordURL) == before)
    }

    @Test func legacyPDFDisplayRemainsPDF() throws {
        let raster = try JSONDecoder().decode(LocalItemRecord.self, from: Data(Self.legacyPDFJSON.utf8))
        #expect(raster.format == .zip)
        #expect(raster.displayFormat == .pdf)
        #expect(raster.chapters[0].pageStorage == .images(["0001.jpg", "0002.jpg"]))

        let vector = LocalItemRecord(itemId: "v", title: "V", sourceFilename: "scan", sha256: "s", byteSize: 1,
                                     importedAt: Date(timeIntervalSinceReferenceDate: 0),
                                     chapters: [LocalChapter(number: 1, title: "V", pageCount: 3, documentFilename: "document.pdf")])
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(vector)) as? [String: Any])
        json.removeValue(forKey: "format")
        let legacyVector = try JSONDecoder().decode(LocalItemRecord.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(legacyVector.format == .zip)
        #expect(legacyVector.displayFormat == .pdf)
    }

    @Test func formatRoundTrips() throws {
        for format in [LocalItemFormat.zip, .rar, .epub, .pdf] {
            let record = LocalItemRecord(itemId: "i", title: "T", sourceFilename: "t.cbr", sha256: "s", byteSize: 1,
                                         importedAt: Date(timeIntervalSinceReferenceDate: 0),
                                         chapters: [LocalChapter(number: 1, title: "T", pageCount: 1, pageFiles: ["0001.png"])],
                                         format: format)
            let decoded = try JSONDecoder().decode(LocalItemRecord.self, from: JSONEncoder().encode(record))
            #expect(decoded == record)
            #expect(decoded.format == format)
        }
    }

    @Test func unknownFormatFailsDecodingRatherThanGuessing() {
        let json = Self.legacyZIPJSON.replacingOccurrences(of: "\"byteSize\":3,", with: "\"byteSize\":3,\"format\":\"unknown\",")
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(LocalItemRecord.self, from: Data(json.utf8)) }
    }

    @Test func newPDFRecordHasPDFFormat() async throws {
        let directory = TestDirectory("LocalItemFormatTests")
        defer { directory.remove() }
        try FileManager.default.createDirectory(at: directory.url, withIntermediateDirectories: true)
        let pdf = directory.url.appendingPathComponent("doc.pdf")
        try UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 100, height: 140)).pdfData { context in
            context.beginPage()
            UIColor.red.setFill()
            context.fill(CGRect(x: 10, y: 10, width: 50, height: 50))
        }.write(to: pdf)
        let store = LocalLibraryStore(root: directory.url.appendingPathComponent("library"))
        guard case .imported(let record) = try await store.importArchive(at: pdf) else { Issue.record("import"); return }
        #expect(record.format == .pdf)
        let stored = try #require(await store.record(itemId: record.itemId))
        #expect(stored.format == .pdf)

        let zip = directory.url.appendingPathComponent("book.cbz")
        try LocalTestZip.write([("001.png", LocalTestZip.png)], to: zip)
        guard case .imported(let zipRecord) = try await store.importArchive(at: zip) else { Issue.record("zip"); return }
        #expect(zipRecord.format == .zip)
    }
}

@Suite struct LocalImportErrorTests {
    @MainActor @Test func rarMessages() {
        let message = LocalImportViewModel.message(for:)
        #expect(message(LocalImportError.passwordProtectedArchive) == "Password-protected RAR archives aren’t supported.")
        #expect(message(LocalImportError.multiVolumeArchive) == "Multi-volume RAR archives aren’t supported.")
        #expect(message(LocalImportError.unreadableRAR(.corrupt)) == "Could not read this RAR archive")
        #expect(message(LocalImportError.unreadableRAR(.unsafePath("../x"))) == "Could not read this RAR archive")
        // Existing copy is unchanged.
        #expect(message(LocalImportError.insufficientSpace) == "Not enough storage available")
        #expect(message(LocalImportError.passwordProtectedPDF) == "This PDF is password-protected")
        #expect(message(LocalImportError.cancelled) == "Import cancelled")
    }
}

@Suite struct DocumentTypeTests {
    @Test func infoPlistDeclaresFormats() throws {
        let info = try #require(Bundle.main.infoDictionary)
        let imported = try #require(info["UTImportedTypeDeclarations"] as? [[String: Any]])
        let cbr = try #require(imported.first { $0["UTTypeIdentifier"] as? String == "com.mangacarta.cbr" })
        #expect(cbr["UTTypeConformsTo"] as? [String] == ["public.data"])
        let tags = cbr["UTTypeTagSpecification"] as? [String: Any]
        #expect(tags?["public.filename-extension"] as? [String] == ["cbr", "rar"])

        let types = try #require(info["CFBundleDocumentTypes"] as? [[String: Any]])
        func rank(_ type: String) -> String? {
            types.first { ($0["LSItemContentTypes"] as? [String])?.contains(type) == true }?["LSHandlerRank"] as? String
        }
        #expect(rank("com.mangacarta.cbr") == "Alternate")
        #expect(rank("com.mangacarta.cbz") == "Owner")
        #expect(rank("public.zip-archive") == "Alternate")
        #expect(rank("com.adobe.pdf") == "Alternate")
        #expect(rank("org.idpf.epub-container") == "Alternate")
        #expect(!imported.contains { $0["UTTypeIdentifier"] as? String == "org.idpf.epub-container" })
    }

    @Test func pickerTypesCoverEveryFormat() {
        let types = LocalImportViewModel.allowedContentTypes
        #expect(Array(types.prefix(4)) == [.zip, .mangaCartaCBZ, .mangaCartaCBR, .pdf])
        #expect(UTType.mangaCartaCBR.identifier == "com.mangacarta.cbr")
        #expect(Set(types).count == types.count)
        #expect(types.contains(.epub))
        for fileExtension in ["cbz", "cbr", "rar"] {
            let type = UTType(filenameExtension: fileExtension)
            #expect(type.map { $0.isDynamic || types.contains($0) } ?? true)
        }
    }

    /// Another comic app owning `.cbz` or `.cbr` must not grey those files out in Etoki's picker.
    /// Unrelated system types stand in for the other apps' types.
    @Test func pickerTypesTakeOtherAppsComicTypes() {
        let types = LocalImportViewModel.pickerTypes { fileExtension in
            switch fileExtension {
            case "cbz": return [.mangaCartaCBZ, .midi]
            case "cbr": return [.mangaCartaCBR, .wav]
            default: return [.mangaCartaCBR, .wav, .aiff]
            }
        }
        #expect(types == [.zip, .mangaCartaCBZ, .mangaCartaCBR, .pdf, .epub, .midi, .wav, .aiff])
    }

    @Test func routesOpenedFormats() {
        let rar5 = Data(LocalArchiveFormatSniffer.rar5Magic), rar4 = Data(LocalArchiveFormatSniffer.rar4Magic)
        let any = URL(fileURLWithPath: "/x/book.bin")
        #expect(LocalArchiveFormatSniffer.isRAR(bytes: rar5 + Data([1]), source: any))
        #expect(LocalArchiveFormatSniffer.isRAR(bytes: rar4 + Data([1]), source: any))
        // A wrong provider type or extension never changes what the bytes are.
        #expect(!LocalArchiveFormatSniffer.isRAR(bytes: Data([0x50, 0x4b, 3, 4]), source: URL(fileURLWithPath: "/x/a.cbr")))
        #expect(LocalArchiveFormatSniffer.isRAR(bytes: rar5, source: URL(fileURLWithPath: "/x/a.cbz")))
        // Malformed .cbr/.rar still reaches the RAR reader for a useful error.
        #expect(LocalArchiveFormatSniffer.isRAR(bytes: Data("junk".utf8), source: URL(fileURLWithPath: "/x/A.CBR")))
        #expect(!LocalArchiveFormatSniffer.isRAR(bytes: Data("junk".utf8), source: any))
    }
}
