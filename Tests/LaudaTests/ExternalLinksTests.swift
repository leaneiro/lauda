import Foundation
import Testing
@testable import Lauda
@testable import LaudaCore

struct ExternalLinksTests {
    @Test(arguments: ["https://example.com/page", "http://example.com"])
    func acceptsHTTPAndHTTPS(text: String) {
        #expect(ExternalLinks.isLikelyURL(text))
    }

    @Test(arguments: ["just text", "file:///etc/passwd", "text with https://example.com inside", ""])
    func rejectsPlainTextAndOtherSchemes(text: String) {
        #expect(!ExternalLinks.isLikelyURL(text))
    }
}
