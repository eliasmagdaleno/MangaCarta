import Foundation
import Testing
@testable import MangaCarta

struct UntrustedXMLTests {
    private func parse(_ xml: String, limits: UntrustedXML.Limits = .init(maxBytes: 4096)) throws -> String {
        var output = ""
        try UntrustedXML.parse(Data(xml.utf8), limits: limits, namespaces: true,
                               start: { _ in }, text: { output += $0 }, end: { _ in })
        return output
    }

    @Test(arguments: ["<!ENTITY a 'hello'>", "<!ENTITY a 'hello'><!ENTITY b '&a;&a;'>"])
    func entityDeclarationStopsParsing(declarations: String) {
        #expect(throws: UntrustedXMLError.forbiddenEntity) {
            try parse("<!DOCTYPE r [\(declarations)]><r>&a;&a;</r>")
        }
    }

    @Test func externalEntityIsNeverLoaded() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data("PRIVATE_MARKER".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let output = try parse("<!DOCTYPE r [<!ENTITY ext SYSTEM '\(url.absoluteString)'>]><r>&ext;</r>")
        #expect(!output.contains("PRIVATE_MARKER"))
    }

    @Test func xhtmlDoctypeWithNamedEntitiesParses() throws {
        let output = try parse("<!DOCTYPE html PUBLIC '-//W3C//DTD XHTML 1.1//EN' 'http://www.w3.org/TR/xhtml11/DTD/xhtml11.dtd'><html xmlns='http://www.w3.org/1999/xhtml'><body>&nbsp;&#160;&amp;</body></html>")
        #expect(output.contains("&"))
    }

    @Test func depthAndElementLimits() throws {
        #expect(throws: UntrustedXMLError.tooDeep) { try parse("<r><a><b/></a></r>", limits: .init(maxBytes: 100, maxDepth: 2)) }
        #expect(throws: UntrustedXMLError.tooLarge) { try parse("<r><a/><b/></r>", limits: .init(maxBytes: 100, maxElements: 2)) }
        #expect(try parse("<r><a/></r>", limits: .init(maxBytes: 100, maxDepth: 2, maxElements: 2)) == "")
    }

    @Test func bytesCheckedBeforeCallbacks() {
        var started = false
        #expect(throws: UntrustedXMLError.tooLarge) {
            try UntrustedXML.parse(Data("<r/>".utf8), limits: .init(maxBytes: 3), namespaces: false,
                                   start: { _ in started = true }, text: { _ in }, end: { _ in })
        }
        #expect(!started)
    }

    @Test func malformedXMLAndCallbackErrorsPropagate() {
        #expect(throws: UntrustedXMLError.malformed) { try parse("<r>") }
        #expect(throws: EPUBError.protected) {
            try UntrustedXML.parse(Data("<r/>".utf8), limits: .init(maxBytes: 100), namespaces: true,
                                   start: { _ in throw EPUBError.protected }, text: { _ in }, end: { _ in })
        }
    }
}
