import CoreGraphics
import Foundation
import Testing
@testable import Etoki

@Suite("PageBordersTests")
struct PageBordersTests {
    /// A 100 × 200 page of one shade with a box of another.
    private func page(_ shade: UInt8 = 255, box: CGRect?, ink: UInt8 = 0, dust: [(Int, Int)] = []) -> [UInt8] {
        var pixels = [UInt8](repeating: shade, count: 100 * 200)
        if let box {
            for y in Int(box.minY)..<Int(box.maxY) { for x in Int(box.minX)..<Int(box.maxX) { pixels[y * 100 + x] = ink } }
        }
        for (x, y) in dust { pixels[y * 100 + x] = ink }
        return pixels
    }

    private func content(_ pixels: [UInt8]) -> CGRect? { PageBorders.content(pixels: pixels, width: 100, height: 200) }

    @Test(arguments: [(UInt8(255), UInt8(0)), (UInt8(0), UInt8(255)), (UInt8(240), UInt8(90))])
    func anEmptyMarginIsFound(shade: UInt8, ink: UInt8) throws {
        let found = try #require(content(page(shade, box: CGRect(x: 10, y: 30, width: 80, height: 150), ink: ink)))
        // One line of margin is kept on every side.
        #expect(abs(found.minX - 0.09) < 0.001 && abs(found.maxX - 0.91) < 0.001)
        #expect(abs(found.minY - 0.145) < 0.001 && abs(found.maxY - 0.905) < 0.001)
    }

    @Test func eachSideIsJudgedByItself() throws {
        // Drawn to the edge on three sides, in stripes: a solid edge would itself be empty.
        var pixels = page(box: nil)
        for y in 20..<200 { for x in 0..<100 where (x + y) % 4 < 2 { pixels[y * 100 + x] = 0 } }
        let found = try #require(content(pixels))
        #expect(found.minX == 0 && found.maxX == 1 && found.maxY == 1)
        #expect(abs(found.minY - 0.095) < 0.001)
    }

    @Test func aPageWithoutAMarginIsLeftAlone() {
        #expect(content(page(box: CGRect(x: 0, y: 0, width: 100, height: 200))) == nil)
        #expect(content(page(box: CGRect(x: 1, y: 2, width: 98, height: 196))) == nil, "too little to be worth it")
        #expect(content(page(box: nil)) == nil, "a blank page")
        #expect(content(page(128, box: CGRect(x: 20, y: 20, width: 60, height: 160))) == nil, "grey can be artwork")
    }

    @Test func aPageThatIsMostlyEmptyIsNotBlownUp() throws {
        #expect(content(page(0, box: CGRect(x: 48, y: 98, width: 4, height: 4), ink: 255)) == nil)
        // A caption near the top: no side gives up more than the limit.
        let found = try #require(content(page(0, box: CGRect(x: 30, y: 10, width: 40, height: 6), ink: 255)))
        #expect(found.height >= 0.65 && found.width >= 0.4)
    }

    @Test func aPageNumberIsKept() throws {
        let art = CGRect(x: 10, y: 20, width: 80, height: 150)
        let number = (48..<52).flatMap { x in (185..<190).map { (x, $0) } }
        let found = try #require(content(page(box: art, dust: number)))
        #expect(found.maxY * 200 >= 190)
    }

    @Test func theImageItselfIsCut() throws {
        let context = try #require(CGContext(data: nil, width: 1000, height: 1500, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(gray: 1, alpha: 1); context.fill(CGRect(x: 0, y: 0, width: 1000, height: 1500))
        // Core Graphics counts from the bottom: this leaves 300 at the top and 150 at the bottom.
        context.setFillColor(gray: 0, alpha: 1); context.fill(CGRect(x: 100, y: 150, width: 800, height: 1050))
        let whole = try #require(context.makeImage())
        let cut = try #require(PageBorders.trimmed(whole))
        #expect(abs(cut.width - 800) <= 20 && abs(cut.height - 1050) <= 20)
        // Trimming it again changes nothing, so the art now fills it.
        #expect(PageBorders.trimmed(cut) == nil)
    }
}
