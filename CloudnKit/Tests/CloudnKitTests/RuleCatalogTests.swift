import XCTest
@testable import CloudnKit

final class RuleCatalogTests: XCTestCase {
    private let source = "https://files.example.org/one.json"

    private func sample(_ name: String) throws -> Data {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        return try Data(contentsOf: folder.appendingPathComponent("docs/examples/\(name)"))
    }

    private func custom() throws -> Data {
        let official = try sample("official.json")
        return Data(String(decoding: official, as: UTF8.self)
            .replacingOccurrences(of: "raw.githubusercontent.com", with: "files.example.org").utf8)
    }

    @MainActor func testSeparateSubscriptionsCacheAndOriginPinning() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let catalogs = RuleCatalog(directory: dir)
        let rules = RuleLibrary(directory: dir)
        XCTAssertEqual(catalogs.feeds.count, 1)
        XCTAssertThrowsError(try catalogs.remove(RuleCatalog.official))
        try catalogs.cache(sample("official.json"), source: RuleCatalog.official)
        XCTAssertThrowsError(try catalogs.cache(custom(), source: RuleCatalog.official))
        let original = try XCTUnwrap(catalogs.feeds.first?.offers.first)
        let file = try sample("lanfetch-public.wdplugin")
        let package = try catalogs.verify(file, offer: original, from: RuleCatalog.official)
        try rules.install(package)
        try catalogs.add(source)
        XCTAssertThrowsError(try catalogs.add(source))
        try catalogs.cache(custom(), source: source)
        XCTAssertThrowsError(try catalogs.cache(Data("malformed".utf8), source: source))
        let again = RuleCatalog(directory: dir)
        let external = try XCTUnwrap(again.feeds.last?.offers.first)
        XCTAssertNotNil(again.feeds.last?.date)
        XCTAssertThrowsError(try again.verify(file + Data([0]), offer: external, from: source))
        XCTAssertThrowsError(try again.verify(file, offer: original, from: source))
        let customPackage = try again.verify(file, offer: external, from: source)
        XCTAssertThrowsError(try rules.install(customPackage)) { error in
            XCTAssertTrue(error.localizedDescription.contains("跨来源"))
        }
        try again.remove(source)
        XCTAssertThrowsError(try again.verify(file, offer: external, from: source))
        XCTAssertEqual(RuleLibrary(directory: dir).entries.first?.current.catalogAddress, RuleCatalog.official)
        let cache = dir.appendingPathComponent("catalog-v1.json")
        try Data("bad".utf8).write(to: cache, options: .atomic)
        let damaged = RuleCatalog(directory: dir)
        XCTAssertNotNil(damaged.loadError)
        try damaged.reset()
        XCTAssertTrue(damaged.feeds.first?.isOfficial == true)
        XCTAssertEqual(damaged.feeds.first?.offers.count, 4)
        XCTAssertEqual(RuleLibrary(directory: dir).entries.count, 1)
    }

    @MainActor func testDirectPackageRejectsOtherOriginsAndBadDigest() throws {
        let url = "https://files.example.org/sample.wdplugin"
        let file = try sample("lanfetch-public.wdplugin")
        for invalid in ["https://files.example.org/rule.txt", url + "?token=secret", "http://example.org/pkg.wdplugin", "https://127.0.0.1/x.wdplugin"] {
            XCTAssertThrowsError(try RuleCatalog.packageAddress(invalid))
        }
        XCTAssertThrowsError(try RuleCatalog.directPackage(file, source: url, checksum: String(repeating: "0", count: 64)))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let rules = RuleLibrary(directory: dir)
        let direct = try RuleCatalog.directPackage(file, source: url, checksum: "")
        try rules.install(direct)
        let other = try RuleCatalog.directPackage(file, source: "https://example.org/sample.wdplugin", checksum: direct.checksum)
        XCTAssertThrowsError(try rules.install(other)) { XCTAssertTrue($0.localizedDescription.contains("跨来源")) }
        XCTAssertEqual(RuleLibrary(directory: dir).entries.first?.current.catalogAddress, "direct:" + url)
    }

    @MainActor func testSelectableVersionsKeepArchiveChecksAndRollback() async throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let catalogs = RuleCatalog(directory: dir)
        let library = RuleLibrary(directory: dir)
        let bytes = try ["sample", "sample-v2"].map {
            try Data(contentsOf: root.appendingPathComponent("Examples/\($0).wdplugin"))
        }
        let offers: [[String: Any]] = try bytes.map { data in
            let package = try RuleLibrary.Package(data: data, filename: "test.wdplugin")
            return ["id": package.id, "version": package.version, "name": package.name,
                    "author": "LanFetch", "license": "AGPL-3.0-or-later", "sha256": package.checksum,
                    "url": "https://files.example.org/\(package.version).wdplugin"]
        }
        try catalogs.add(source)
        try catalogs.cache(JSONSerialization.data(withJSONObject: ["version": 1, "plugins": offers]), source: source)
        let options = try XCTUnwrap(RuleCatalog(directory: dir).feeds.last?.offers)
        XCTAssertEqual(options.map(\.version), [2, 1])
        XCTAssertEqual(Set(options.map(\.versionID)).count, 2)
        let latest = try XCTUnwrap(options.first)
        let first = try XCTUnwrap(options.last)
        XCTAssertThrowsError(try catalogs.verify(bytes[0], offer: latest, from: source))
        let oldPackage = try catalogs.verify(bytes[0], offer: first, from: source)
        try library.install(oldPackage)
        XCTAssertEqual(catalogs.feeds.last?.updates(for: library.entries), [latest])
        XCTAssertEqual(catalogs.feeds.first?.updates(for: library.entries), [])
        try library.install(catalogs.verify(bytes[1], offer: latest, from: source))
        XCTAssertEqual(catalogs.feeds.last?.updates(for: library.entries), [])
        XCTAssertThrowsError(try library.install(oldPackage))
        try library.install(oldPackage, rollback: true)
        XCTAssertEqual(RuleLibrary(directory: dir).entries.first?.current.version, 1)
    }

    func testRejectsUnsafeCatalogs() throws {
        for url in ["http://files.example.org/one.json", "https://127.0.0.1/list", "https://server.local/one",
                    "https://u@files.example.org/one", "https://example.org/a/../other",
                    "https://files.example.org/f?token=a", "https://files.example.org:443/f"] {
            XCTAssertThrowsError(try RuleCatalog.address(url))
        }
        let data = try custom()
        XCTAssertThrowsError(try RuleCatalog.parse(data, source: "https://another.example.org/f.json"))
        XCTAssertThrowsError(try RuleCatalog.parse(data, source: RuleCatalog.official))
        let unlicensed = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "AGPL-3.0-or-later", with: "")
        XCTAssertThrowsError(try RuleCatalog.parse(Data(unlicensed.utf8), source: source))
        let duplicate = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let list = try XCTUnwrap(duplicate["plugins"] as? [[String: Any]])
        let repeated = try JSONSerialization.data(withJSONObject: ["version": 1, "plugins": list + list])
        XCTAssertThrowsError(try RuleCatalog.parse(repeated, source: source))
    }

    /// 仅访问 LanFetch 自己的固定 Git 快照。不加载用户的订阅或令牌，不调用第三方插件。
    @MainActor func testFirstPartyOnline() async throws {
        guard ProcessInfo.processInfo.environment["LANFETCH_TEST_OFFICIAL"] == "1" else {
            throw XCTSkip("设置 LANFETCH_TEST_OFFICIAL=1 运行自有公开样例")
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = RuleCatalog(directory: dir)
        try await store.refresh(RuleCatalog.official)
        let offer = try XCTUnwrap(store.feeds.first?.offers.first)
        let package = try await store.obtain(offer, from: RuleCatalog.official)
        let direct = try await store.obtainDirect(offer.url, expectedSHA256: offer.sha256)
        XCTAssertEqual(direct.checksum, package.checksum)
        let library = RuleLibrary(directory: dir)
        try library.install(package)
        let saved = try XCTUnwrap(library.entries.first?.current)
        let plugin = try RulePlugin(package: saved.archive)
        XCTAssertNil(plugin.loginURL)
        let input = "https://raw.githubusercontent.com/Darkspace-As/lanfetch/34006e73de2b21ef6f126f7a9990a63b7841cfbc/docs/examples/resolve.json"
        let resolved = try await RuleSession(plugin).resolve(input: input, quality: "", code: "")
        XCTAssertEqual(resolved.fileName, "LanFetch.meta4")
        let engine = DownloadEngine(baseDirectory: dir, downloadsDirectory: dir.appendingPathComponent("files")) {
            DownloadSettings(retryCount: 1)
        }
        func download(_ request: DownloadRequest) async throws -> Data {
            let id = await engine.enqueue(request)
            for _ in 0..<400 {
                if let item = await engine.snapshot().first(where: { $0.id == id }) {
                    if item.status == .failed { throw CloudnError(item.errorMessage ?? "传输失败") }
                    if item.status == .completed { return try Data(contentsOf: XCTUnwrap(engine.fileURL(for: item))) }
                }
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            await engine.pause(id)
            throw CloudnError("自有样例超时")
        }
        let builtIn = try XCTUnwrap(BuiltInPlugin.catalog.get().first { $0.id == "github" })
        let generated = try XCTUnwrap(builtIn.parse(builtIn.example).files.first)
        XCTAssertEqual(generated.url, resolved.url)
        let firstPartyCopy = try await download(generated)
        XCTAssertEqual(firstPartyCopy, try sample("LanFetch.meta4"))
        let manifest = try await download(resolved)
        XCTAssertEqual(manifest, try sample("LanFetch.meta4"))
        let selected = try XCTUnwrap(try Metalink.parse(manifest).first)
        let copy = try await download(selected)
        XCTAssertEqual(try RulePlugin(package: copy).id, "lanfetch-sample")
        XCTAssertEqual(SHA256Hasher.hex(copy), selected.expectedSHA256)
    }
}
