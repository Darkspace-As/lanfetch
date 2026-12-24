import XCTest
@testable import CloudnKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class RuleFixture: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!
        let login = url.path == "/login"
        let valid = login ? request.httpMethod == "POST" :
            url.query == "quality=hd" && request.value(forHTTPHeaderField: "Cookie") == "session=test"
        let headers = login ? ["Set-Cookie":"session=test; Path=/; Secure; HttpOnly"] : [:]
        let reply = HTTPURLResponse(url: url, statusCode: valid ? 200 : 401, httpVersion: nil, headerFields: headers)!
        let text = login ? "accepted" : #"{"data":{"url":"https://files.example.org/sample.bin"}}"#
        client?.urlProtocol(self, didReceive: reply, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

final class RulePluginTests: XCTestCase {
    private func sample(_ name: String = "sample") throws -> Data {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: folder.appendingPathComponent("Examples/\(name).wdplugin"))
    }

    func testPackageAuthorizationAndSelection() async throws {
        let rule = try RulePlugin(package: sample())
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RuleFixture.self]
        let resource = try await RuleSession(rule, config: configuration)
            .resolve(input: "https://files.example.org/share", quality: "hd", code: "test")
        XCTAssertEqual(resource.fileName, "sample.bin")
        XCTAssertTrue(resource.headers.isEmpty)
        XCTAssertEqual(resource.restrictedURLs, ["https://files.example.org/sample.bin"])
    }

    func testRejectOtherOriginsAndCorruptArchive() throws {
        let rule = try RulePlugin(package: sample())
        for link in ["http://files.example.org/a", "https://files.example.org.bad/a",
                     "https://files.example.org@bad.example/x", "https://files.example.org:8443/a"] {
            XCTAssertThrowsError(try rule.resolveURL(link, quality: "hd"))
        }
        let other = Data(#"{"data":{"url":"https://elsewhere.example/file"}}"#.utf8)
        XCTAssertThrowsError(try rule.resource(other))
        var data = try sample()
        data[70] ^= 1
        XCTAssertThrowsError(try RulePlugin(package: data))
        XCTAssertThrowsError(try RulePlugin(package: Data(data.prefix(80))))
    }

    #if canImport(Compression)
    func testDeflatedPackage() throws {
        XCTAssertEqual(try RulePlugin(package: sample("sample-deflate")).id, "lanfetch-sample")
    }
    #endif
}
