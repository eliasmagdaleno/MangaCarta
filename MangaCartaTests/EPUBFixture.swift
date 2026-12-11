import Foundation
import UIKit
@testable import MangaCarta

/// Hermetic stored ZIP writer. Duplicate names and dishonest size fields are intentional fixtures.
struct EPUBFixture {
    struct Member {
        var name: String
        var data: Data
        var declaredSize: UInt32?
        init(_ name: String, _ text: String) { self.name = name; data = Data(text.utf8) }
        init(_ name: String, data: Data, declaredSize: UInt32? = nil) {
            self.name = name; self.data = data; self.declaredSize = declaredSize
        }
    }
    static func picture() -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).pngData { context in
            UIColor.black.setFill(); context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        }
    }
    static func archive(_ members: [Member]) -> Data {
        func crc(_ data: Data) -> UInt32 {
            var result: UInt32 = 0xffff_ffff
            for byte in data {
                result ^= UInt32(byte)
                for _ in 0..<8 { result = result & 1 == 1 ? (result >> 1) ^ 0xedb8_8320 : result >> 1 }
            }
            return result ^ 0xffff_ffff
        }
        var output = Data(), central = Data()
        func word(_ value: UInt16) -> Data { Data([UInt8(truncatingIfNeeded: value), UInt8(truncatingIfNeeded: value >> 8)]) }
        func long(_ value: UInt32) -> Data { word(UInt16(truncatingIfNeeded: value)) + word(UInt16(truncatingIfNeeded: value >> 16)) }
        for member in members {
            let name = Data(member.name.utf8), offset = UInt32(output.count), checksum = crc(member.data)
            let size = member.declaredSize ?? UInt32(member.data.count)
            output += long(0x04034b50) + word(20) + word(0x800) + word(0) + long(0) + long(checksum)
            output += long(UInt32(member.data.count)) + long(size) + word(UInt16(name.count)) + word(0) + name + member.data
            central += long(0x02014b50) + word(20) + word(20) + word(0x800) + word(0) + long(0) + long(checksum)
            central += long(UInt32(member.data.count)) + long(size) + word(UInt16(name.count)) + word(0) + word(0)
            central += word(0) + word(0) + long(0) + long(offset) + name
        }
        let offset = UInt32(output.count)
        output += central
        output += long(0x06054b50) + long(0) + word(UInt16(members.count)) + word(UInt16(members.count))
        output += long(UInt32(central.count)) + long(offset) + word(0)
        return output
    }

    static func opf(manifest: String, spine: String, metadata: String = "", declared: Bool = true,
                    direction: String = "") -> String {
        """
        <package xmlns="http://www.idpf.org/2007/opf" xmlns:dc="http://purl.org/dc/elements/1.1/">
        <metadata>\(declared ? "<meta property='rendition:layout'>pre-paginated</meta>" : "")\(metadata)</metadata>
        <manifest>\(manifest)</manifest><spine \(direction)>\(spine)</spine></package>
        """
    }
    static func members(opf: String, extra: [Member] = []) -> [Member] {
        [.init("mimetype", "application/epub+zip"),
         .init("META-INF/container.xml",
               "<container xmlns='urn:oasis:names:tc:opendocument:xmlns:container'><rootfiles>"
               + "<rootfile full-path='OPS/book.opf' media-type='application/oebps-package+xml'/></rootfiles></container>"),
         .init("OPS/book.opf", opf)] + extra
    }
    static func book(documents: [String], declared: Bool = true, imageHref: String = "images/p.png",
                     extra: [Member] = [], extraItems: String = "") throws -> EPUBArchiveReader {
        let manifest = documents.indices.map { "<item id='d\($0)' href='p\($0).xhtml' media-type='application/xhtml+xml'/>" }.joined()
            + "<item id='pic' href='\(imageHref)' media-type='image/png'/>"
            + "<item id='other' href='other.png' media-type='image/png'/>" + extraItems
        let spine = documents.indices.map { "<itemref idref='d\($0)'/>" }.joined()
        let pages = documents.enumerated().map { Member("OPS/p\($0.offset).xhtml", $0.element) }
        return try EPUBArchiveReader(zip: ZipArchiveReader(data: archive(members(
            opf: opf(manifest: manifest, spine: spine, declared: declared),
            extra: pages + [.init("OPS/images/p.png", data: picture()), .init("OPS/other.png", data: picture())] + extra))))
    }
    static func xhtml(_ body: String) -> String {
        "<html xmlns='http://www.w3.org/1999/xhtml' xmlns:xlink='http://www.w3.org/1999/xlink'><body>\(body)</body></html>"
    }
    static let img = "<img src='images/p.png'/>"
}
