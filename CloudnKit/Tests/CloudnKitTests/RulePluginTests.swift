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
        if url.absoluteString == "https://files.example.org/sample.bin" {
            let anonymous = request.value(forHTTPHeaderField: "Cookie") == nil &&
                request.value(forHTTPHeaderField: "Authorization") == nil
            let bytes = Data("lanfetch-test".utf8)
            let reply = HTTPURLResponse(url: url, statusCode: anonymous ? 200 : 403, httpVersion: nil,
                                        headerFields: ["Content-Length": String(bytes.count)])!
            client?.urlProtocol(self, didReceive: reply, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: bytes)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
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

    @MainActor func testInstallConfigureReopenUpgradeAndRollback() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let library = RuleLibrary(directory: dir)
        let first = try RuleLibrary.Package(data: sample(), filename: "sample.wdplugin")
        try library.install(first)
        let second = try RuleLibrary.Package(data: sample("sample-v2"), filename: "sample-v2.wdplugin")
        XCTAssertThrowsError(try library.install(first))
        var entry = try XCTUnwrap(library.entries.first)
        entry.enabled = false
        entry.quality = "invalid"
        XCTAssertThrowsError(try library.update(entry))
        entry.quality = "hd"
        try library.update(entry)
        try library.install(second)
        let reopened = RuleLibrary(directory: dir)
        let upgraded = try XCTUnwrap(reopened.entries.first)
        XCTAssertFalse(upgraded.enabled)
        XCTAssertEqual(upgraded.current.version, 2)
        XCTAssertEqual(upgraded.quality, "hd")
        try reopened.install(XCTUnwrap(upgraded.previous), rollback: true)
        let restored = try XCTUnwrap(reopened.entries.first)
        XCTAssertEqual(restored.current.archive, try sample())
        try reopened.update(restored, remove: true)
        XCTAssertTrue(RuleLibrary(directory: dir).entries.isEmpty)
    }

    #if DEBUG
    @MainActor func testImportedRuleToSavedBytes() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let library = RuleLibrary(directory: dir)
        try library.install(RuleLibrary.Package(data: sample(), filename: "sample.wdplugin"))
        var entry = try XCTUnwrap(library.entries.first)
        entry.quality = "hd"
        try library.update(entry)
        let selected = try XCTUnwrap(RuleLibrary(directory: dir).entries.first)
        let rule = try RulePlugin(package: selected.current.archive)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [RuleFixture.self]
        let request = try await RuleSession(rule, config: config)
            .resolve(input: "https://files.example.org/share", quality: selected.quality, code: "test")
        let engine = StreamingSession.$fixtureProtocol.withValue(RuleFixture.self) {
            DownloadEngine(baseDirectory: dir, downloadsDirectory: dir.appendingPathComponent("files")) {
                DownloadSettings(retryCount: 0)
            }
        }
        let id = await engine.enqueue(request)
        for _ in 0..<150 {
            if let item = await engine.snapshot().first(where: { $0.id == id }) {
                if item.status == .failed { return XCTFail(item.errorMessage ?? "failed") }
                if item.status == .completed {
                    let file = try XCTUnwrap(engine.fileURL(for: item))
                    XCTAssertEqual(file.lastPathComponent, "sample.bin")
                    XCTAssertEqual(try Data(contentsOf: file), Data("lanfetch-test".utf8))
                    return
                }
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        await engine.pause(id)
        XCTFail("下载超时")
    }
    #endif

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
