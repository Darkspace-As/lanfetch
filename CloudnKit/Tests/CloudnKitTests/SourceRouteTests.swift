import XCTest
@testable import CloudnKit

final class SourceRouteTests: XCTestCase {
    private func archive(_ id: String) throws -> Data {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let bytes = try Data(contentsOf: root.appendingPathComponent("Examples/\(id).wdplugin"))
        let source = try Data(contentsOf: root.appendingPathComponent("Examples/\(id).json"))
        XCTAssertEqual(try RuleArchive.unpack(bytes), source)
        XCTAssertEqual(try RuleArchive.unpack(RuleArchive.package(json: source)), source)
        return bytes
    }

    @MainActor func testPinnedSourcesVerifyWithoutNetwork() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let catalog = RuleCatalog(directory: dir)
        let library = RuleLibrary(directory: dir)
        try catalog.cache(Data(contentsOf: root.appendingPathComponent("docs/examples/official.json")), source: RuleCatalog.official)
        let offers = try XCTUnwrap(catalog.feeds.first).offers
        XCTAssertEqual(offers.count, 4)
        for offer in offers where offer.id != "lanfetch-public" {
            let pkg = try catalog.verify(archive(offer.id), offer: offer, from: RuleCatalog.official)
            try library.install(pkg)
        }
        XCTAssertEqual(RuleLibrary(directory: dir).entries.count, 3)
    }

    @MainActor func testReopenDisableAndHostScope() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let library = RuleLibrary(directory: dir)
        let bytes = try archive("pypi-release")
        try library.install(RuleLibrary.Package(data: bytes, filename: "public"))
        let active = RuleLibrary(directory: dir)
        let input = "https://pypi.org/pypi/six/1.17.0/json"
        var match = try XCTUnwrap(active.matches(input).first)
        for unsafe in ["https://pypi.org.evil.com/pypi/x","https://u@pypi.org/pypi/x","https://pypi.org/account","http://pypi.org/pypi/x"] {
            XCTAssertTrue(active.matches(unsafe).isEmpty)
        }
        match.enabled = false
        try active.update(match)
        XCTAssertTrue(active.matches(input).isEmpty)
        XCTAssertTrue(RuleLibrary(directory: dir).matches(input).isEmpty)
        let text = String(decoding: try RuleArchive.unpack(bytes), as: UTF8.self)
        for unsupported in ["\"script\":true,", "\"headers\":{},", "\"pages\":2,"] {
            XCTAssertThrowsError(try RuleArchive.package(json: Data(("{" + unsupported + text.dropFirst()).utf8)))
        }
        XCTAssertThrowsError(try RuleArchive.package(json: Data(text.replacingOccurrences(of: "\"engine\": 2", with: "\"engine\": 3").utf8)))
    }

    @MainActor func testDownloadURLIsNotTreatedAsRegistryMetadata() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = RuleLibrary(directory: root)
        try library.install(RuleLibrary.Package(data: archive("npm-tarball"), filename: "npm"))
        XCTAssertEqual(library.matches("https://registry.npmjs.org/is-number/7.0.0").count, 1)
        XCTAssertTrue(library.matches("https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz").isEmpty)
    }

    func testValidateEntireArrayAndCDNScope() throws {
        let plugin = try RulePlugin(package: archive("pypi-release"))
        let digest = String(repeating: "a", count: 64)
        func list(_ targets: [String]) throws -> [DownloadRequest] {
            let body = try JSONSerialization.data(withJSONObject: ["urls":targets.map { ["size":12,"digests":["sha256":digest],"url":$0] as [String:Any] }])
            return try plugin.resources(body)
        }
        let target = "https://files.pythonhosted.org/packages/x.whl?expires=1"
        let values = try list([target,"https://files.pythonhosted.org/source.tar.gz"])
        XCTAssertEqual(values.map(\.fileName), ["x.whl","source.tar.gz"])
        XCTAssertEqual(values[0].restrictedURLs, [target])
        XCTAssertEqual(values[0].expectedSHA256, digest)
        XCTAssertEqual(values[0].expectedSize, 12)
        XCTAssertFalse(values[0].permitsSystemBackground)
        XCTAssertThrowsError(try list([target,"https://pypi.org/other.whl"]))
        XCTAssertThrowsError(try list([target,target]))
        XCTAssertThrowsError(try list([]))
        let github = try RulePlugin(package: archive("repo-contents"))
        XCTAssertEqual(try github.resource(Data(#"{"download_url":"https://raw.githubusercontent.com/o/r/b/a.txt","size":0}"#.utf8)).expectedSize, 0)
        XCTAssertThrowsError(try DownloadPlan.direct("https://example.org/a.mpd"))
        XCTAssertTrue(try DownloadPlan.direct("https://example.org/a.mp4?return=.m3u8").request.permitsSystemBackground)
    }

    @MainActor func testGitHubContentsRawAndRelease() async throws {
        guard ProcessInfo.processInfo.environment["LANFETCH_GITHUB_TEST"] == "1" else { throw XCTSkip("显式联网测试") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let library = RuleLibrary(directory: dir)
        let engine = DownloadEngine(baseDirectory: dir, downloadsDirectory: dir.appendingPathComponent("files")) { DownloadSettings(retryCount: 1) }
        let api = "https://api.github.com/repos/Darkspace-As/lanfetch/contents/docs/examples/LanFetch.meta4?ref=feat%2Flanfetch-ui-rebuild"
        let asset = "https://github.com/jqlang/jq/releases/download/jq-1.7.1/sha256sum.txt"
        let raw = "https://raw.githubusercontent.com/Darkspace-As/lanfetch/feat/lanfetch-ui-rebuild/docs/examples/LanFetch.meta4"
        let expected = "34377f990726ee286a738f422a198bed699fc1aa7d2a9dc5ecab16fbb5e94113"
        try library.install(RuleLibrary.Package(data: archive("repo-contents"), filename: "public"))
        for (input, digest) in [(asset,"f1f692fe9f923a4f5c6741729fb5931212ebccfff976225feb7a2ccec8635da4"), (raw,expected), (api,expected)] {
            let request: DownloadRequest
            if input == api {
                let entry = try XCTUnwrap(library.matches(api).first)
                let plans = try await library.plans(entry, input: api)
                request = try XCTUnwrap(plans.first).request
                XCTAssertNil(request.ruleOrigin)
            } else {
                guard case .github(.file(let url, let name)) = DetectedInput.detect(input) else { return XCTFail("匹配失败") }
                request = DownloadRequest(url: url, headers: ["User-Agent":"LanFetch-iOS"], fileName: name, source: "GitHub")
            }
            let id = await engine.enqueue(request)
            var saved = false
            for _ in 0..<300 {
                if let item = await engine.snapshot().first(where: { $0.id == id }) {
                    if item.status == .failed { XCTFail(item.errorMessage ?? "传输失败"); break }
                    if item.status == .completed {
                        let file = try XCTUnwrap(engine.fileURL(for: item))
                        let actual = try Metalink.sha256(of: file)
                        XCTAssertEqual(actual, digest)
                        print("GitHub \(request.source) \(file.lastPathComponent) \(actual)")
                        saved = true
                        break
                    }
                }
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            XCTAssertTrue(saved)
        }
    }

    @MainActor func testRegistryToFinalFiles() async throws {
        guard ProcessInfo.processInfo.environment["LANFETCH_REGISTRY_TEST"] == "1" else { throw XCTSkip("显式联网测试") }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let library = RuleLibrary(directory: dir)
        let engine = DownloadEngine(baseDirectory: dir, downloadsDirectory: dir.appendingPathComponent("files")) { DownloadSettings(retryCount: 1) }
        let hashes = ["is-number-7.0.0.tgz":"7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e",
                      "six-1.17.0-py2.py3-none-any.whl":"4721f391ed90541fddacab5acf947aa0d3dc7d27b2e1e8eda2be8970586c3274",
                      "six-1.17.0.tar.gz":"ff70335d468e7eb6ec65b95b99d3a2836546063f63acc5171de367e834932a81"]
        var saved = Set<String>()
        for (name,url) in [("pypi-release","https://pypi.org/pypi/six/1.17.0/json"),
                           ("npm-tarball","https://registry.npmjs.org/is-number/7.0.0")] {
            try library.install(RuleLibrary.Package(data: archive(name), filename: name))
            let entry = try XCTUnwrap(library.matches(url).first)
            for plan in try await library.plans(entry, input: url) {
                let renewed = try await library.renewed(plan.request)
                let id = await engine.enqueue(renewed)
                for _ in 0..<300 {
                    if let item = await engine.snapshot().first(where: { $0.id == id }) {
                        if item.status == .failed { throw CloudnError(item.errorMessage ?? "传输失败") }
                        if item.status == .completed {
                            let file = try XCTUnwrap(engine.fileURL(for: item))
                            let digest = try Metalink.sha256(of: file)
                            XCTAssertEqual(digest, hashes[file.lastPathComponent])
                            print("Verified registry file \(file.lastPathComponent) \(digest)")
                            saved.insert(file.lastPathComponent)
                            break
                        }
                    }
                    try await Task.sleep(nanoseconds: 100_000_000)
                }
            }
        }
        XCTAssertEqual(saved, Set(hashes.keys))
    }
}
