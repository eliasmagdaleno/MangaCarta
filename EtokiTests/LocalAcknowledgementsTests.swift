import CryptoKit
import Foundation
import Testing
@testable import Etoki

/// The RAR decoder's notices are shown in full. The expected hashes were computed from the upstream
/// checkout our copy was made from (Unrar.swift 0.5.4, revision 7216007a38ac122dbdeae26cfdaf7f10775c868f): `LICENSE.txt`
/// and `Sources/Cunrar/{license,readme,acknow}.txt`, each with CRLF→LF, trailing spaces removed
/// per line and leading/trailing blank lines trimmed. Any truncation or edit changes a hash.
@Suite struct LocalAcknowledgementsTests {
    private func sha256(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    @Test func pinnedNoticesAreComplete() {
        #expect(sha256(LocalAcknowledgements.unrarSwiftMIT)
                == "f6fccdb55b70f8881ab39bb80f0b2f8b1b5860e273acc425c9009a9ad27eb379")
        #expect(sha256(LocalAcknowledgements.unrarLicense)
                == "c4a6c4ac6435781faa6e877859b4afec31b50ed06389a8871234f563b045908a")
        #expect(sha256(LocalAcknowledgements.unrarReadme)
                == "e7a38d854ff80e6b2706b7f4ebc5b1ba4f89fe88f2df1dc0617cfea4b39200e3")
        #expect(sha256(LocalAcknowledgements.unrarAcknowledgements)
                == "61247b57719c6df2c1f1735d4bc29e8fd04e325e8395182dd50463958f330b0e")
        #expect(LocalAcknowledgements.pinnedRevision == "7216007a38ac122dbdeae26cfdaf7f10775c868f")
    }

    /// The UnRAR license allows a changed copy; the notice says that it is one, and how.
    @Test func changedCopyIsDeclared() {
        #expect(LocalAcknowledgements.changes.hasPrefix("Etoki uses a changed copy of Unrar.swift 0.5.4."))
        #expect(LocalAcknowledgements.changes.contains("The encryption code was left out"))
    }

    @Test func requiredClausesArePresent() {
        let paragraph2 = """
        UnRAR source code may be used in any software to handle
              RAR archives without limitations free of charge, but cannot be
              used to develop RAR (WinRAR) compatible archiver
        """
        #expect(LocalAcknowledgements.unrarLicense.contains(paragraph2))
        #expect(LocalAcknowledgements.unrarLicense.contains(
            "in license, or in documentation if license\n      is not available, and in source code comments of resulting package."))
        #expect(LocalAcknowledgements.unrarReadme.contains(
            "the documentation and source comments that the code may not be used\n   to develop a RAR (WinRAR) compatible archiver."))
        #expect(LocalAcknowledgements.unrarAcknowledgements.contains("Copyright (c) 2004-2006 Intel Corporation."))
        #expect(LocalAcknowledgements.unrarAcknowledgements.contains("SUCH DAMAGE."))
        #expect(LocalAcknowledgements.unrarSwiftMIT.contains("Copyright (c) 2021 mtgto"))
        #expect(LocalAcknowledgements.unrarSwiftMIT.hasSuffix("SOFTWARE."))
    }
}
