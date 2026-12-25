// LanFetch · SPDX-License-Identifier: AGPL-3.0-or-later
// Copy into the CloudnKitTests target ONLY in disposable old and new checkouts.
// Both processes use the same private fixture directory and local test server.
import XCTest
@testable import CloudnKit

final class UpgradeProbe: XCTestCase {
    @MainActor func testAcrossVersions() async throws {
        let env = ProcessInfo.processInfo.environment
        let root = URL(fileURLWithPath: try XCTUnwrap(env["LANFETCH_UPGRADE_FIXTURE"]))
        let write = env["LANFETCH_PROBE"] == "write"
        let idFile = root.appendingPathComponent("ids.json")
        let server = "http://127.0.0.1:18768"
        let engine = DownloadEngine(baseDirectory: root.appendingPathComponent("state"),
                                    downloadsDirectory: root.appendingPathComponent("docs")) {
            DownloadSettings(maxConcurrentTasks: 3, connectionsPerTask: 4, retryCount: 1)
        }
        XCTAssertFalse(engine.stateLocked)
        let dir = root.appendingPathComponent("rules")
        let catalog = RuleCatalog(directory: dir)
        let library = RuleLibrary(directory: dir)
        XCTAssertNil(library.loadError)
        XCTAssertNil(catalog.loadError)
        let size = 8 * 1024 * 1024
        func item(_ id: UUID, _ status: DownloadStatus) async throws -> DownloadItem {
            for _ in 0..<600 {
                if let found = await engine.snapshot().first(where: { $0.id == id }), found.status == status { return found }
                try await Task.sleep(nanoseconds: 100_000_000)
            }
            throw CloudnError("Missing task or status")
        }
        func checkFile(_ entry: DownloadItem, _ count: Int) throws {
            let data = try Data(contentsOf: XCTUnwrap(engine.fileURL(for: entry)))
            XCTAssertEqual(data.count, count)
            let cycle = (0..<251).map { UInt8(($0 * 7 + 3) % 251) }
            XCTAssertTrue(data.enumerated().allSatisfy { $0.element == cycle[$0.offset % 251] })
        }
        if write {
            let package = try Data(contentsOf: root.appendingPathComponent("lanfetch-public.wdplugin"))
            try catalog.cache(Data(contentsOf: root.appendingPathComponent("old.json")), source: RuleCatalog.official)
            let listed = try XCTUnwrap(catalog.feeds.first?.offers.first)
            try library.install(catalog.verify(package, offer: listed, from: RuleCatalog.official))
            var entry = try XCTUnwrap(library.entries.first)
            entry.enabled = false
            try library.update(entry)
            let done = await engine.enqueue(DownloadRequest(url: "\(server)/file/4291", fileName: "kept.bin"))
            try checkFile(try await item(done, .completed), 4291)
            let partial = await engine.enqueue(DownloadRequest(url: "\(server)/file/\(size)?slow=1", fileName: "partial.bin"))
            try await Task.sleep(nanoseconds: 1_500_000_000)
            await engine.pause(partial)
            let paused = try await item(partial, .paused)
            XCTAssertGreaterThan(paused.receivedBytes, 0)
            XCTAssertLessThan(paused.receivedBytes, Int64(size))
            try JSONEncoder().encode([done, partial]).write(to: idFile)
            print("OLD saved \(paused.receivedBytes) bytes, \(paused.chunks.count) chunks")
        } else {
            let ids = try JSONDecoder().decode([UUID].self, from: Data(contentsOf: idFile))
            let old = try XCTUnwrap(library.entries.first)
            XCTAssertFalse(old.enabled)
            XCTAssertEqual(old.current.catalogAddress, RuleCatalog.official)
            XCTAssertEqual(catalog.feeds.first?.offers.count, 1)
            XCTAssertThrowsError(try catalog.cache(Data("{}".utf8), source: RuleCatalog.official))
            XCTAssertEqual(catalog.feeds.first?.offers.count, 1)
            try catalog.cache(Data(contentsOf: root.appendingPathComponent("new.json")), source: RuleCatalog.official)
            XCTAssertEqual(RuleCatalog(directory: dir).feeds.first?.offers.count, 4)
            XCTAssertEqual(RuleLibrary(directory: dir).entries.first?.current.checksum, old.current.checksum)
            try checkFile(try await item(ids[0], .completed), 4291)
            let restored = try await item(ids[1], .paused)
            XCTAssertFalse(restored.chunks.isEmpty)
            XCTAssertGreaterThan(restored.receivedBytes, 0)
            print("NEW restored \(restored.receivedBytes) bytes, \(restored.chunks.count) chunks")
            await engine.resume(ids[1])
            try checkFile(try await item(ids[1], .completed), size)
            let all = await engine.snapshot()
            XCTAssertEqual(Set(all.map(\.id)), Set(ids))
            print("NEW verified both files, closed rule and updated cache")
        }
    }
}
