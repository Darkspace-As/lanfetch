import XCTest
@testable import CloudnKit

final class ArchiveTests: XCTestCase {
    func testLockedStoreRetainsOldData() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let old = Data("unreadable".utf8)
        let path = dir.appendingPathComponent("downloads.json")
        try old.write(to: path)
        let engine = DownloadEngine(baseDirectory: dir, downloadsDirectory: dir, archive: DownloadArchive(key: nil)) { DownloadSettings() }
        XCTAssertTrue(engine.stateLocked)
        _ = await engine.enqueue(DownloadRequest(url: "https://example.org", fileName: "sample"))
        XCTAssertEqual(try Data(contentsOf: path), old)
    }

    #if canImport(CryptoKit)
    func testMigrateReopenAndRejectModifiedData() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let primary = dir.appendingPathComponent("downloads.json")
        let backup = dir.appendingPathComponent("downloads.json.bak")
        let marker = dir.appendingPathComponent("archive-v1")
        let old = DownloadItem(request: DownloadRequest(url: "https://example.org", headers: ["Cookie": "PRIVATE"], fileName: "x"))
        let json = try JSONEncoder().encode([old])
        try json.write(to: primary)
        try json.write(to: backup)
        let archive = DownloadArchive(key: Data(repeating: 7, count: 32))
        try archive.prepare([primary, backup], marker: marker)
        try archive.prepare([primary, backup], marker: marker)
        for file in [primary, backup] {
            var bytes = try Data(contentsOf: file)
            XCTAssertNil(bytes.range(of: Data("PRIVATE".utf8)))
            XCTAssertEqual(try archive.open(bytes), json)
            bytes[bytes.count - 1] ^= 1
            XCTAssertThrowsError(try archive.open(bytes))
        }
        try Data("[]".utf8).write(to: primary)
        XCTAssertEqual(DownloadEngine.loadItems(state: primary, backup: backup, archive: archive)?.first?.id, old.id)
    }
    #endif
}
